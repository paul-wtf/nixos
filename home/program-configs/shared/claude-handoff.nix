{ lib, pkgs, ... }:
let
  # Ends the calling session, so it runs detached and waits for that session's turn to finish.
  switchScript = pkgs.writeShellApplication {
    name = "claude-handoff-switch";
    runtimeInputs = with pkgs; [ coreutils jq neovim-unwrapped tmux ];
    text = ''
      dir=$1
      shift
      for _ in $(seq 60); do
        status=$(claude agents --json 2> /dev/null \
          | jq -r --arg s "''${CLAUDE_CODE_SESSION_ID:-}" '.[] | select(.sessionId == $s) | .status') || status=""
        [ "$status" = busy ] || break
        sleep 1
      done
      if [ -n "''${NVIM:-}" ]; then
        payload=$(jq -rn --arg cwd "$dir" '{ cwd: $cwd, args: $ARGS.positional } | tojson | @base64' --args -- "$@")
        timeout 5 nvim --server "$NVIM" --remote-expr "v:lua.ClaudeHandoff(\"$payload\")"
      else
        tmux respawn-pane -k -t "$TMUX_PANE" -c "$dir" "$(command -v claude)" "$@"
      fi
    '';
  };

  handoff = pkgs.writeShellApplication {
    name = "claude-handoff";
    runtimeInputs = with pkgs; [ coreutils git ];
    text = ''
      if [ $# -ne 2 ]; then
        echo "usage: claude-handoff <session-name> <plan-file>" >&2
        exit 2
      fi
      name=$1
      plan=$(realpath -e -- "$2")
      dir=$(dirname "$plan")
      if ! git -C "$dir" ls-files --error-unmatch -- "$plan" > /dev/null 2>&1 \
        || ! git -C "$dir" diff --quiet HEAD -- "$plan"; then
        echo "claude-handoff: commit $plan first" >&2
        exit 1
      fi
      dir=$(git -C "$dir" rev-parse --show-toplevel)

      # Not a background session (claude --bg): those never connect to the editor on their own.
      args=(--model opus --effort high --name "$name"
        "Use superpowers:subagent-driven-development to execute the implementation plan $plan. The plan was reviewed and approved in the design session, with subagent-driven execution chosen. Start right away.")

      if [ -n "''${NVIM:-}" ] || [ -n "''${TMUX_PANE:-}" ]; then
        nohup ${lib.getExe switchScript} "$dir" "''${args[@]}" < /dev/null > /dev/null 2>&1 &
        echo "As soon as this turn ends, this session closes and $name starts here on Opus."
      else
        echo "Neither nvim nor tmux here, start the session with:"
        printf 'cd %q && claude' "$dir"
        printf ' %q' "''${args[@]}"
        echo
      fi
    '';
  };
in
{
  home.packages = [ handoff ];

  programs.neovim.initLua = lib.mkAfter ''
    function _G.ClaudeHandoff(payload)
      local a = vim.json.decode(vim.base64.decode(payload))
      vim.schedule(function()
        local terminal = require("claudecode.terminal")
        local old = terminal.get_active_terminal_bufnr()
        local win = vim.api.nvim_get_current_win()
        local focused = old == nil or vim.api.nvim_get_current_buf() == old
        terminal.close()
        local args = table.concat(vim.tbl_map(vim.fn.shellescape, a.args), " ")
        -- claudecode.nvim drops a cwd override unless its config sets one too.
        local cwd = vim.fn.chdir(a.cwd)
        if focused then
          terminal.open({}, args)
        else
          terminal.ensure_visible({}, args)
        end
        if cwd ~= "" then vim.fn.chdir(cwd) end
        -- Snacks enters a newly created terminal window even without focus.
        if not focused then vim.api.nvim_set_current_win(win) end
      end)
      return 0
    end
  '';
}
