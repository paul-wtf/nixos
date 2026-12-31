{ config, lib, pkgs, humanizer, claudeSkills, llm-agents, ... }:
let
  # DO_NOT_TRACK switches off both telemetry and the daily GitHub update check;
  # updates come through nixpkgs.
  codegraph = pkgs.symlinkJoin {
    name = "codegraph-${pkgs.codegraph.version}";
    # CodeGraph refuses Node 25 and later (colbymchenry/codegraph#81).
    paths = [ (pkgs.codegraph.override { nodejs-slim = pkgs.nodejs-slim_24; }) ];
    nativeBuildInputs = [ pkgs.makeWrapper ];
    postBuild = "wrapProgram $out/bin/codegraph --set DO_NOT_TRACK 1";
    meta.mainProgram = "codegraph";
  };

  # check.py needs numpy, Pillow and rsvg-convert, which the system python3 does not have.
  antialgorithm = pkgs.runCommand "antialgorithm-skill" { } ''
    cp -r ${claudeSkills.antialgorithm} $out
    chmod -R u+w $out
    mv $out/scripts/check.py $out/scripts/check_main.py
    cat > $out/scripts/check.py <<EOF
    import os, sys
    os.environ["PATH"] = "${lib.makeBinPath [ pkgs.librsvg ]}" + os.pathsep + os.environ.get("PATH", "")
    python = "${pkgs.python3.withPackages (ps: with ps; [ numpy pillow ])}/bin/python3"
    os.execv(python, [python, "$out/scripts/check_main.py", *sys.argv[1:]])
    EOF
  '';

  # Same entry point fix as in visualize-skill.
  tasteSkill = pkgs.runCommand "taste-skill" { } ''
    cp -r ${claudeSkills.taste-skill}/skills/taste-skill $out
    chmod -R u+w $out
    grep -rlZ --include='*.mjs' 'process\.argv\[1\]' $out | xargs -0 sed -i -E \
      '/import\.meta\.url|SELF/s/process\.argv\[1\]/(import.meta.main ? import.meta.filename : "")/g'
  '';

  # usage: claude-background-alarm <seconds> [<seconds without output>]
  # Runs next to a background command or subagent and exits 2, which wakes the agent,
  # if that is still running after the time. One that hangs never reports back.
  backgroundAlarm = pkgs.writeShellScript "claude-background-alarm" ''
    PATH=${lib.makeBinPath (with pkgs; [ coreutils findutils jq ])}:$PATH
    input=$(cat)
    field() { jq -r "$1 // empty" <<< "$input" 2> /dev/null; }
    started=$(date +%s)

    if [ "$(field .tool_response.status)" = async_launched ]; then
      id=$(field .tool_response.agentId)
      out=$(field .tool_response.outputFile)
      kind=Subagent
      check="look at the end of its transcript with \`tail -n 3 $out | cut -c1-1500\`, never at the whole file, and at the command it is running. If in doubt, ask it with SendMessage"
      # The subagent lives inside the Claude Code process, which is the parent of this script.
      running() { [ ! -e "${alarmState}/$id" ] && kill -0 "$PPID" 2> /dev/null; }
    else
      id=$(field .tool_response.backgroundTaskId)
      out=$(field .tool_response.backgroundOutputPath)
      [ -e "$out" ] || exit 0
      out=$(realpath "$out")
      # `sleep 600; echo ...` is an alarm the agent set itself.
      jq -e '.tool_input.command | test("^sleep [0-9]+[smh]?\\s*(;|&&)\\s*echo [^;&|\n]*$")' <<< "$input" > /dev/null && exit 0
      # Wakes the main session even when a subagent started the command.
      by=$(field .agent_id)
      kind="Background command"
      check="read $out, look at the CPU use and children of the process, and whether it waits for input, a lock or the network"
      running() {
        if [ -d /proc/self/fd ]; then
          [ -n "$(find /proc/[0-9]*/fd/1 -maxdepth 0 -lname "$out" -print -quit 2> /dev/null)" ]
        else
          /usr/sbin/lsof -t -a -d 1 -- "$out" > /dev/null 2>&1
        fi
      }
    fi
    [ -n "$id" ] || exit 0

    while running; do
      quiet=$(($(date +%s) - $(stat -L -c %Y "$out" 2> /dev/null || echo "$started")))
      if [ "$SECONDS" -ge "$1" ] || [ "$quiet" -ge "''${2:-$1}" ]; then
        cat >&2 <<EOF
    $kind $id''${by:+ of subagent $by} is still running after $((SECONDS / 60)) min, last output $((quiet / 60)) min ago: $(field '.tool_input.description // .tool_input.command')
    Check now whether it makes progress: $check.
    Leave it running if it moves on. If it hangs, stop it and find the cause, unless it is in the middle of a rebuild, migration or deploy: then ask the user.
    EOF
        exit 2
      fi
      sleep 10
    done
    exit 0
  '';

  alarmState = "${config.xdg.stateHome}/claude-background-alarm";

  # Tells the alarms that a subagent has ended. SubagentStop does not name the ones
  # stopped through TaskStop, where agent_id would be the caller.
  subagentDone = pkgs.writeShellScript "claude-subagent-done" ''
    PATH=${lib.makeBinPath (with pkgs; [ coreutils findutils jq ])}:$PATH
    id=$(jq -r 'if .hook_event_name == "SubagentStop" then .agent_id
      else .tool_response.task_id // .tool_input.task_id end // empty')
    case $id in "" | *[!A-Za-z0-9_-]*) exit 0 ;; esac
    mkdir -p "${alarmState}"
    find "${alarmState}" -type f -mmin +120 -delete
    : > "${alarmState}/$id"
  '';

  # The humanizer skill asks for the finished text and nothing else, so agents tend to
  # end their turn on it with the commit or PR still open. stop_hook_active keeps this
  # to one nudge, for the times when the text was all the user wanted.
  humanizerContinue = pkgs.writeShellScript "claude-humanizer-continue" ''
    PATH=${lib.makeBinPath (with pkgs; [ coreutils jq ])}:$PATH
    input=$(cat)
    [ "$(jq -r .stop_hook_active <<< "$input")" = true ] && exit 0
    transcript=$(jq -r '.agent_transcript_path // .transcript_path // empty' <<< "$input")
    [ -f "$transcript" ] || exit 0
    last=$(tail -n 200 "$transcript" | jq -Rr 'fromjson?
      | select(.isMeta != true) | .type as $type | .message.content?
      | if type == "string" then { type: "text" } else .[]? end
      | if $type == "assistant" and .type == "tool_use" then "\(.name) \(.input.skill? // "")"
        elif $type == "user" and .type == "text" then "user"
        else empty end' | tail -n 1)
    [ "$last" = "Skill humanizer" ] || exit 0
    jq -n '{ decision: "block", reason: "The humanizer was the last step of this turn. Its text is an intermediate result: use it now for the commit, PR, file or message it was written for, and carry on with the task. If the user only asked for the text itself, end the turn without repeating it." }'
  '';
in
{
  # The gopls-lsp plugin starts a bare `gopls` from PATH, the skills `node` and `python3`.
  home.packages = [ codegraph pkgs.gopls pkgs.nodejs pkgs.python3 ];

  programs.mcp = {
    enable = true;
    # Only answers in repos that have a `.codegraph/` index (`codegraph init`).
    servers.codegraph = {
      command = lib.getExe codegraph;
      args = [ "serve" "--mcp" ];
    };
  };

  # Warn if home-manager left *.hm-bak skill backups behind: Claude Code and
  # Antigravity still load directories ending in .hm-bak as live skills.
  home.activation.warnSkillBackups = lib.hm.dag.entryAfter [ "linkGeneration" ] ''
    for dir in "${config.home.homeDirectory}/.claude/skills" "${config.home.homeDirectory}/.gemini/antigravity-cli/skills"; do
      [ -d "$dir" ] || continue
      for bak in "$dir"/*.hm-bak; do
        [ -e "$bak" ] && echo "WARNING: stale skill backup still loaded by agent: $bak" >&2
      done
    done
  '';

  # Linked as whole directories: programs.claude-code.skills links every file on its
  # own, which would be thousands of links for these two.
  home.file = {
    ".claude/skills/design-taste-frontend".source = tasteSkill;
    ".claude/skills/visualize".source = pkgs.callPackage ./visualize-skill { };
  };

  # Claude Code declaratively via the home-manager module. It writes
  # ~/.claude/settings.json as a (read-only) Nix-store symlink — so change
  # settings HERE, not at runtime via /config (that would not persist).
  programs.claude-code = {
    enable = true;
    # nixos-unstable trails Claude Code releases by days; new models need the new release.
    package = llm-agents.packages.${pkgs.stdenv.hostPlatform.system}.claude-code;
    enableMcpIntegration = true;

    settings = {
      # ── existing settings carried over ───────────────────────────────
      theme   = "dark-ansi";
      tui     = "fullscreen";
      verbose = false;
      # In the user settings file a top-level effortLevel only reaches models up
      # to claude-opus-5 / claude-fable-5-1; newer ones read modelSettings.
      effortLevel = "high";
      modelSettings = lib.genAttrs [ "claude-opus-5-5" "claude-sonnet-5-5" "claude-opus-5-6" "claude-sonnet-5-6" "claude-fable-5-2" ]
        (_: { effortLevel = "high"; });
      # ── tmux ─────────────────────────────────────────────────────────
      # Agent teams run in tmux split-pane mode: every teammate gets a
      # pane of its own. "tmux" forces this (alternative: "auto" = only
      # if tmux/iTerm2 is present). Requires the experimental feature flag.
      teammateMode = "tmux";

      env = {
        CLAUDE_CODE_EXPERIMENTAL_AGENT_TEAMS = "1";

        # Auto-updater off. On NixOS the claude binary lives immutable in
        # the Nix store; the updater tries to replace it, fails, and
        # blocks startup. There is no settings.json config key for this
        # (autoUpdates in ~/.claude.json is only app state) — the env variable
        # is the reliable kill switch and is applied before the updater
        # check. Updates come exclusively via nixos-rebuild.
        # DISABLE_UPDATES = "1" would additionally block manual `claude update`.
        DISABLE_AUTOUPDATER = "1";
      };

      permissions = {
        defaultMode = "auto";
        # Allow tmux commands without confirmation (send-keys, split-window, …).
        allow = [ "Bash(tmux:*)" "mcp__plugin_hm_codegraph__*" ];
      };

      # Enable plugins declaratively. Format: "<plugin>@<marketplace>" = true.
      # Claude Code registers the marketplace "claude-plugins-official"
      # (anthropics/claude-plugins-official) itself on first start; here we only
      # set the enable flag — no interactive /plugin install needed (that would
      # want to write to the read-only settings.json and fail). code-review and
      # frontend-design live as first-party plugins directly in the marketplace
      # repo; superpowers (github.com/obra/superpowers) is fetched by Claude on
      # activation.
      enabledPlugins = {
        "superpowers@claude-plugins-official"     = true;
        "frontend-design@claude-plugins-official" = true;
        "code-review@claude-plugins-official"     = true;
        "gopls-lsp@claude-plugins-official"       = true;
      };

      # A hook can wake the agent only once, by exiting, so each alarm is its own entry.
      hooks.PostToolUse = [
        {
          matcher = "Bash|Agent";
          hooks = map ({ after, args }: {
            type = "command";
            command = "${backgroundAlarm}";
            # With args there is no shell in between, which the $PPID check relies on.
            inherit args;
            asyncRewake = true;
            timeout = after + 60;
          }) [
            { after = 600; args = [ "600" "300" ]; }
            { after = 1800; args = [ "1800" ]; }
            { after = 3600; args = [ "3600" ]; }
          ];
        }
        {
          matcher = "TaskStop";
          hooks = [{ type = "command"; command = "${subagentDone}"; }];
        }
      ];
      hooks.SubagentStop = [{
        hooks = [
          { type = "command"; command = "${subagentDone}"; }
          { type = "command"; command = "${humanizerContinue}"; }
        ];
      }];
      hooks.Stop = [{
        hooks = [{ type = "command"; command = "${humanizerContinue}"; }];
      }];
    };

    skills = {
      humanizer = "${humanizer}";
      antialgorithm = "${antialgorithm}";
      scrolltide-ai-studio = "${claudeSkills.ai-studio-skill}/skills/scrolltide-ai-studio";
      taste-copywriting = "${claudeSkills.taste-skill}/skills/taste-copywriting";
    };

    # Overrides programs.mcp.servers.codegraph to keep Claude's alwaysLoad flag.
    mcpServers.codegraph = {
      type = "stdio";
      command = lib.getExe codegraph;
      args = [ "serve" "--mcp" ];
      alwaysLoad = true;
    };
  };
}
