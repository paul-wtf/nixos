{ config, lib, pkgs, ... }:

let
  # ── Canonical store ──────────────────────────────────────────────────────
  # One git checkout shared by all devices. The file-based memories are
  # tiny Markdown files; the store keeps one folder per project.
  repoUrl = "git@github.com:paul-wtf/claude-memory.git";
  store   = "${config.home.homeDirectory}/claude-memory";

  # The store's own sync.sh links every project memory on this machine into
  # it, nested repos (~/git/cyperia/core -> cyperia-core) included, so there
  # is no project list here.

  jq = lib.getExe pkgs.jq;

  # git-sync.sh in the store does the git side and never leaves a rebase
  # behind; it signs, so it needs the same gpg as the agent.
  path = lib.makeBinPath (with pkgs; [ bash coreutils diffutils gnugrep gnused git openssh config.programs.gpg.package ]);

  # Antigravity truncates single rule files at 24,000 bytes, so split CLAUDE.md
  # on `## ` headings into <=20 KB always_on rules under ~/.gemini/config/rules/.
  agyRulesDir = "${config.home.homeDirectory}/.gemini/config/rules";
  agyMemoryKeyFile = "${config.home.homeDirectory}/.config/claude-memory/mcp-api-key";
  agyMcpConfig = "${config.home.homeDirectory}/.gemini/config/mcp_config.json";
  agyRulesScript = pkgs.writeShellScript "agy-claude-md-rules" ''
    ${pkgs.python3}/bin/python3 - "${claudeMd}" "${agyRulesDir}" <<'PY'
    import glob, os, sys

    src, dst_dir = sys.argv[1], sys.argv[2]
    limit = 20000
    os.makedirs(dst_dir, exist_ok=True)

    try:
        with open(src, encoding="utf-8") as f:
            text = f.read()
    except OSError:
        text = ""

    sections = []
    buf = []
    for line in text.splitlines(keepends=True):
        if line.startswith("## ") and buf:
            sections.append("".join(buf))
            buf = [line]
        else:
            buf.append(line)
    if buf:
        sections.append("".join(buf))

    parts = []
    for sec in sections:
        if len(sec.encode("utf-8")) > limit:
            cur = []
            cur_b = 0
            for line in sec.splitlines(keepends=True):
                lb = len(line.encode("utf-8"))
                if cur and cur_b + lb > limit:
                    parts.append("".join(cur))
                    cur, cur_b = [line], lb
                else:
                    cur.append(line)
                    cur_b += lb
            if cur:
                parts.append("".join(cur))
        elif parts and len((parts[-1] + sec).encode("utf-8")) <= limit:
            parts[-1] += sec
        else:
            parts.append(sec)

    expected = set()
    total = len(parts)
    for idx, body in enumerate(parts, 1):
        name = f"claude-md-{idx:02d}.md"
        path = os.path.join(dst_dir, name)
        expected.add(path)
        content = (
            "---\n"
            "trigger: always_on\n"
            f'description: "Global instructions from ~/claude-memory/CLAUDE.md (part {idx}/{total})"\n'
            "---\n\n"
            + body.lstrip("\n")
        )
        try:
            with open(path, encoding="utf-8") as f:
                if f.read() == content:
                    continue
        except OSError:
            pass
        with open(path, "w", encoding="utf-8") as f:
            f.write(content)

    for old in glob.glob(os.path.join(dst_dir, "claude-md-*.md")):
        if old not in expected:
            try:
                os.remove(old)
            except OSError:
                pass
    PY
  '';

  syncScript = pkgs.writeShellScript "claude-memory-sync" ''
    export PATH=${path}:$PATH
    if [ -f ${store}/git-sync.sh ]; then bash ${store}/git-sync.sh
    else git -C ${store} pull --rebase --autostash --quiet || git -C ${store} rebase --abort; fi
    [ -f ${store}/sync.sh ] && bash ${store}/sync.sh || true
    ${agyRulesScript} || true
  '';
  # Index of the project's memories from the memory server. Its API key comes from the
  # store's secrets/, or from ~/.config/claude-memory/mcp-api-key on a device that is
  # not enrolled there yet.
  contextScript = pkgs.writeShellScript "claude-memory-context" ''
    export PATH=${lib.makeBinPath [ pkgs.sops ]}:$PATH
    [ -f ${store}/memory-context.py ] && ${pkgs.python3}/bin/python3 ${store}/memory-context.py
    true
  '';
  pushScript = pkgs.writeShellScript "claude-memory-push" ''
    export PATH=${path}:$PATH
    [ -f ${store}/git-sync.sh ] && bash ${store}/git-sync.sh --push > /dev/null 2>&1
    true
  '';

  # Asks before a command merges a pull request or publishes a release. The rules
  # live in the store, so changing them needs no rebuild.
  mergeGateScript = pkgs.writeShellScript "claude-merge-gate" ''
    export PATH=${lib.makeBinPath [ pkgs.git ]}:$PATH
    [ -f ${store}/merge-gate.py ] || exit 0
    exec ${pkgs.python3}/bin/python3 ${store}/merge-gate.py
  '';

  agySyncScript = pkgs.writeShellScript "agy-claude-memory-sync" ''
    cat > /dev/null
    ${syncScript} > /dev/null 2>&1 || true
    echo '{}'
  '';
  agyContextScript = pkgs.writeShellScript "agy-claude-memory-context" ''
    out=$(${contextScript} 2>/dev/null) || out=""
    if [ -z "$out" ]; then echo '{}'; exit 0; fi
    ${jq} -n --arg msg "$out" '{ injectSteps: [{ systemMessage: { systemMessage: $msg } }] }'
  '';
  agyPushScript = pkgs.writeShellScript "agy-claude-memory-push" ''
    cat > /dev/null
    ${pushScript} > /dev/null 2>&1 || true
    echo '{}'
  '';
  agyHooks = (pkgs.formats.json { }).generate "agy-claude-memory-hooks.json" {
    claude-memory = {
      SessionStart = [
        { type = "command"; command = "${agySyncScript}"; }
        { type = "command"; command = "${agyContextScript}"; }
      ];
      Stop = [
        { type = "command"; command = "${agyPushScript}"; }
      ];
    };
  };

  # ── Global CLAUDE.md ─────────────────────────────────────────────────────
  # The instructions read in every session on every device, so they belong in
  # the same store as the memories.
  claudeMd       = "${store}/CLAUDE.md";
  claudeMdTarget = "${config.home.homeDirectory}/.claude/CLAUDE.md";

  # A real file on this machine is moved into the store rather than backed up
  # when the store has none — otherwise the first switch on the machine that
  # wrote the file would strand its content in a backup nobody reads again.
  claudeMdLines = ''
    run mkdir -p "${store}" "${config.home.homeDirectory}/.claude"
    if [ -e "${claudeMdTarget}" ] && [ ! -L "${claudeMdTarget}" ]; then
      if [ -e "${claudeMd}" ]; then
        run mv "${claudeMdTarget}" "${claudeMdTarget}.pre-sync-backup-$(${pkgs.coreutils}/bin/date +%s)"
      else
        run mv "${claudeMdTarget}" "${claudeMd}"
      fi
    fi
    [ -e "${claudeMd}" ] || run touch "${claudeMd}"
    run ln -sfn "${claudeMd}" "${claudeMdTarget}"
  '';

in
{
  # ── Activation: clone store + create symlinks ────────────────────────────
  # Runs on every `home-manager switch`. Idempotent: clones the store the
  # first time, afterwards only pulls; creates/refreshes the symlinks.
  home.activation.claudeMemorySync =
    lib.hm.dag.entryAfter [ "writeBoundary" ] ''
      export PATH="${pkgs.git}/bin:${pkgs.openssh}/bin:$PATH"
      if [ ! -d "${store}/.git" ]; then
        run ${pkgs.coreutils}/bin/timeout 15 git clone ${repoUrl} "${store}" || \
          echo "claude-memory: clone failed (offline or SSH key locked?) — memories stay local"
      fi
      ${claudeMdLines}
      if [ -d "${store}/.git" ]; then
        run ${pkgs.coreutils}/bin/timeout 15 ${syncScript} || \
          echo "claude-memory: sync skipped (offline or SSH key locked)"
      else
        run ${agyRulesScript}
      fi
    '';

  home.activation.antigravityMemoryHooks = lib.hm.dag.entryAfter [ "antigravityHooks" ] (
    lib.hm.generators.mkImpureConfigMerger {
      inherit pkgs;
      format = "json";
      empty = "{}";
      jqOperation = "$dynamic * $static";
      path = "${config.home.homeDirectory}/.gemini/config/hooks.json";
      staticSettings = agyHooks;
      mode = "600";
    }
  );

  # memory.paul.wtf advertises OAuth resource "https://memory.paul.wtf" without
  # "/mcp", which Antigravity's RFC 9728 check rejects. Reuse the API key that
  # memory-context.py reads instead.
  home.activation.antigravityMemoryAuth = lib.hm.dag.entryAfter [ "antigravitySettings" "claudeMemorySync" "sopsAgeKey" ] ''
    if [ -z "''${DRY_RUN:-}" ] && [ -f "${agyMcpConfig}" ]; then
      # SOPS_GPG_EXEC=false keeps the activation from asking for the gpg passphrase.
      key=$(SOPS_GPG_EXEC=false SOPS_AGE_KEY_FILE="${config.home.sessionVariables.SOPS_AGE_KEY_FILE}" \
        ${lib.getExe pkgs.sops} decrypt --extract '["memory_api_key"]' "${store}/secrets/paulwtf.yaml" 2> /dev/null \
        || cat "${agyMemoryKeyFile}" 2> /dev/null || true)
      key=$(printf %s "$key" | ${pkgs.coreutils}/bin/tr -d '\r\n')
      if [ -n "$key" ]; then
        (
          tmp=$(${pkgs.coreutils}/bin/mktemp "${agyMcpConfig}.XXXXXX")
          trap '${pkgs.coreutils}/bin/rm -f "$tmp"' EXIT
          ${pkgs.coreutils}/bin/chmod 600 "$tmp"
          ${jq} --arg key "$key" \
            '.mcpServers["paul-wtf-memory"].headers["X-API-Key"] = $key' \
            "${agyMcpConfig}" > "$tmp"
          ${pkgs.coreutils}/bin/mv "$tmp" "${agyMcpConfig}"
        )
      fi
    fi
  '';

  # ── Sync hooks ───────────────────────────────────────────────────────────
  # Merged into ~/.claude/settings.json (home-manager combines
  # programs.claude-code.settings across modules).
  # Memories live on the memory server; the store's project folders are an archive.
  programs.claude-code.settings.autoMemoryEnabled = false;

  programs.claude-code.settings.hooks = {
    # On session start, fetch the latest state from the other devices and link
    # projects that are new on this machine.
    SessionStart = [{
      hooks = [
        { type = "command"; command = "${syncScript}"; }
        { type = "command"; command = "${contextScript}"; }
      ];
    }];

    # On session end, commit and push local changes.
    Stop = [{
      hooks = [{
        type = "command";
        command = "${pushScript}";
      }];
    }];

    PreToolUse = [{
      matcher = "Bash|Monitor";
      hooks = [{
        type = "command";
        command = "${mergeGateScript}";
        timeout = 10;
      }];
    }];
  };
}
