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

  managedSettings = (pkgs.formats.json { }).generate "gemini-managed-settings.json" {
    security.auth.selectedType = "oauth-personal";
    general.enableAutoUpdate = false;
    privacy.usageStatisticsEnabled = false;
    hooks.AfterTool = [{
      matcher = "run_shell_command";
      hooks = [{ type = "command"; command = "${shellLogHook}"; }];
    }];
  };

  # Gemini writes its own choices into ~/.gemini/settings.json and replaces a home-manager symlink
  # there. Its read-only system layer is no way out: Gemini skips it unless the directory is owned
  # by root, and the single-user store is not. So the managed keys are merged into the user file.
  mergeSettings = pkgs.writeShellScript "gemini-merge-settings" ''
    f=$1
    mkdir -p "$(dirname "$f")"
    current='{}'
    if [ -L "$f" ]; then
      rm -f "$f"
    elif [ -s "$f" ]; then
      current=$(cat "$f")
    fi
    tmp=$(mktemp "$f.XXXXXX")
    if printf '%s' "$current" | ${lib.getExe pkgs.jq} -s '.[0] * .[1]' - ${managedSettings} > "$tmp"; then
      chmod 600 "$tmp"
      mv "$tmp" "$f"
    else
      rm -f "$tmp"
      echo "gemini: could not merge the managed settings into $f, left it as it is" >&2
    fi
  '';

  # NO_BROWSER: without a display the Google login would wait for a browser that never opens.
  geminiWrapped = pkgs.symlinkJoin {
    name = "gemini-cli-${gemini.version}";
    paths = [ gemini ];
    nativeBuildInputs = [ pkgs.makeWrapper ];
    postBuild = ''
      wrapProgram $out/bin/gemini --set-default NO_BROWSER true
    '';
    meta.mainProgram = "gemini";
  };

  geminiReview = pkgs.writeShellApplication {
    name = "gemini-review";
    runtimeInputs = with pkgs; [ git python3 ];
    text = ''
      export GEMINI_BIN="''${GEMINI_BIN:-${lib.getExe geminiWrapped}}"
      exec python3 ${./gemini-review.py} "$@"
    '';
  };
in
{
  home.packages = [ geminiWrapped geminiReview ];

  home.activation.geminiSettings = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
    run ${mergeSettings} "$HOME/.gemini/settings.json"
  '';

  programs.claude-code.skills.gemini-review = ./gemini-review-skill.md;

  programs.neovim.initLua = lib.mkAfter ''
    vim.keymap.set("n", "<leader>G", function()
      Snacks.terminal.toggle("gemini", { win = { position = "right", width = 0.4 } })
    end, { desc = "Toggle Gemini" })
  '';
}
