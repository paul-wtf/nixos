{ config, lib, pkgs, palette, ... }:
let
  base16Colors = lib.filterAttrs (name: _: lib.hasPrefix "base" name) palette.hex
    // { base03 = palette.hex.muted; };

  # home-manager defines fish aliases only for interactive shells, and `fish -i` would also run
  # the interactive init (gpg updatestartuptty, prompt setup).
  runAliases = pkgs.writeText "nvim-run-aliases.fish" (lib.concatLines
    (lib.mapAttrsToList (name: cmd: "alias ${name} ${lib.escapeShellArg cmd}")
      config.programs.fish.shellAliases));

  runSudo = import ./sudo-askpass-wrapper.nix { inherit lib pkgs; };

  # $NVIM is only set when Claude runs in nvim's own terminal.
  followScript = pkgs.writeShellScript "claude-nvim-follow" ''
    [ -n "''${NVIM:-}" ] || exit 0
    expr=$(${lib.getExe pkgs.jq} -r '
      { path: .tool_input.file_path,
        needle: ((.tool_input.new_string // .tool_input.edits[0].new_string // "")
                 | split("\n") | max_by(length) // "" | gsub("^\\s+|\\s+$"; "")) }
      | "v:lua.ClaudeFollow(\"" + (tojson | @base64) + "\")"
    ') || exit 0
    ${pkgs.coreutils}/bin/timeout 2 ${lib.getExe pkgs.neovim-unwrapped} \
      --server "$NVIM" --remote-expr "$expr" > /dev/null 2>&1
    exit 0
  '';

  nvimLog = pkgs.writeShellApplication {
    name = "nvim-log";
    runtimeInputs = with pkgs; [ coreutils findutils jq neovim-unwrapped ];
    text = ''
      usage() {
        cat >&2 <<'EOF'
      usage: nvim-log run [-n lines] [title] -- command [args...]
             nvim-log pipe [title]
             nvim-log show [--replace old-file] file [title]
             nvim-log progress current total [message]
             nvim-log finish file [code|failed]
             nvim-log close
      EOF
        exit 2
      }

      call() {
        [ -n "''${NVIM:-}" ] || return 0
        local b64
        b64=$(jq -rn --arg op "$@" '$ARGS.named | tojson | @base64')
        timeout 2 nvim --server "$NVIM" --remote-expr "v:lua.ClaudeLog(\"$b64\")" > /dev/null 2>&1 || true
      }

      new_log() {
        local dir slug
        dir="''${XDG_STATE_HOME:-$HOME/.local/state}/nvim-log"
        # Inside a read-only terminal sandbox $XDG_STATE_HOME is not writable.
        if ! mkdir -p "$dir" 2> /dev/null || [ ! -w "$dir" ]; then
          dir="''${TMPDIR:-/tmp}/nvim-log-$(id -u)"
          mkdir -p "$dir"
        fi
        find "$dir" -name '*.log' -mtime +7 -delete 2> /dev/null || true
        slug=$(printf '%s' "$1" | tr -cs 'A-Za-z0-9._-' '-' | cut -c1-40)
        log_file=$(realpath -m "$dir/$(date +%Y%m%d-%H%M%S)-$$-$slug.log")
        : > "$log_file"
      }

      # The log a progress call belongs to: the one of `nvim-log run` around it, else the
      # Claude task file or nvim-log file the nearest ancestor writes its stdout to.
      log_target() {
        if [ -n "''${CLAUDE_NVIM_LOG:-}" ]; then printf '%s' "$CLAUDE_NVIM_LOG"; return; fi
        local pid=$$ out stat
        while [ "$pid" -gt 1 ]; do
          out=$(readlink "/proc/$pid/fd/1" 2> /dev/null) || out=""
          case $out in */tasks/*.output|*/tasks/task-*.log|*/nvim-log/*.log) printf '%s' "$out"; return ;; esac
          stat=$(cat "/proc/$pid/stat" 2> /dev/null) || return 0
          read -r _ pid _ <<< "''${stat##*) }"
        done
      }

      [ $# -gt 0 ] || usage
      cmd=$1
      shift
      case $cmd in
        run)
          title=""
          lines=""
          if [ "''${1:-}" = "-n" ]; then lines=''${2:-}; shift 2 || usage; fi
          if [ "''${1:-}" != "--" ]; then title=''${1:-}; shift || true; fi
          [ "''${1:-}" = "--" ] || usage
          shift
          [ $# -gt 0 ] || usage
          [ -n "$title" ] || title="$*"
          if [ -z "''${NVIM:-}" ] && [ -z "$lines" ]; then exec "$@"; fi
          new_log "$title"
          call show --arg path "$log_file" --arg title "$title"
          export CLAUDE_NVIM_LOG=$log_file
          set +e
          if [ -n "$lines" ]; then
            "$@" >> "$log_file" 2>&1
            rc=$?
            tail -n "$lines" "$log_file"
          else
            "$@" 2>&1 | tee -a "$log_file"
            rc=''${PIPESTATUS[0]}
          fi
          set -e
          call finish --arg path "$log_file" --argjson code "$rc"
          exit "$rc"
          ;;
        pipe)
          title=''${1:-output}
          [ -n "''${NVIM:-}" ] || exec cat
          new_log "$title"
          call show --arg path "$log_file" --arg title "$title"
          tee -a "$log_file"
          call finish --arg path "$log_file"
          ;;
        show)
          replace=""
          if [ "''${1:-}" = "--replace" ]; then replace=''${2:-}; shift 2 || usage; fi
          [ $# -ge 1 ] || usage
          if [ -n "$replace" ]; then
            call show --arg path "$(realpath -m "$1")" --arg title "''${2:-$(basename "$1")}" \
              --arg replace "$(realpath -m "$replace")"
          else
            call show --arg path "$(realpath -m "$1")" --arg title "''${2:-$(basename "$1")}"
          fi
          ;;
        progress)
          [ $# -ge 2 ] || usage
          target=$(log_target)
          if [ -n "$target" ]; then
            call progress --argjson current "$1" --argjson total "$2" --arg message "''${*:3}" \
              --arg path "$target"
          else
            call progress --argjson current "$1" --argjson total "$2" --arg message "''${*:3}"
          fi
          ;;
        finish)
          [ $# -ge 1 ] || usage
          if [ "''${2:-}" = failed ]; then
            call finish --arg path "$(realpath -m "$1")" --argjson failed true
          elif [ $# -ge 2 ]; then
            call finish --arg path "$(realpath -m "$1")" --argjson code "$2"
          else
            call finish --arg path "$(realpath -m "$1")"
          fi
          ;;
        close)
          call close
          ;;
        *)
          usage
          ;;
      esac
    '';
  };

  # Claude Code writes task output to <tmp>/claude-<uid>/<project>/<process>/tasks/<id>.output.
  # <process> equals session_id only until a resume, so the hooks search the whole project;
  # <project> is the directory of transcript_path.
  setProject = ''project="''${TMPDIR:-/tmp}"/claude-$(id -u)/$(basename "$(dirname "$($jq -r .transcript_path <<< "$input")")")'';

  setState = ''state="''${XDG_STATE_HOME:-$HOME/.local/state}/nvim-log/tools"; mkdir -p "$state"'';

  # Claude Code runs each command as `bash -c '... && eval '<command>' ...'` with stdout on its
  # task file, so the shell whose argv holds the quoted command names the file.
  wrapperNeedle = pkgs.writeText "claude-nvim-wrapper-needle.jq" ''
    "eval '" + (.tool_input.command | gsub("'"; "'\"'\"'")) + "'"
  '';

  taskShells = ''
    needle=$($jq -r -f ${wrapperNeedle} <<< "$input")
    first=''${needle%%$'\n'*}
    task_shells() {
      local f c out
      for f in $(grep -laF -- "$first" /proc/[0-9]*/cmdline 2> /dev/null); do
        c=$(tr '\0' '\1' 2> /dev/null < "$f") || continue
        [[ $c == *"$needle"* ]] || continue
        out=$(readlink "''${f%cmdline}fd/1" 2> /dev/null) || continue
        case $out in "$project"/*/tasks/*.output) ;; *) continue ;; esac
        f=''${f#/proc/}
        echo "''${f%%/*} $out"
      done
    }
    claim() { ( set -C; : > "$state/$(basename "$1" .output).claim" ) 2> /dev/null; }
  '';

  backgroundLogScript = pkgs.writeShellScript "claude-nvim-background-log" ''
    [ -n "''${NVIM:-}" ] || exit 0
    input=$(cat)
    jq=${lib.getExe pkgs.jq}
    task=$($jq -r '.tool_response.backgroundTaskId // empty' <<< "$input")
    [ -n "$task" ] || exit 0
    title=$($jq -r '.tool_input.description // .tool_input.command' <<< "$input")
    ${setProject}
    ${setState}
    ${taskShells}
    for _ in 1 2 3 4 5 6 7 8 9 10; do
      for f in "$project"/*/tasks/"$task".output; do
        [ -e "$f" ] || continue
        claim "$f" || true
        ${lib.getExe nvimLog} show "$f" "$title"
        pid=""
        if [ -d /proc/self ]; then
          while read -r p out; do [ "$out" = "$f" ] && pid=$p; done < <(task_shells)
        elif [ -x /usr/sbin/lsof ]; then
          pid=$(/usr/sbin/lsof -t -- "$f" 2>/dev/null | head -n 1 || true)
        fi
        (
          [ -z "$pid" ] || ${pkgs.coreutils}/bin/tail --pid="$pid" -f /dev/null
          exec ${lib.getExe nvimLog} finish "$f"
        ) < /dev/null > /dev/null 2>&1 &
        exit 0
      done
      sleep 0.1
    done
    exit 0
  '';

  # Foreground commands also write to a task file, which Claude Code deletes when they end and
  # the payload never names. Rewriting the command via updatedInput instead makes permission
  # rules and the safety checks judge the wrapper rather than the command.
  foregroundLogScript = pkgs.writeShellScript "claude-nvim-foreground-log" ''
    [ -n "''${NVIM:-}" ] || exit 0
    jq=${lib.getExe pkgs.jq}
    input=$(cat)
    $jq -e '.tool_input.run_in_background != true
      and (.tool_input.command | contains("nvim-log") | not)' <<< "$input" > /dev/null || exit 0
    tool=$($jq -r '.tool_use_id' <<< "$input")
    title=$($jq -r '.tool_input.description // (.tool_input.command | split("\n")[0])' <<< "$input")
    ${setState}
    find "$state" -type f -mmin +60 -delete 2> /dev/null || true
    : > "$state/$tool.pending"
    shopt -s nullglob
    ${setProject}
    ${taskShells}
    before=" $(echo "$project"/*/tasks/*.output) "
    (
      sleep 2
      rm -f "$state/$tool.pending"
      [ -e "$state/$tool.done" ] && { rm -f "$state/$tool.done"; exit 0; }
      pick() {
        echo "$1" > "$state/$tool.path"
        exec ${lib.getExe nvimLog} show "$1" "$title"
      }
      if [ -d /proc/self ]; then
        while read -r _ f; do claim "$f" && pick "$f"; done < <(task_shells)
        exit 0
      fi
      # Without /proc the newest unclaimed file is the best guess.
      for f in "$project"/*/tasks/*.output; do
        case $before in *" $f "*) continue ;; esac
        claim "$f" && pick "$f"
      done
    ) < /dev/null > /dev/null 2>&1 &
  '';

  foregroundFinishScript = pkgs.writeShellScript "claude-nvim-foreground-finish" ''
    [ -n "''${NVIM:-}" ] || exit 0
    jq=${lib.getExe pkgs.jq}
    input=$(cat)
    tool=$($jq -r '.tool_use_id' <<< "$input")
    state="''${XDG_STATE_HOME:-$HOME/.local/state}/nvim-log/tools"
    if [ -e "$state/$tool.path" ]; then
      f=$(cat "$state/$tool.path")
      rm -f "$state/$tool.path"
      code=$($jq -r 'if .hook_event_name == "PostToolUseFailure"
        then ((.error // "" | tostring | capture("[Ee]xit code (?<c>[0-9]+)").c) // "failed")
        else "0" end' <<< "$input")
      exec ${lib.getExe nvimLog} finish "$f" "$code"
    elif [ -e "$state/$tool.pending" ]; then
      : > "$state/$tool.done"
    fi
  '';

  logContextScript = pkgs.writeShellScript "claude-nvim-log-context" ''
    [ -n "''${NVIM:-}" ] || exit 0
    cat <<'EOF'
    This session runs in a terminal inside nvim, which has a log pane for command output.
    - Every Bash command still running after two seconds shows up in the pane on its own,
      background commands right away. The pane shows what the command prints, after any
      `| tail` or `> /dev/null` inside it.
    - To keep the full output in the pane but only its last lines in your context, use
      `nvim-log run -n 30 "<title>" -- <command> [args...]` (shell syntax: `-- sh -c '...'`)
      instead of piping into tail; the exit code is the command's. Programs that buffer
      when piped (Python) need their unbuffered flag.
    - During multi-step work (migrations, batch jobs, rollouts) report progress with
      `nvim-log progress <current> <total> "<message>"`.
    - `... | nvim-log pipe "<title>"` tees a pipeline into the pane; `nvim-log close` closes it.
    EOF
  '';
in
{
  imports = [ ./neovim-go.nix ];

  home.packages = [ nvimLog ];

  programs.claude-code.settings.hooks = {
    PostToolUse = [
      # Auto mode applies edits without a permission prompt, so claudecode.nvim never
      # gets a diff to show; this opens the edited file in nvim instead.
      {
        matcher = "Edit|Write|MultiEdit";
        hooks = [{ type = "command"; command = "${followScript}"; }];
      }
      {
        matcher = "Bash";
        hooks = [
          { type = "command"; command = "${backgroundLogScript}"; }
          { type = "command"; command = "${foregroundFinishScript}"; }
        ];
      }
    ];
    PostToolUseFailure = [{
      matcher = "Bash";
      hooks = [{ type = "command"; command = "${foregroundFinishScript}"; }];
    }];
    PreToolUse = [{
      matcher = "Bash";
      hooks = [{ type = "command"; command = "${foregroundLogScript}"; }];
    }];
    SessionStart = [{
      hooks = [{ type = "command"; command = "${logContextScript}"; }];
    }];
  };

  programs.neovim = {
    enable = true;
    # User sessions only: on NixOS, root keeps vim from common/programs.nix.
    defaultEditor = true;
    vimAlias = true;

    extraPackages = with pkgs; [ nixd ripgrep fd fzf ];

    plugins = with pkgs.vimPlugins; [
      (nvim-treesitter.withPlugins (p: with p; [
        bash c diff dockerfile fish git_config gitcommit gitignore go gomod
        gosum gotmpl gowork java json kotlin lua make markdown markdown_inline
        nix python rust toml vim vimdoc yaml
      ]))
      nvim-treesitter-textobjects
      nvim-lspconfig
      blink-cmp
      friendly-snippets
      mini-pairs
      base16-nvim
      lualine-nvim
      nvim-web-devicons
      which-key-nvim
      fzf-lua
      gitsigns-nvim
      diffview-nvim
      snacks-nvim
      claudecode-nvim
    ];

    initLua = lib.mkMerge [
      (lib.mkOrder 100 ''
        vim.g.mapleader = " "
        vim.g.maplocalleader = " "
      '')
      ''
        -- ── Colors ──────────────────────────────────────────────
        vim.o.termguicolors = true
        -- Pinned: a terminal that later reports a light background would reset every highlight.
        vim.o.background = "dark"
        require("base16-colorscheme").setup(${lib.generators.toLua { } base16Colors})

        local function restyle(groups, changes)
          for _, group in ipairs(groups) do
            local old = vim.api.nvim_get_hl(0, { name = group, link = false })
            vim.api.nvim_set_hl(0, group, vim.tbl_extend("force", old, changes))
          end
        end
        -- base16 fills these, which would cover the terminal's transparent ground.
        restyle({
          "Normal", "NormalNC", "LineNr", "CursorLineNr", "SignColumn", "FoldColumn", "Folded",
          "Conceal", "VertSplit", "StatusLine", "StatusLineNC", "TabLineFill", "TabLineSel",
          "Pmenu", "BlinkCmpMenu", "BlinkCmpMenuBorder", "Error", "ErrorMsg",
          "GitGutterAdd", "GitGutterChange", "GitGutterDelete",
          "DiffAdded", "DiffFile", "DiffLine", "DiffNewFile", "DiffRemoved",
          "DiffviewNormal", "DiffviewSignColumn",
        }, { bg = "NONE" })
        vim.api.nvim_set_hl(0, "@diff.plus", { link = "DiffAdded" })
        vim.api.nvim_set_hl(0, "@diff.minus", { link = "DiffRemoved" })
        vim.api.nvim_set_hl(0, "@diff.delta", { link = "GitGutterChange" })
        -- base16 puts popups on base00, which is the ground itself.
        restyle({
          "NormalFloat", "FloatBorder", "BlinkCmpDoc", "BlinkCmpDocBorder",
          "BlinkCmpSignatureHelp", "BlinkCmpSignatureHelpBorder",
        }, { bg = "${palette.hex.panel}" })
        -- base16's diff fills barely show on black.
        local function mix(color, share)
          local result = "#"
          for i = 2, 6, 2 do
            local ground = tonumber(("${palette.hex.bg}"):sub(i, i + 1), 16)
            local channel = tonumber(color:sub(i, i + 1), 16)
            result = result .. string.format("%02x", math.floor(ground + (channel - ground) * share + 0.5))
          end
          return result
        end
        restyle({ "DiffAdd" }, { bg = mix("${palette.hex.base0B}", 0.2) })
        restyle({ "DiffDelete" }, { bg = mix("${palette.hex.base08}", 0.35) })
        restyle({ "DiffChange" }, { bg = "${palette.hex.surface}" })
        -- With a text color, because comments have the same gray as the fill.
        restyle({ "DiffText", "Visual" },
          { fg = "${palette.hex.fg}", bg = "${palette.hex.line}", bold = true })
        restyle({ "BlinkCmpMenuSelection" }, { bg = "${palette.hex.line}" })
        -- Snacks links this to Visual, but git marks on the row keep the comment gray.
        vim.api.nvim_set_hl(0, "SnacksPickerListCursorLine",
          { fg = "${palette.hex.fg}", bg = "${palette.hex.surface}", bold = true })
        vim.api.nvim_set_hl(0, "DiffTextAdd", { link = "DiffText" })
        restyle({ "DiffviewDiffDelete", "DiffviewDiffAddAsDelete" },
          { bg = vim.api.nvim_get_hl(0, { name = "DiffDelete" }).bg })
        restyle({ "PmenuSbar" }, { bg = "${palette.hex.surface}" })
        restyle({ "PmenuThumb" }, { bg = "${palette.hex.line}" })
        restyle({ "LineNr" }, { fg = "${palette.hex.muted}" })
        restyle({ "VertSplit", "WinSeparator" }, { fg = "${palette.hex.line}" })
        restyle({ "Comment", "Conditional", "TSConditional" }, { italic = true })
        restyle({ "PmenuSel" }, { bold = true })
        -- base16 draws warnings in a gray between info and hint.
        restyle({ "DiagnosticWarn", "WarningMsg" }, { fg = "${palette.hex.base0A}" })
        restyle({ "DiagnosticUnderlineWarn" }, { sp = "${palette.hex.base0A}" })
        -- base16 leaves these undefined, so Neovim's and the plugins' own colors would show.
        for target, groups in pairs({
          DiffAdded = { "Added", "DiagnosticOk", "NeotestPassed" },
          DiffRemoved = { "Removed" },
          GitGutterChange = { "Changed" },
          IncSearch = { "CurSearch" },
          DiagnosticError = { "NeotestFailed" },
          DiagnosticWarn = { "NeotestRunning", "NeotestWatching" },
          Comment = { "NeotestSkipped" },
          NonText = { "NeotestIndent", "NeotestExpandMarker" },
          Directory = { "NeotestDir", "NeotestFile" },
          Number = { "FzfLuaBufNr", "FzfLuaBufFlagAlt", "FzfLuaPathColNr", "FzfLuaPathLineNr" },
          Special = { "NeotestMarked", "FzfLuaHeaderBind", "FzfLuaBufFlagCur", "FzfLuaTabMarker" },
          Title = {
            "NeotestAdapterName", "NeotestNamespace", "NeotestTarget", "NeotestWinSelect",
            "FzfLuaHeaderText", "FzfLuaTabTitle", "FzfLuaLivePrompt", "FzfLuaLiveSym",
          },
        }) do
          for _, group in ipairs(groups) do vim.api.nvim_set_hl(0, group, { link = target }) end
        end

        local o = vim.opt

        o.number = true
        o.relativenumber = true
        o.cursorline = true
        o.scrolloff = 8
        o.sidescrolloff = 8
        o.signcolumn = "yes"
        o.colorcolumn = "100"
        o.showmode = false

        o.tabstop = 4
        o.shiftwidth = 4
        o.softtabstop = 4
        o.expandtab = true
        o.smartindent = true
        o.wrap = true
        o.linebreak = true

        o.ignorecase = true
        o.smartcase = true

        o.splitright = true
        o.splitbelow = true

        o.undofile = true
        o.swapfile = false

        o.updatetime = 250
        o.timeoutlen = 500
        o.mouse = "a"
        o.clipboard = "unnamedplus"

        o.foldmethod = "indent"
        o.foldlevelstart = 99

        vim.api.nvim_create_autocmd("FileType", {
          pattern = "nix",
          callback = function(ev)
            vim.bo[ev.buf].shiftwidth = 2
            vim.bo[ev.buf].softtabstop = 2
            vim.bo[ev.buf].tabstop = 2
          end,
        })

        local map = vim.keymap.set
        map("n", "<leader>w", "<cmd>w<cr>", { desc = "Save" })
        map("n", "<leader>q", "<cmd>q<cr>", { desc = "Quit" })
        map("n", "<leader>h", "<cmd>nohlsearch<cr>", { desc = "Clear search highlight" })
        map("n", "<C-h>", "<C-w>h")
        map("n", "<C-j>", "<C-w>j")
        map("n", "<C-k>", "<C-w>k")
        map("n", "<C-l>", "<C-w>l")

        -- ── Reload files changed on disk (Claude edits) ─────────
        o.autoread = true
        vim.api.nvim_create_autocmd({ "FocusGained", "BufEnter", "CursorHold", "CursorHoldI", "TermLeave" }, {
          command = "silent! checktime",
        })
        -- None of the events above fire while typing in the Claude terminal.
        local reload_timer = vim.uv.new_timer()
        reload_timer:start(1000, 1000, vim.schedule_wrap(function()
          if vim.fn.mode() ~= "c" and vim.fn.getcmdwintype() == "" then
            vim.cmd("silent! checktime")
          end
        end))
        vim.api.nvim_create_autocmd("FileChangedShellPost", {
          callback = function(ev)
            vim.notify("Reloaded " .. vim.fn.fnamemodify(ev.file, ":~:."), vim.log.levels.INFO)
          end,
        })

        -- ── Treesitter ──────────────────────────────────────────
        vim.api.nvim_create_autocmd("FileType", {
          callback = function(ev)
            if pcall(vim.treesitter.start, ev.buf) then
              vim.bo[ev.buf].indentexpr = "v:lua.require'nvim-treesitter'.indentexpr()"
            end
          end,
        })

        -- ── LSP ─────────────────────────────────────────────────
        vim.lsp.enable("nixd")
        vim.diagnostic.config({
          virtual_text = false,
          float = { border = "rounded", source = true },
          severity_sort = true,
        })
        -- Virtual text is cut off at the window edge; a float wraps long messages.
        vim.api.nvim_create_autocmd("CursorHold", {
          callback = function()
            for _, win in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
              if vim.api.nvim_win_get_config(win).relative ~= "" then return end
            end
            vim.diagnostic.open_float({ focus = false })
          end,
        })
        vim.lsp.inlay_hint.enable(true)
        vim.lsp.codelens.enable(true)
        vim.api.nvim_create_autocmd("LspAttach", {
          callback = function(ev)
            local fzf = require("fzf-lua")
            local function opts(desc) return { buffer = ev.buf, desc = desc } end
            map("n", "gd", vim.lsp.buf.definition, opts("Definition"))
            map("n", "gD", vim.lsp.buf.declaration, opts("Declaration"))
            -- nowait: the built-in grn/grr/gra mappings would otherwise delay gr.
            map("n", "gr", fzf.lsp_references, vim.tbl_extend("force", opts("References"), { nowait = true }))
            map("n", "gI", fzf.lsp_implementations, opts("Implementations"))
            map("n", "gy", fzf.lsp_typedefs, opts("Type definition"))
            map("n", "<leader>rn", vim.lsp.buf.rename, opts("Rename"))
            map({ "n", "v" }, "<leader>ca", fzf.lsp_code_actions, opts("Code actions"))
            map("n", "<leader>cf", function() vim.lsp.buf.format({ async = true }) end, opts("Format"))
            map("n", "<leader>cs", fzf.lsp_document_symbols, opts("Symbols in file"))
            map("n", "<leader>cS", fzf.lsp_live_workspace_symbols, opts("Symbols in workspace"))
            map("n", "<leader>ci", fzf.lsp_incoming_calls, opts("Incoming calls"))
            map("n", "<leader>co", fzf.lsp_outgoing_calls, opts("Outgoing calls"))
            map("n", "<leader>cd", fzf.diagnostics_document, opts("Diagnostics in file"))
            map("n", "<leader>cD", fzf.diagnostics_workspace, opts("Diagnostics in workspace"))
            map("n", "<leader>cl", vim.lsp.codelens.run, opts("Run code lens"))
            map("n", "<leader>ch", function()
              vim.lsp.inlay_hint.enable(not vim.lsp.inlay_hint.is_enabled({ bufnr = 0 }), { bufnr = 0 })
            end, opts("Toggle inlay hints"))
          end,
        })
        -- Nvim keeps a language server running after its last buffer is gone, and every
        -- removed agent worktree leaves buffers (and its own gopls) behind.
        local function prune_removed_dirs()
          local touched = {}
          for _, b in ipairs(vim.api.nvim_list_bufs()) do
            local name = vim.api.nvim_buf_get_name(b)
            if vim.bo[b].buftype == "" and name ~= "" and not vim.bo[b].modified
              and #vim.fn.win_findbuf(b) == 0 and not vim.uv.fs_stat(vim.fs.dirname(name)) then
              for _, c in ipairs(vim.lsp.get_clients({ bufnr = b })) do touched[c.id] = c end
              pcall(vim.api.nvim_buf_delete, b, {})
            end
          end
          for _, c in pairs(touched) do
            if next(c.attached_buffers) == nil then c:stop() end
          end
        end
        vim.uv.new_timer():start(30000, 30000, vim.schedule_wrap(prune_removed_dirs))

        -- ── Completion ──────────────────────────────────────────
        require("blink.cmp").setup({
          keymap = {
            preset = "none",
            ["<Tab>"] = { "select_next", "snippet_forward", "fallback" },
            ["<S-Tab>"] = { "select_prev", "snippet_backward", "fallback" },
            ["<CR>"] = { "accept", "fallback" },
            ["<C-Space>"] = { "show", "show_documentation", "hide_documentation" },
            ["<C-e>"] = { "hide", "fallback" },
          },
          completion = {
            list = { selection = { preselect = false, auto_insert = false } },
            documentation = { auto_show = true },
          },
          signature = { enabled = true },
          sources = { default = { "lsp", "path", "snippets", "buffer" } },
        })
        require("mini.pairs").setup({})

        -- ── Text objects ────────────────────────────────────────
        require("nvim-treesitter-textobjects").setup({
          select = { lookahead = true },
          move = { set_jumps = true },
        })
        local tso_select = require("nvim-treesitter-textobjects.select")
        for key, capture in pairs({
          af = "@function.outer", ["if"] = "@function.inner",
          ac = "@class.outer", ic = "@class.inner",
          aa = "@parameter.outer", ia = "@parameter.inner",
        }) do
          map({ "x", "o" }, key, function() tso_select.select_textobject(capture, "textobjects") end)
        end
        local tso_move = require("nvim-treesitter-textobjects.move")
        for key, capture in pairs({ f = "@function.outer", y = "@class.outer" }) do
          map({ "n", "x", "o" }, "]" .. key, function() tso_move.goto_next_start(capture, "textobjects") end)
          map({ "n", "x", "o" }, "[" .. key, function() tso_move.goto_previous_start(capture, "textobjects") end)
        end

        -- ── UI ──────────────────────────────────────────────────
        local lualine_theme = require("lualine.themes.base16")
        for _, mode in ipairs({ "normal", "insert", "visual", "replace" }) do
          lualine_theme[mode].a.gui = "bold"
        end
        lualine_theme.normal.c.bg = "NONE"
        for _, section in pairs(lualine_theme.inactive) do section.bg = "NONE" end
        require("lualine").setup({
          options = { globalstatus = true, theme = lualine_theme },
          sections = { lualine_x = { "lsp_status", "encoding", "fileformat", "filetype" } },
        })
        require("which-key").setup({})
        require("snacks").setup({ explorer = { enabled = true } })
        map("n", "<leader>e", function() Snacks.explorer() end, { desc = "File explorer" })

        -- ── Finder ──────────────────────────────────────────────
        local fzf = require("fzf-lua")
        fzf.setup({})
        fzf.register_ui_select()
        map("n", "<leader>ff", fzf.files, { desc = "Find files" })
        map("n", "<leader>fg", fzf.live_grep, { desc = "Grep" })
        map("n", "<leader>fb", fzf.buffers, { desc = "Buffers" })
        map("n", "<leader>fr", fzf.oldfiles, { desc = "Recent files" })

        -- ── Git ─────────────────────────────────────────────────
        local gs = require("gitsigns")
        gs.setup({})
        map("n", "]h", function() gs.nav_hunk("next") end, { desc = "Next hunk" })
        map("n", "[h", function() gs.nav_hunk("prev") end, { desc = "Previous hunk" })
        map("n", "<leader>gp", gs.preview_hunk, { desc = "Preview hunk" })
        map("n", "<leader>gr", gs.reset_hunk, { desc = "Reset hunk" })
        map("n", "<leader>gs", gs.stage_hunk, { desc = "Stage hunk" })
        map("n", "<leader>gb", gs.blame_line, { desc = "Blame line" })

        require("diffview").setup({})
        map("n", "<leader>gd", "<cmd>DiffviewOpen<cr>", { desc = "Diff working tree" })
        map("n", "<leader>gD", "<cmd>DiffviewClose<cr>", { desc = "Close diff view" })
        map("n", "<leader>gh", "<cmd>DiffviewFileHistory %<cr>", { desc = "File history" })

        -- ── Claude Code ─────────────────────────────────────────
        require("claudecode").setup({
          terminal = {
            provider = "snacks",
            split_side = "right",
            split_width_percentage = 0.40,
            -- Snacks maps Normal to its float color, which would cover the transparent ground.
            snacks_win_opts = {
              wo = { winhighlight = "WinBar:SnacksWinBar,WinBarNC:SnacksWinBarNC,WinSeparator:SnacksWinSeparator" },
            },
          },
        })
        require("which-key").add({
          { "<leader>a", group = "Claude" }, { "<leader>c", group = "Code" },
          { "<leader>f", group = "Find" }, { "<leader>g", group = "Git" },
        })
        map("n", "<leader>ac", "<cmd>ClaudeCode<cr>", { desc = "Toggle Claude" })
        map("n", "<leader>af", "<cmd>ClaudeCodeFocus<cr>", { desc = "Focus Claude" })
        map("n", "<leader>ar", "<cmd>ClaudeCode --resume<cr>", { desc = "Resume session" })
        map("n", "<leader>aC", "<cmd>ClaudeCode --continue<cr>", { desc = "Continue last session" })
        map("n", "<leader>am", "<cmd>ClaudeCodeSelectModel<cr>", { desc = "Select model" })
        map("n", "<leader>ab", "<cmd>ClaudeCodeAdd %<cr>", { desc = "Add buffer to context" })
        map("v", "<leader>as", "<cmd>ClaudeCodeSend<cr>", { desc = "Send selection" })
        map("n", "<leader>aa", "<cmd>ClaudeCodeDiffAccept<cr>", { desc = "Accept diff" })
        map("n", "<leader>ad", "<cmd>ClaudeCodeDiffDeny<cr>", { desc = "Deny diff" })

        local function editor_window()
          for _, w in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
            if vim.bo[vim.api.nvim_win_get_buf(w)].buftype == ""
              and not vim.wo[w].diff
              and vim.api.nvim_win_get_config(w).relative == "" then
              return w
            end
          end
        end

        -- Called by the claude-nvim-follow hook; keeps focus in the Claude terminal.
        function _G.ClaudeFollow(payload)
          local args = vim.json.decode(vim.base64.decode(payload))
          local win = editor_window()
          if not win then return 0 end
          vim.api.nvim_win_call(win, function()
            if not pcall(vim.cmd, "edit " .. vim.fn.fnameescape(args.path)) then return end
            if args.needle == "" then return end
            for i, line in ipairs(vim.api.nvim_buf_get_lines(0, 0, -1, false)) do
              if line:find(args.needle, 1, true) then
                vim.api.nvim_win_set_cursor(win, { i, 0 })
                vim.cmd("normal! zz")
                break
              end
            end
          end)
          return 0
        end

        -- ── Claude log pane (fed by nvim-log) ───────────────────
        local logs = {}
        local log_seq = 0
        local log_hiding = false
        local log_min_width = 40
        local log_max = 4

        local function win_valid(w)
          return w ~= nil and vim.api.nvim_win_is_valid(w)
        end

        local function log_visible()
          for _, l in ipairs(logs) do
            if win_valid(l.win) then return true end
          end
          return false
        end

        local function log_find(path)
          if not path then return end
          for i = #logs, 1, -1 do
            if logs[i].path == path then return logs[i] end
          end
        end

        local function log_winbar(l)
          if not win_valid(l.win) then return end
          local s = " " .. (l.title or "")
          local p = l.progress
          if p then
            if p.total and p.total > 0 then
              local filled = math.floor(20 * math.min(p.current / p.total, 1) + 0.5)
              s = s .. string.format("  %s%s %g/%g",
                string.rep("█", filled), string.rep("░", 20 - filled), p.current, p.total)
            end
            if p.message and p.message ~= "" then s = s .. "  " .. p.message end
          end
          if l.finished then
            if l.failed then s = s .. "  ✗ failed"
            elseif l.code == nil then s = s .. "  · done"
            elseif l.code == 0 then s = s .. "  ✓"
            else s = s .. "  ✗ exit " .. l.code end
          end
          vim.wo[l.win].winbar = (s:gsub("%%", "%%%%"))
        end

        local function log_equalize()
          local wins, total = {}, 0
          for _, l in ipairs(logs) do
            if win_valid(l.win) then
              table.insert(wins, l.win)
              total = total + vim.api.nvim_win_get_width(l.win)
            end
          end
          for i = 1, #wins - 1 do
            vim.api.nvim_win_set_width(wins[i], math.floor(total / #wins))
          end
        end

        local function log_layout()
          for i, l in ipairs(logs) do
            if not win_valid(l.win) then
              local left, right = logs[i - 1] and logs[i - 1].win, nil
              for j = i + 1, #logs do
                if win_valid(logs[j].win) then right = logs[j].win; break end
              end
              local opts
              if left then
                opts = { split = "right", win = left }
              elseif right then
                opts = { split = "left", win = right }
              else
                local anchor = editor_window() or vim.api.nvim_get_current_win()
                opts = {
                  split = "below",
                  win = anchor,
                  height = math.max(8, math.floor(vim.api.nvim_win_get_height(anchor) * 0.35)),
                }
              end
              l.win = vim.api.nvim_open_win(l.buf, false, opts)
              local wo = vim.wo[l.win]
              wo.number, wo.relativenumber, wo.cursorline = false, false, false
              wo.signcolumn, wo.colorcolumn, wo.winfixheight = "no", "", true
            end
            log_winbar(l)
          end
          log_equalize()
        end

        local function log_drop(l)
          if l.job then pcall(vim.fn.jobstop, l.job) end
          if win_valid(l.win) then pcall(vim.api.nvim_win_close, l.win, true) end
          if vim.api.nvim_buf_is_valid(l.buf) then
            vim.api.nvim_buf_delete(l.buf, { force = true })
          end
        end

        local function log_remove(l)
          for i, x in ipairs(logs) do
            if x == l then table.remove(logs, i); break end
          end
          log_drop(l)
        end

        local function log_new(title, kind)
          log_seq = log_seq + 1
          local l = { buf = vim.api.nvim_create_buf(false, true), title = title, kind = kind, seq = log_seq }
          local slot, stale = nil, {}
          for i, x in ipairs(logs) do
            if x.finished or x.kind == "progress" then
              if slot then table.insert(stale, x) else slot = i end
            end
          end
          if not slot then
            local anchor = editor_window()
            local width = anchor and vim.api.nvim_win_get_width(anchor) or vim.o.columns
            if #logs >= math.max(1, math.min(log_max, math.floor(width / log_min_width))) then
              slot = 1
              for i, x in ipairs(logs) do
                if x.seq < logs[slot].seq then slot = i end
              end
            end
          end
          if slot then
            local old = logs[slot]
            logs[slot], l.win, old.win = l, old.win, nil
            if win_valid(l.win) then vim.api.nvim_win_set_buf(l.win, l.buf) end
            log_drop(old)
          else
            table.insert(logs, l)
          end
          for _, x in ipairs(stale) do log_remove(x) end
          log_layout()
          return l
        end

        -- An unfocused terminal window does not scroll with its output.
        local function log_follow(l)
          vim.api.nvim_buf_attach(l.buf, false, {
            on_lines = function()
              vim.schedule(function()
                if not win_valid(l.win) or vim.api.nvim_get_current_win() == l.win then return end
                vim.api.nvim_win_set_cursor(l.win, { vim.api.nvim_buf_line_count(l.buf), 0 })
              end)
            end,
          })
        end

        local log_ops = {}

        function log_ops.show(a)
          local l = log_find(a.path)
          if l then
            l.title = a.title
            log_layout()
            return
          end
          local prev = a.replace and log_find(a.replace)
          if prev then
            if prev.job then pcall(vim.fn.jobstop, prev.job) end
            local old_buf = prev.buf
            prev.buf = vim.api.nvim_create_buf(false, true)
            prev.path = a.path
            prev.title = a.title
            prev.finished, prev.code, prev.failed = nil, nil, nil
            if win_valid(prev.win) then vim.api.nvim_win_set_buf(prev.win, prev.buf) end
            if vim.api.nvim_buf_is_valid(old_buf) then
              vim.api.nvim_buf_delete(old_buf, { force = true })
            end
            log_layout()
            l = prev
          else
            l = log_new(a.title, "file")
            l.path = a.path
          end
          vim.api.nvim_win_call(l.win, function()
            l.job = vim.fn.jobstart(
              { "sh", "-c", 'exec tail -n +1 -F "$1" 2>/dev/null', "sh", a.path },
              { term = true })
          end)
          log_follow(l)
        end

        -- Progress goes to the log of the command it runs in; without one, the messages
        -- become a log of their own.
        function log_ops.progress(a)
          local l = a.path and log_find(a.path)
          if not l and not a.path then
            for _, x in ipairs(logs) do
              if x.kind == "file" and not x.finished and (not l or x.seq > l.seq) then l = x end
            end
          end
          if not l then
            for _, x in ipairs(logs) do
              if x.kind == "progress" then l = x end
            end
          end
          l = l or log_new("Progress", "progress")
          l.progress = a
          if l.kind == "progress" and a.message ~= "" then
            local line = a.total > 0 and string.format("[%g/%g] %s", a.current, a.total, a.message)
              or a.message
            local n = vim.api.nvim_buf_line_count(l.buf)
            local empty = n == 1 and vim.api.nvim_buf_get_lines(l.buf, 0, 1, false)[1] == ""
            vim.api.nvim_buf_set_lines(l.buf, empty and 0 or n, n, false, { line })
          end
          log_layout()
          if l.kind == "progress" then
            vim.api.nvim_win_set_cursor(l.win, { vim.api.nvim_buf_line_count(l.buf), 0 })
          end
        end

        function log_ops.finish(a)
          local l = a.path and log_find(a.path)
          if not l then return end
          l.finished, l.code, l.failed = true, a.code, a.failed
          log_winbar(l)
        end

        function log_ops.close()
          while #logs > 0 do log_remove(logs[#logs]) end
        end

        local function log_hide()
          log_hiding = true
          for _, l in ipairs(logs) do
            if win_valid(l.win) then pcall(vim.api.nvim_win_close, l.win, false) end
          end
          log_hiding = false
        end

        vim.api.nvim_create_autocmd("WinClosed", {
          callback = function(ev)
            if log_hiding then return end
            local w = tonumber(ev.match)
            for i, l in ipairs(logs) do
              if l.win == w then
                table.remove(logs, i)
                l.win = nil
                vim.schedule(function()
                  log_drop(l)
                  log_equalize()
                end)
                return
              end
            end
          end,
        })

        function _G.ClaudeLog(payload)
          local a = vim.json.decode(vim.base64.decode(payload), { luanil = { object = true } })
          local ok, err = pcall(log_ops[a.op], a)
          if not ok then vim.notify("ClaudeLog: " .. tostring(err), vim.log.levels.WARN) end
          return 0
        end

        map("n", "<leader>al", function()
          if log_visible() then
            log_hide()
          elseif #logs > 0 then
            log_layout()
          else
            vim.notify("No Claude log yet", vim.log.levels.INFO)
          end
        end, { desc = "Toggle Claude logs" })
        map("n", "<leader>ax", function() log_ops.close() end, { desc = "Close Claude logs" })

        -- ── Run commands in the log pane (like Emacs' M-x compile) ──
        local run_last

        local function run(cmd)
          run_last = cmd
          local l = log_new(cmd, "run")
          vim.api.nvim_win_call(l.win, function()
            l.job = vim.fn.jobstart({ "${lib.getExe config.programs.fish.package}",
                "-C", "source ${runAliases}", "-c", cmd }, {
              term = true,
              env = { PATH = "${runSudo}/bin:" .. vim.env.PATH },
              on_exit = function(_, code)
                l.job = nil
                l.finished, l.code = true, code
                log_winbar(l)
              end,
            })
          end)
          log_follow(l)
        end

        local function run_again()
          if run_last then run(run_last) else vim.notify("Nothing run yet", vim.log.levels.INFO) end
        end

        local function run_stop()
          for i = #logs, 1, -1 do
            if logs[i].kind == "run" and logs[i].job then
              vim.fn.jobstop(logs[i].job)
              return
            end
          end
          vim.notify("No command running", vim.log.levels.INFO)
        end

        vim.api.nvim_create_user_command("Run", function(a) run(a.args) end,
          { nargs = "+", complete = "shellcmdline", desc = "Run a shell command in the log pane" })
        vim.api.nvim_create_user_command("RunAgain", run_again, { desc = "Rerun the last :Run" })
        vim.api.nvim_create_user_command("RunStop", run_stop, { desc = "Stop the newest :Run" })

        require("which-key").add({ { "<leader>m", group = "Run" } })
        map("n", "<leader>mm", ":Run ", { desc = "Run command" })
        map("n", "<leader>mr", run_again, { desc = "Rerun last command" })
        map("n", "<leader>mx", run_stop, { desc = "Stop running command" })
      ''
    ];
  };
}
