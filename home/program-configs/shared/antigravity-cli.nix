{ config, lib, pkgs, humanizer, llm-agents, ... }:
let
  agy = llm-agents.packages.${pkgs.stdenv.hostPlatform.system}.antigravity-cli;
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

  logContextScript = pkgs.writeShellScript "agy-nvim-log-context" ''
    cat > /dev/null
    if [ -z "''${NVIM:-}" ]; then echo '{}'; exit 0; fi
    ${jq} -n --arg msg 'This session runs in a terminal inside nvim, which has a log pane for command output.
    - Commands do not show up there on their own. For anything that runs longer than a few seconds
      (builds, test suites, deploys), use `nvim-log run -n 30 "<title>" -- <command> [args...]`
      (shell syntax: `-- sh -c '"'"'...'"'"'`): the full output goes to the pane, you get the last 30
      lines, and the exit code is the command'"'"'s. Programs that buffer when piped (Python) need
      their unbuffered flag.
    - During multi-step work report progress with `nvim-log progress <current> <total> "<message>"`.
    - `... | nvim-log pipe "<title>"` tees a pipeline into the pane; `nvim-log close` closes it.' \
      '{ injectSteps: [{ systemMessage: { systemMessage: $msg } }] }'
  '';

  hooks = (pkgs.formats.json { }).generate "agy-hooks.json" {
    nvim = {
      SessionStart = [{ type = "command"; command = "${logContextScript}"; }];
      # Matched by name inside the script: the docs leave open whether a matcher
      # alternation is written `a|b` or `a\|b`.
      PostToolUse = [{
        matcher = "*";
        hooks = [{ type = "command"; command = "${followScript}"; timeout = 5; }];
      }];
    };
  };

  # The Linux sandbox mounts a fresh rootfs without /nix, so a Nix-built agy
  # fails `exec /proc/self/exe` unless /nix/store and profile links are allowed.
  sandboxAllow = (pkgs.formats.json { }).generate "agy-sandbox-allow.json" [
    "read_file(/nix/store)"
    "read_file(/nix/var/nix/profiles)"
    "read_file(/run/current-system/sw)"
    "read_file(/etc/profiles/per-user/${config.home.username})"
    "read_file(${config.home.homeDirectory}/.nix-profile)"
    "read_file(${config.home.homeDirectory}/.local/state/nix/profiles)"
  ];
in
{
  programs.antigravity-cli = {
    enable = true;
    package = agy;
    # agy saves its own choices and permission grants in settings.json.
    mutableSettings = true;
    enableMcpIntegration = true;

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
  home.activation.antigravitySandboxAllow = lib.mkIf pkgs.stdenv.hostPlatform.isLinux (
    lib.hm.dag.entryAfter [ "antigravitySettings" ] (
      lib.hm.generators.mkImpureConfigMerger {
        inherit pkgs;
        format = "json";
        empty = "{}";
        # The merger runs jaq, which unlike jq does not create a missing .permissions on assignment.
        jqOperation = "$dynamic | .permissions = ((.permissions // {}) | .allow = (((.allow // []) + $static) | unique))";
        path = "${config.home.homeDirectory}/.gemini/antigravity-cli/settings.json";
        staticSettings = sandboxAllow;
        mode = "600";
      }
    )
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
