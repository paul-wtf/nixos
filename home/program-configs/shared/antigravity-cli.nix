{ config, lib, pkgs, humanizer, llm-agents, ... }:
let
  agyUnwrapped = llm-agents.packages.${pkgs.stdenv.hostPlatform.system}.antigravity-cli;
  sudoAskpass = import ./sudo-askpass-wrapper.nix { inherit lib pkgs; };
  agy = pkgs.symlinkJoin {
    pname = "antigravity-cli";
    inherit (agyUnwrapped) version meta;
    paths = [ agyUnwrapped ];
    nativeBuildInputs = [ pkgs.makeWrapper ];
    postBuild = ''
      wrapProgram $out/bin/agy --prefix PATH : ${sudoAskpass}/bin
    '';
  };
  jq = lib.getExe pkgs.jq;

  geminiReview = pkgs.writeShellApplication {
    name = "gemini-review";
    runtimeInputs = with pkgs; [ git python3 ];
    text = ''
      export AGY_BIN="''${AGY_BIN:-${lib.getExe agy}}"
      exec python3 ${./gemini-review.py} "$@"
    '';
  };

  # agy reads a hook's stdout as JSON and logs anything else as a failed hook.
  followScript = pkgs.writeShellScript "agy-nvim-follow" ''
    input=$(cat)
    echo '{}'
    [ -n "''${NVIM:-}" ] || exit 0
    expr=$(${jq} -r '
      .toolCall
      | select(.name == "edit_file" or .name == "write_file")
      | .args
      | { path: (.Path // empty),
          needle: ((.Replacement // .Content // "")
                   | split("\n") | max_by(length) // "" | gsub("^\\s+|\\s+$"; "")) }
      | "v:lua.ClaudeFollow(\"" + (tojson | @base64) + "\")"
    ' <<< "$input") || exit 0
    [ -n "$expr" ] || exit 0
    ${pkgs.coreutils}/bin/timeout 2 ${lib.getExe pkgs.neovim-unwrapped} \
      --server "$NVIM" --remote-expr "$expr" > /dev/null 2>&1
    exit 0
  '';

  # agy buffers foreground run_command output on a PTY and only writes
  # tasks/task-<stepIdx>.log once WaitMsBeforeAsync elapses. Open a staging pane
  # after 2 s of actual execution (avoiding permission-prompt flashes) and swap
  # it to the live task log once it appears; short commands never open a pane.
  commandStartScript = pkgs.writeShellScript "agy-nvim-command-start" ''
    input=$(cat)
    echo '{}'
    [ -n "''${NVIM:-}" ] || exit 0
    command -v nvim-log > /dev/null 2>&1 || exit 0
    ${jq} -e '
      .toolCall.name == "run_command"
      and (((.toolCall.args.BypassSandbox == true)
            and ((.toolCall.args.CommandLine // "") | contains("nvim-log"))) | not)
    ' <<< "$input" > /dev/null || exit 0

    raw_id=$(${jq} -r '.toolCall.id // ""' <<< "$input")
    step=$(${jq} -r '.stepIdx // ""' <<< "$input")
    art=$(${jq} -r '.artifactDirectoryPath // ""' <<< "$input")
    transcript=$(${jq} -r '.transcriptPath // ""' <<< "$input")
    cmd=$(${jq} -r '.toolCall.args.CommandLine // ""' <<< "$input")
    title=$(${jq} -r '.toolCall.args.toolSummary // ((.toolCall.args.CommandLine // "") | split("\n")[0])' <<< "$input")

    [ -n "$step" ] && [ -n "$art" ] || exit 0
    tool=$(printf '%s' "''${raw_id:-step-$step}" | ${pkgs.coreutils}/bin/tr -cs 'A-Za-z0-9._-' '_')

    state="''${XDG_STATE_HOME:-$HOME/.local/state}/nvim-log/agy"
    mkdir -p "$state"
    ${pkgs.findutils}/bin/find "$state" -maxdepth 1 -type f -mmin +60 -delete 2> /dev/null || true
    ${pkgs.findutils}/bin/find "$state" -maxdepth 1 -type d -name '*.lock' -mmin +60 -exec rmdir {} + 2> /dev/null || true
    : > "$state/$tool.pending"

    tasklog="$art/.system_generated/tasks/task-$step.log"
    short_transcript="$(dirname "$transcript")/transcript.jsonl"
    [ -f "$short_transcript" ] && transcript="$short_transcript"

    (
      lock="$state/$tool.lock"
      acquire() {
        local i=0
        while ! mkdir "$lock" 2> /dev/null; do
          i=$((i + 1))
          [ "$i" -ge 40 ] && return 1
          sleep 0.05
        done
      }
      release() { rmdir "$lock" 2> /dev/null || true; }

      step_ended() {
        [ -f "$transcript" ] || return 1
        local lines
        lines=$(${pkgs.gnugrep}/bin/grep "\"step_index\"[[:space:]]*:[[:space:]]*''${step}[,}]" "$transcript" 2> /dev/null) || return 1
        ${jq} -se --argjson s "$step" \
          'any(.[]; .step_index == $s and (.status == "DONE" or .status == "ERROR" or .status == "CANCELED"))' \
          <<< "$lines" > /dev/null 2>&1
      }

      needle=$'\1'-c$'\1'"''${cmd:0:400}"
      first_line=''${cmd%%$'\n'*}
      first_grep=''${first_line:0:200}
      cmd_running() {
        [ -n "$first_grep" ] || return 0
        if [ -d /proc/self ]; then
          local f c
          for f in $(${pkgs.gnugrep}/bin/grep -laF -- "$first_grep" /proc/[0-9]*/cmdline 2> /dev/null); do
            c=$(${pkgs.coreutils}/bin/tr '\0' '\1' 2> /dev/null < "$f") || continue
            [[ $c == *"$needle"* ]] && return 0
          done
          return 1
        fi
        ps -eo args= 2> /dev/null | ${pkgs.gnugrep}/bin/grep -qF -- "-c $first_grep"
      }

      started_at=-1
      stage=""
      waited=0
      while [ "$waited" -lt 1500 ]; do
        [ -e "$state/$tool.done" ] && exit 0

        if [ -e "$tasklog" ]; then
          if acquire; then
            if [ ! -e "$state/$tool.done" ]; then
              if [ -n "$stage" ]; then
                nvim-log show --replace "$stage" "$tasklog" "$title"
                rm -f "$stage" "$state/$tool.staged"
              else
                nvim-log show "$tasklog" "$title"
              fi
              printf '%s' "$tasklog" > "$state/$tool.path"
              rm -f "$state/$tool.pending"
            fi
            release
          fi
          exit 0
        fi

        if [ -z "$stage" ]; then
          if [ "$started_at" -lt 0 ]; then
            if cmd_running; then
              started_at=$waited
            elif [ $((waited % 5)) -eq 0 ] && step_ended; then
              rm -f "$state/$tool.pending"
              exit 0
            fi
          elif [ $((waited - started_at)) -ge 10 ]; then
            if acquire; then
              if [ ! -e "$state/$tool.done" ]; then
                log_dir="''${XDG_STATE_HOME:-$HOME/.local/state}/nvim-log"
                mkdir -p "$log_dir"
                slug=$(printf '%s' "$title" | ${pkgs.coreutils}/bin/tr -cs 'A-Za-z0-9._-' '-' | cut -c1-40)
                stage="$log_dir/$(date +%Y%m%d-%H%M%S)-$$-$slug.log"
                printf '\033[2m$ %s\033[0m\n' "$cmd" > "$stage"
                nvim-log show "$stage" "$title"
                printf '%s' "$stage" > "$state/$tool.path"
                : > "$state/$tool.staged"
                rm -f "$state/$tool.pending"
              fi
              release
            fi
          fi
        else
          # WaitMsBeforeAsync is capped at 10 s; stop polling after 20 s of execution.
          if [ $((waited - started_at)) -ge 110 ] || { [ $((waited % 5)) -eq 0 ] && step_ended; }; then
            exit 0
          fi
        fi

        sleep 0.2
        waited=$((waited + 1))
      done
    ) < /dev/null > /dev/null 2>&1 &
  '';

  commandFinishScript = pkgs.writeShellScript "agy-nvim-command-finish" ''
    input=$(cat)
    echo '{}'
    [ -n "''${NVIM:-}" ] || exit 0
    command -v nvim-log > /dev/null 2>&1 || exit 0

    raw_id=$(${jq} -r '.toolCall.id // ""' <<< "$input")
    step=$(${jq} -r '.stepIdx // ""' <<< "$input")
    art=$(${jq} -r '.artifactDirectoryPath // ""' <<< "$input")
    tool=$(printf '%s' "''${raw_id:-step-$step}" | ${pkgs.coreutils}/bin/tr -cs 'A-Za-z0-9._-' '_')

    state="''${XDG_STATE_HOME:-$HOME/.local/state}/nvim-log/agy"
    [ -d "$state" ] || exit 0
    : > "$state/$tool.done"

    lock="$state/$tool.lock"
    i=0
    while ! mkdir "$lock" 2> /dev/null; do
      i=$((i + 1))
      [ "$i" -ge 40 ] && exit 0
      sleep 0.05
    done
    trap 'rmdir "$lock" 2> /dev/null || true' EXIT

    if [ -f "$state/$tool.path" ]; then
      path=$(cat "$state/$tool.path")
      err=$(${jq} -r '.error // ""' <<< "$input")
      res=$(${jq} -r '.result // ""' <<< "$input")
      step_out="$art/.system_generated/steps/$step/output.txt"
      raw="$res"
      if [[ $res == "The tool's output was truncated"* ]] && [ -f "$step_out" ]; then
        raw=$(cat "$step_out")
      fi

      if [ -f "$state/$tool.staged" ]; then
        body=$(${pkgs.python3}/bin/python3 -c '
    import re, sys
    s = sys.stdin.read()
    s = re.sub(r"\A(?:Duration: [^\n]*\n)?Command exited with code \d+\.\n+", "", s)
    s = re.sub(r"\ACommand output:\n", "", s)
    if s.strip() == "No output from the command.":
        s = ""
    sys.stdout.write(s)
    ' <<< "$raw")
        [ -n "$body" ] && printf '%s\n' "$body" >> "$path"
      fi

      if [ -n "$err" ]; then
        code=$(${jq} -Rsr 'try (capture("[Ee]xit (?:code|status) (?<c>[0-9]+)").c) catch "failed"' <<< "$err")
      else
        code=$(${jq} -Rsr 'try (capture("Command exited with code (?<c>[0-9]+)\\.").c) catch "0"' <<< "$raw")
      fi
      nvim-log finish "$path" "$code"
    fi
    rm -f "$state/$tool.path" "$state/$tool.staged" "$state/$tool.pending"
  '';

  logContextScript = pkgs.writeShellScript "agy-nvim-log-context" ''
    cat > /dev/null
    if [ -z "''${NVIM:-}" ]; then echo '{}'; exit 0; fi
    ${jq} -n --arg msg 'This session runs in a terminal inside nvim, which has a log pane for command output.
    - Every run_command still running after two seconds shows up in the pane on its own,
      background commands right away (streaming live once backgrounded).
    - Inside the default terminal sandbox $NVIM is stripped, so do not wrap sandboxed
      commands with `nvim-log`; let the hook show them.
    - For unsandboxed commands (`BypassSandbox: true`), `nvim-log run -n 30 "<title>" -- <command> [args...]`
      (shell syntax: `-- sh -c '"'"'...'"'"'`), `nvim-log progress <current> <total> "<message>"`,
      `... | nvim-log pipe "<title>"`, and `nvim-log close` work directly.' \
      '{ injectSteps: [{ systemMessage: { systemMessage: $msg } }] }'
  '';

  hooks = (pkgs.formats.json { }).generate "agy-hooks.json" {
    nvim = {
      SessionStart = [{ type = "command"; command = "${logContextScript}"; }];
      PreToolUse = [{
        matcher = "run_command";
        hooks = [{ type = "command"; command = "${commandStartScript}"; timeout = 5; }];
      }];
      # Matched by name inside the script: the docs leave open whether a matcher
      # alternation is written `a|b` or `a\|b`.
      PostToolUse = [
        {
          matcher = "*";
          hooks = [{ type = "command"; command = "${followScript}"; timeout = 5; }];
        }
        {
          matcher = "run_command";
          hooks = [{ type = "command"; command = "${commandFinishScript}"; timeout = 5; }];
        }
      ];
    };
  };

  permissionAllow = (pkgs.formats.json { }).generate "agy-permission-allow.json" (
    [ "mcp(*)" ]
    # The Linux sandbox mounts a fresh rootfs without /nix, so a Nix-built agy
    # fails `exec /proc/self/exe` unless /nix/store and profile links are allowed.
    ++ lib.optionals pkgs.stdenv.hostPlatform.isLinux [
      "read_file(/nix/store)"
      "read_file(/nix/var/nix/profiles)"
      "read_file(/run/current-system/sw)"
      "read_file(/etc/profiles/per-user/${config.home.username})"
      "read_file(${config.home.homeDirectory}/.nix-profile)"
      "read_file(${config.home.homeDirectory}/.local/state/nix/profiles)"
    ]
  );
in
{
  programs.antigravity-cli = {
    enable = true;
    package = agy;
    # agy saves its own choices and permission grants in settings.json.
    mutableSettings = true;
    enableMcpIntegration = true;

    settings = {
      model = "Orchestrator (Neon)";
      # agy expects display labels here; CLI slugs silently fall back to the default planner.
      orchestrator = {
        planner = "Claude Opus 5.5 (Medium)";
        executor = "Gemini Neon (Medium)";
      };
      usageIndicators = [ "quota" "reset" ];
    };

    skills.humanizer = "${humanizer}";

    mcpServers = {
      codegraph.tools.codegraph_explore.eager = true;

      # Remote servers that Claude Code receives via claude.ai connectors;
      # kept out of programs.mcp.servers so Claude Code does not register them twice.
      paul-wtf-memory.serverUrl = "https://memory.paul.wtf/mcp";
      cloudflare.serverUrl = "https://mcp.cloudflare.com/mcp";
      cyperia-glitchtip.serverUrl = "https://glitchtip.cyperia.net/mcp";
      hetrixtools.serverUrl = "https://mcp.hetrixtools.net";
    };
  };

  home.packages = [ geminiReview ];

  # Merged rather than linked, so hooks added through /hooks keep working.
  home.activation.antigravityHooks = lib.hm.dag.entryAfter [ "linkGeneration" ] (
    lib.hm.generators.mkImpureConfigMerger {
      inherit pkgs;
      format = "json";
      empty = "{}";
      jqOperation = "$dynamic * $static";
      path = "${config.home.homeDirectory}/.gemini/config/hooks.json";
      staticSettings = hooks;
      mode = "600";
    }
  );

  # Union into permissions.allow instead of programs.antigravity-cli.permissions:
  # the HM module replaces the whole array, which would wipe interactive grants.
  home.activation.antigravityPermissionAllow = lib.hm.dag.entryAfter [ "antigravitySettings" ] (
    lib.hm.generators.mkImpureConfigMerger {
      inherit pkgs;
      format = "json";
      empty = "{}";
      # The merger runs jaq, which unlike jq does not create a missing .permissions on assignment.
      jqOperation = "$dynamic | .permissions = ((.permissions // {}) | .allow = (((.allow // []) + $static) | unique))";
      path = "${config.home.homeDirectory}/.gemini/antigravity-cli/settings.json";
      staticSettings = permissionAllow;
      mode = "600";
    }
  );

  programs.claude-code.skills.gemini-review = ./gemini-review-skill.md;

  programs.neovim.initLua = lib.mkAfter ''
    -- ── Antigravity (agy) ───────────────────────────────────
    local map = vim.keymap.set
    local agy = {}

    local function agy_running()
      if not (agy.term and agy.term:buf_valid()) then return false end
      local chan = vim.bo[agy.term.buf].channel
      return chan > 0 and vim.fn.jobwait({ chan }, 0)[1] == -1
    end

    local function agy_open(args)
      if agy_running() then
        agy.term:show()
        return agy.term, false
      end
      if agy.term and agy.term:buf_valid() then
        vim.api.nvim_buf_delete(agy.term.buf, { force = true })
      end
      agy.term = Snacks.terminal.open(vim.list_extend({ "agy" }, args or {}), {
        win = { position = "right", width = 0.40 },
      })
      return agy.term, true
    end

    local function agy_toggle()
      if agy_running() then agy.term:toggle() else agy_open() end
    end

    local function agy_focus()
      local term = agy_open()
      term:focus()
      vim.cmd.startinsert()
    end

    -- Typed into the prompt, not submitted. A fresh agy drops keys until its prompt is drawn,
    -- taken here as the screen having stopped changing.
    local function agy_type(text)
      local term, fresh = agy_open()
      local function send()
        if not agy_running() then return end
        vim.api.nvim_chan_send(vim.bo[term.buf].channel, text)
        term:focus()
        vim.cmd.startinsert()
      end
      if not fresh then return send() end
      local waited, calm, tick, timer = 0, 0, -1, vim.uv.new_timer()
      timer:start(250, 250, vim.schedule_wrap(function()
        waited = waited + 250
        local valid = term:buf_valid()
        if valid then
          local t = vim.api.nvim_buf_get_changedtick(term.buf)
          local drawn = table.concat(vim.api.nvim_buf_get_lines(term.buf, 0, -1, false)):find("%S")
          calm = (drawn and t == tick) and calm + 1 or 0
          tick = t
        end
        if not valid or calm >= 3 or waited >= 10000 then
          timer:stop()
          timer:close()
          if valid then send() end
        end
      end))
    end

    local function agy_mention(buf, first, last)
      local name = vim.api.nvim_buf_get_name(buf)
      if name == "" or vim.bo[buf].buftype ~= "" then
        return vim.notify("Buffer has no file to mention", vim.log.levels.WARN)
      end
      local path = vim.fn.fnamemodify(name, ":.")
      local range = first and string.format(" lines %d-%d", first, last) or ""
      agy_type("@" .. path .. range .. " ")
    end

    require("which-key").add({ { "<leader>G", group = "Antigravity" } })
    map("n", "<leader>GG", agy_toggle, { desc = "Toggle Antigravity" })
    map("n", "<leader>Gf", agy_focus, { desc = "Focus Antigravity" })
    map("n", "<leader>GC", function()
      if agy_running() then return agy_focus() end
      agy_open({ "--continue" })
    end, { desc = "Continue last conversation" })
    map("n", "<leader>Gr", function() agy_type("/resume\r") end, { desc = "Resume conversation" })
    map("n", "<leader>Gm", function() agy_type("/model\r") end, { desc = "Select model" })
    map("n", "<leader>Gb", function() agy_mention(0) end, { desc = "Mention buffer" })
    map("x", "<leader>Gs", function()
      local first, last = vim.fn.line("v"), vim.fn.line(".")
      if first > last then first, last = last, first end
      vim.api.nvim_feedkeys(vim.keycode("<Esc>"), "nx", false)
      agy_mention(0, first, last)
    end, { desc = "Mention selection" })
  '';
}
