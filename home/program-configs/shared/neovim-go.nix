{ lib, pkgs, ... }:
{
  programs.neovim = {
    extraPackages = with pkgs; [ go gopls delve gomodifytags impl ];

    plugins = with pkgs.vimPlugins; [
      nvim-dap
      nvim-dap-go
      nvim-dap-view
      neotest
      neotest-golang
    ];

    initLua = lib.mkAfter ''
      -- ── Go ──────────────────────────────────────────────────
      vim.lsp.config("gopls", {
        settings = {
          gopls = {
            staticcheck = true,
            semanticTokens = true,
            -- nvim offers no file watching on Linux, so files changed outside nvim
            -- (git, go generate, Claude) would otherwise stay stale in gopls.
            fileWatcher = "fsnotify",
            directoryFilters = { "-**/node_modules", "-**/.git", "-**/.venv" },
            hints = {
              parameterNames = true,
              compositeLiteralFields = true,
              constantValues = true,
              functionTypeParameters = true,
              ignoredError = true,
            },
          },
        },
      })
      vim.lsp.enable("gopls")

      local go_group = vim.api.nvim_create_augroup("go", { clear = true })

      vim.api.nvim_create_autocmd("BufWritePre", {
        group = go_group,
        pattern = "*.go",
        callback = function(ev)
          local client = vim.lsp.get_clients({ bufnr = ev.buf, name = "gopls" })[1]
          if not client then return end
          local params = {
            textDocument = vim.lsp.util.make_text_document_params(ev.buf),
            range = {
              start = { line = 0, character = 0 },
              ["end"] = { line = vim.api.nvim_buf_line_count(ev.buf), character = 0 },
            },
            context = { only = { "source.organizeImports" }, diagnostics = {} },
          }
          local res = client:request_sync("textDocument/codeAction", params, 2000, ev.buf)
          for _, action in ipairs(res and res.result or {}) do
            if action.edit then
              vim.lsp.util.apply_workspace_edit(action.edit, client.offset_encoding)
            end
          end
          vim.lsp.buf.format({ bufnr = ev.buf, id = client.id, timeout_ms = 2000 })
        end,
      })

      -- gopls only writes the package clause on workspace/didCreateFiles, which nvim never sends.
      -- File explorers create the empty file on disk first, so BufNewFile alone misses them.
      vim.api.nvim_create_autocmd({ "BufNewFile", "BufReadPost" }, {
        group = go_group,
        pattern = "*.go",
        callback = function(ev)
          if vim.bo[ev.buf].buftype ~= "" or not vim.bo[ev.buf].modifiable then return end
          local lines = vim.api.nvim_buf_get_lines(ev.buf, 0, -1, false)
          if #lines > 1 or (#lines == 1 and lines[1] ~= "") then return end
          local path = vim.fn.fnamemodify(ev.file, ":p")
          if vim.fn.getfsize(path) > 0 then return end
          local dir = vim.fn.fnamemodify(path, ":h")
          local pkg
          for _, f in ipairs(vim.fn.glob(dir .. "/*.go", false, true)) do
            if f ~= path and not f:match("_test%.go$") then
              for _, line in ipairs(vim.fn.readfile(f, "", 50)) do
                pkg = line:match("^package%s+([%w_]+)")
                if pkg then break end
              end
            end
            if pkg then break end
          end
          pkg = pkg or (vim.fn.fnamemodify(dir, ":t"):gsub("[^%w_]", "_"))
          vim.api.nvim_buf_set_lines(ev.buf, 0, -1, false, { "package " .. pkg, "", "" })
          if vim.api.nvim_get_current_buf() == ev.buf then
            vim.api.nvim_win_set_cursor(0, { 3, 0 })
          end
        end,
      })

      local function go_alternate()
        local file = vim.api.nvim_buf_get_name(0)
        local other = file:match("_test%.go$") and file:gsub("_test%.go$", ".go")
          or file:gsub("%.go$", "_test.go")
        vim.cmd.edit(vim.fn.fnameescape(other))
      end

      local function go_struct_name()
        local node = vim.treesitter.get_node()
        while node and node:type() ~= "type_spec" and node:type() ~= "type_declaration" do
          node = node:parent()
        end
        if node and node:type() == "type_declaration" then node = node:named_child(0) end
        if not node or node:type() ~= "type_spec" then return end
        local name = node:field("name")[1]
        return name and vim.treesitter.get_node_text(name, 0), node
      end

      local function go_tags(action)
        local tags = vim.fn.input(action == "add" and "Add tags: " or "Remove tags: ", "json")
        if tags == "" then return end
        local struct = go_struct_name()
        if not struct then
          vim.notify("Cursor is not inside a struct type", vim.log.levels.WARN)
          return
        end
        vim.cmd("silent! write")
        local res = vim.system({
          "gomodifytags", "-file", vim.api.nvim_buf_get_name(0), "-struct", struct,
          "-" .. action .. "-tags", tags, "-format", "json",
        }):wait()
        if res.code ~= 0 then
          vim.notify(res.stderr, vim.log.levels.ERROR)
          return
        end
        local out = vim.json.decode(res.stdout)
        vim.api.nvim_buf_set_lines(0, out.start - 1, out["end"], false, out.lines)
      end

      local function go_impl()
        local struct, node = go_struct_name()
        if not struct then
          vim.notify("Cursor is not inside a type declaration", vim.log.levels.WARN)
          return
        end
        local client = vim.lsp.get_clients({ bufnr = 0, name = "gopls" })[1]
        if not client then
          vim.notify("gopls is not attached to this buffer", vim.log.levels.WARN)
          return
        end
        local buf = vim.api.nvim_get_current_buf()
        local dir = vim.fn.expand("%:p:h")
        local row = select(3, node:parent():range()) + 1
        local receiver = struct:sub(1, 1):lower() .. " *" .. struct

        local function insert(iface)
          -- impl resolves packages through go/build, which finds no GOROOT on its own.
          local goroot = vim.trim(vim.system({ "go", "env", "GOROOT" }):wait().stdout or "")
          local res = vim.system({ "impl", "-dir", dir, receiver, iface }, { env = { GOROOT = goroot } }):wait()
          if res.code ~= 0 then
            vim.notify(res.stderr, vim.log.levels.ERROR)
            return
          end
          vim.api.nvim_buf_set_lines(buf, row, row, false, vim.split("\n" .. vim.trim(res.stdout), "\n"))
        end

        vim.ui.input({ prompt = "Interface: " }, function(query)
          if not query or query == "" then return end
          client:request("workspace/symbol", { query = query }, vim.schedule_wrap(function(_, result)
            local ifaces = {}
            for _, s in ipairs(result or {}) do
              if s.kind == vim.lsp.protocol.SymbolKind.Interface then
                local pkg = s.containerName or ""
                table.insert(ifaces, pkg ~= "" and (pkg .. "." .. s.name) or s.name)
              end
            end
            if #ifaces == 0 then
              vim.notify("No interface matches " .. query, vim.log.levels.WARN)
            elseif #ifaces == 1 then
              insert(ifaces[1])
            else
              vim.ui.select(ifaces, { prompt = "Implement" }, function(choice)
                if choice then insert(choice) end
              end)
            end
          end), buf)
        end)
      end

      vim.api.nvim_create_autocmd("FileType", {
        group = go_group,
        pattern = { "go", "gomod", "gowork", "gotmpl" },
        callback = function(ev)
          vim.bo[ev.buf].expandtab = false
          if vim.bo[ev.buf].filetype ~= "go" then return end
          local opts = function(desc) return { buffer = ev.buf, desc = desc } end
          vim.keymap.set("n", "<leader>ct", go_alternate, opts("Go to test / implementation"))
          vim.keymap.set("n", "<leader>cj", function() go_tags("add") end, opts("Add struct tags"))
          vim.keymap.set("n", "<leader>cJ", function() go_tags("remove") end, opts("Remove struct tags"))
          vim.keymap.set("n", "<leader>cI", go_impl, opts("Implement interface"))
        end,
      })

      -- ── Debugging ───────────────────────────────────────────
      local dap = require("dap")
      require("dap-go").setup({})
      require("dap-view").setup({
        auto_toggle = true,
        virtual_text = {
          enabled = true,
          position = "eol",
          format = function(variable)
            local value = variable.value:gsub("%s+", " ")
            return " " .. (#value > 60 and value:sub(1, 60) .. "…" or value)
          end,
        },
      })
      vim.fn.sign_define("DapBreakpoint", { text = "●", texthl = "DiagnosticError" })
      vim.fn.sign_define("DapBreakpointCondition", { text = "◆", texthl = "DiagnosticWarn" })
      vim.fn.sign_define("DapStopped", { text = "▶", texthl = "DiagnosticOk", linehl = "Visual" })

      local map = vim.keymap.set
      map("n", "<leader>db", dap.toggle_breakpoint, { desc = "Toggle breakpoint" })
      map("n", "<leader>dB", function()
        dap.set_breakpoint(vim.fn.input("Condition: "))
      end, { desc = "Conditional breakpoint" })
      map("n", "<leader>dc", dap.continue, { desc = "Start / continue" })
      map("n", "<leader>dn", dap.step_over, { desc = "Step over" })
      map("n", "<leader>di", dap.step_into, { desc = "Step into" })
      map("n", "<leader>do", dap.step_out, { desc = "Step out" })
      map("n", "<leader>dC", dap.run_to_cursor, { desc = "Run to cursor" })
      map("n", "<leader>dl", dap.run_last, { desc = "Run last" })
      map("n", "<leader>dq", dap.terminate, { desc = "Stop" })
      map("n", "<leader>dt", function() require("dap-go").debug_test() end, { desc = "Debug nearest test" })
      map("n", "<leader>dv", "<cmd>DapViewToggle<cr>", { desc = "Toggle debug view" })
      map({ "n", "v" }, "<leader>dw", "<cmd>DapViewWatch<cr>", { desc = "Watch expression" })

      -- ── Tests ───────────────────────────────────────────────
      local neotest = require("neotest")
      neotest.setup({
        adapters = {
          -- -race needs cgo and a C compiler, which not every machine has.
          require("neotest-golang")({ go_test_args = { "-v", "-count=1" } }),
        },
      })
      map("n", "<leader>tt", function() neotest.run.run() end, { desc = "Run nearest test" })
      map("n", "<leader>tf", function() neotest.run.run(vim.fn.expand("%")) end, { desc = "Run file" })
      map("n", "<leader>tp", function() neotest.run.run(vim.fn.expand("%:p:h")) end, { desc = "Run package" })
      map("n", "<leader>ta", function() neotest.run.run(vim.fn.getcwd()) end, { desc = "Run all" })
      map("n", "<leader>tl", function() neotest.run.run_last() end, { desc = "Run last" })
      map("n", "<leader>td", function() neotest.run.run({ strategy = "dap" }) end, { desc = "Debug nearest test" })
      map("n", "<leader>ts", function() neotest.summary.toggle() end, { desc = "Test summary" })
      map("n", "<leader>to", function() neotest.output.open({ enter = true }) end, { desc = "Test output" })
      map("n", "<leader>tO", function() neotest.output_panel.toggle() end, { desc = "Test output panel" })

      require("which-key").add({ { "<leader>d", group = "Debug" }, { "<leader>t", group = "Test" } })
    '';
  };
}
