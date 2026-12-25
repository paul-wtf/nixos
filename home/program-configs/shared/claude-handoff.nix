{ lib, pkgs, ... }:
let
  # Ends the calling session, so it runs detached and waits for that session's turn to finish.
  switchScript = pkgs.writeShellApplication {
    name = "claude-handoff-switch";
    runtimeInputs = with pkgs; [ coreutils jq neovim-unwrapped tmux ];
    text = ''
      id=$1
      for _ in $(seq 60); do
        status=$(claude agents --json 2> /dev/null \
          | jq -r --arg s "''${CLAUDE_CODE_SESSION_ID:-}" '.[] | select(.sessionId == $s) | .status') || status=""
        [ "$status" = busy ] || break
        sleep 1
      done
      if [ -n "''${NVIM:-}" ]; then
        timeout 5 nvim --server "$NVIM" --remote-expr "v:lua.ClaudeHandoff(\"$id\")"
      else
        tmux respawn-pane -k -t "$TMUX_PANE" "$(command -v claude)" attach "$id"
      fi
    '';
  };

  handoff = pkgs.writeShellApplication {
    name = "claude-handoff";
    runtimeInputs = with pkgs; [ coreutils git gnused ];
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
      cd "$(git -C "$dir" rev-parse --show-toplevel)"

      prompt="Use superpowers:subagent-driven-development to execute the implementation plan $plan.
      The plan was reviewed and approved in the design session, with subagent-driven execution chosen. Start right away."

      # bgIsolation: superpowers picks the worktree itself; a second one could miss the plan's branch.
      out=$(claude --bg --model opus --effort high --name "$name" \
        --settings '{"worktree":{"bgIsolation":"none"}}' "$prompt" 2>&1) || { echo "$out" >&2; exit 1; }
      id=$(sed -nE 's/^backgrounded · ([0-9a-f]+) .*/\1/p' <<< "$out")
      if [ -z "$id" ]; then
        echo "claude-handoff: no session id in the output of claude --bg:" >&2
        echo "$out" >&2
        exit 1
      fi

      echo "Started $name ($id) on Opus."
      if [ -n "''${NVIM:-}" ] || [ -n "''${TMUX_PANE:-}" ]; then
        nohup ${lib.getExe switchScript} "$id" < /dev/null > /dev/null 2>&1 &
        echo "This terminal switches to it as soon as this turn ends, and this session closes."
      else
        echo "Neither nvim nor tmux here, open it with: claude attach $id"
      fi
    '';
  };
in
{
  home.packages = [ handoff ];

  programs.neovim.initLua = lib.mkAfter ''
    function _G.ClaudeHandoff(id)
      vim.schedule(function()
        local terminal = require("claudecode.terminal")
        local old = terminal.get_active_terminal_bufnr()
        local win = vim.api.nvim_get_current_win()
        local focused = old == nil or vim.api.nvim_get_current_buf() == old
        terminal.close()
        if focused then
          terminal.open({}, "attach " .. id)
        else
          terminal.ensure_visible({}, "attach " .. id)
          -- Snacks enters a newly created terminal window even without focus.
          vim.api.nvim_set_current_win(win)
        end
      end)
      return 0
    end
  '';
}
