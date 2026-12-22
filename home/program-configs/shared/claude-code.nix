{ config, lib, pkgs, humanizer, llm-agents, ... }:
let
  # DO_NOT_TRACK switches off both telemetry and the daily GitHub update check;
  # updates come through nixpkgs.
  codegraph = pkgs.symlinkJoin {
    name = "codegraph-${pkgs.codegraph.version}";
    paths = [ pkgs.codegraph ];
    nativeBuildInputs = [ pkgs.makeWrapper ];
    postBuild = "wrapProgram $out/bin/codegraph --set DO_NOT_TRACK 1";
    meta.mainProgram = "codegraph";
  };
in
{
  # The gopls-lsp plugin starts a bare `gopls` from PATH.
  home.packages = [ codegraph pkgs.gopls ];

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
      modelSettings = lib.genAttrs [ "claude-opus-5-5" "claude-sonnet-5-5" "claude-opus-5-6" "claude-sonnet-5-6" ]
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
    };

    skills.humanizer = "${humanizer}";

    # Overrides programs.mcp.servers.codegraph to keep Claude's alwaysLoad flag.
    mcpServers.codegraph = {
      type = "stdio";
      command = lib.getExe codegraph;
      args = [ "serve" "--mcp" ];
      alwaysLoad = true;
    };
  };
}
