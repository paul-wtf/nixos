{ lib, pkgs, llm-agents, ... }:
let
  gemini = llm-agents.packages.${pkgs.stdenv.hostPlatform.system}.gemini-cli;

  # Gemini keeps no output file to follow live, so the pane gets each command once it has finished.
  shellLogHook = pkgs.writeShellScript "gemini-nvim-shell-log" ''
    [ -n "''${NVIM:-}" ] || exit 0
    jq=${lib.getExe pkgs.jq}
    input=$(cat)
    dir="''${XDG_STATE_HOME:-$HOME/.local/state}/nvim-log"
    mkdir -p "$dir"
    f=$(mktemp "$dir/$(date +%Y%m%d-%H%M%S)-gemini-XXXXXX.log")
    $jq -r '"$ " + .tool_input.command, "",
      (.tool_response.returnDisplay // .tool_response.llmContent // "" | if type == "string" then . else tojson end)' \
      <<< "$input" > "$f"
    title=$($jq -r '"gemini: " + (.tool_input.description // (.tool_input.command | split("\n")[0]))' <<< "$input")
    code=$($jq -r '((.tool_response.llmContent // "") | tostring | capture("Exit Code: (?<c>[0-9]+)").c)
      // (if .tool_response.error then "failed" else "0" end)' <<< "$input")
    nvim-log show "$f" "$title"
    nvim-log finish "$f" "$code"
  '';

  geminiReview = pkgs.writeShellApplication {
    name = "gemini-review";
    runtimeInputs = with pkgs; [ git python3 ];
    text = ''
      export GEMINI_BIN="''${GEMINI_BIN:-${lib.getExe gemini}}"
      exec python3 ${./gemini-review.py} "$@"
    '';
  };
in
{
  programs.antigravity-cli = {
    enable = true;
    package = gemini;
    settings = {
      security.auth.selectedType = "oauth-personal";
      general.enableAutoUpdate = false;
      privacy.usageStatisticsEnabled = false;
      hooks.AfterTool = [{
        matcher = "run_shell_command";
        hooks = [{ type = "command"; command = "${shellLogHook}"; }];
      }];
    };
  };

  # Without a display Gemini's Google login would wait for a browser that never opens.
  home.sessionVariables.NO_BROWSER = "true";

  home.packages = [ geminiReview ];

  programs.claude-code.skills.gemini-review = ./gemini-review-skill.md;

  programs.neovim.initLua = lib.mkAfter ''
    vim.keymap.set("n", "<leader>G", function()
      Snacks.terminal.toggle("gemini", { env = { NO_BROWSER = "true" }, win = { position = "right", width = 0.4 } })
    end, { desc = "Toggle Gemini" })
  '';
}
