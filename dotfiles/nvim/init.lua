-- Bootstrap lazy.nvim
local lazypath = vim.fn.stdpath("data") .. "/lazy/lazy.nvim"
if not vim.loop.fs_stat(lazypath) then
  vim.fn.system({
    "git",
    "clone",
    "--filter=blob:none",
    "https://github.com/folke/lazy.nvim.git",
    "--branch=stable",
    lazypath,
  })
end
vim.opt.rtp:prepend(lazypath)

vim.g.mapleader = " "
vim.g.maplocalleader = " "

-- Default zipPlugin_ext with .epub removed so epub.nvim handles it instead
vim.g.zipPlugin_ext = "*.aar,*.apk,*.celzip,*.crtx,*.docm,*.docx,*.dotm,*.dotx,*.ear,*.gcsx,*.glox,*.gqsx,*.ja,*.jar,*.kmz,*.odb,*.odc,*.odf,*.odg,*.odi,*.odm,*.odp,*.ods,*.odt,*.otc,*.otf,*.otg,*.oth,*.oti,*.otp,*.ots,*.ott,*.oxt,*.potm,*.potx,*.ppam,*.ppsm,*.ppsx,*.pptm,*.pptx,*.sldx,*.thmx,*.vdw,*.war,*.wsz,*.xap,*.xlam,*.xlsb,*.xlsm,*.xlsx,*.xltm,*.xltx,*.xpi,*.zip"

require("lazy").setup({
  {
    "wsdjeg/vim-fetch"
  },
  
  -- Treesitter for syntax highlighting
  {
    "nvim-treesitter/nvim-treesitter",
    build = ":TSUpdate",
    main = "nvim-treesitter.config",
    opts = {
      ensure_installed = { "go", "python", "lua", "markdown", "markdown_inline", "json", "csv" },
      highlight = { enable = true },
      indent = { enable = true },
    },
  },

  {
    "neovim/nvim-lspconfig",
    dependencies = {
      "williamboman/mason.nvim",
      "williamboman/mason-lspconfig.nvim",
      "hrsh7th/cmp-nvim-lsp",
    },
    config = function()
      require("mason").setup()

      local capabilities = require("cmp_nvim_lsp").default_capabilities()

      require("mason-lspconfig").setup({
        ensure_installed = { "gopls", "pyright" },
        handlers = {
          function(server_name)
            require("lspconfig")[server_name].setup({
              capabilities = capabilities,
            })
          end,
        },
      })

      local function format_buffer()
        local bufnr = vim.api.nvim_get_current_buf()
        local clients = vim.lsp.get_clients({
          bufnr = bufnr,
          method = "textDocument/formatting",
        })

        if vim.tbl_isempty(clients) then
          vim.notify("No LSP formatter attached to this buffer", vim.log.levels.WARN)
          return
        end

        local ok, err = pcall(vim.lsp.buf.format, {
          bufnr = bufnr,
          async = false,
          timeout_ms = 5000,
        })

        if not ok then
          vim.notify(err, vim.log.levels.ERROR)
          return
        end

        local client_names = vim.tbl_map(function(client)
          return client.name
        end, clients)

        vim.notify("Formatted with " .. table.concat(client_names, ", "), vim.log.levels.INFO)
      end

      vim.api.nvim_create_autocmd("LspAttach", {
        group = vim.api.nvim_create_augroup("UserLspConfig", {}),
        callback = function(ev)
          local nmap = function(keys, func, desc)
            vim.keymap.set("n", keys, func, { buffer = ev.buf, desc = "LSP: " .. desc })
          end

          local client = vim.lsp.get_client_by_id(ev.data.client_id)
          local offset_encoding = client and client.offset_encoding or "utf-16"

          local function definition_in_split(split_cmd)
            local params = vim.lsp.util.make_position_params(0, offset_encoding)

            vim.lsp.buf_request(ev.buf, "textDocument/definition", params, function(err, result)
              if err then
                vim.notify(err.message, vim.log.levels.ERROR)
                return
              end

              if not result or vim.tbl_isempty(result) then
                vim.notify("No definition found", vim.log.levels.INFO)
                return
              end

              local locations = vim.islist(result) and result or { result }

              vim.cmd(split_cmd)
              vim.lsp.util.jump_to_location(locations[1], offset_encoding, true)

              if #locations > 1 then
                vim.fn.setqflist({}, " ", {
                  title = "LSP definitions",
                  items = vim.lsp.util.locations_to_items(locations, offset_encoding),
                })
                vim.cmd("copen")
              end
            end)
          end

          nmap("gd", vim.lsp.buf.definition, "[G]oto [D]efinition")
          nmap("<leader>vd", function()
            definition_in_split("vsplit")
          end, "[V]ertical Split [D]efinition")
          nmap("<leader>sd", function()
            definition_in_split("split")
          end, "[S]plit [D]efinition")
          nmap("<leader>d", vim.diagnostic.open_float, "Show Line [D]iagnostic")
          nmap("[d", vim.diagnostic.goto_prev, "Previous Diagnostic")
          nmap("]d", vim.diagnostic.goto_next, "Next Diagnostic")
          nmap("K", vim.lsp.buf.hover, "Hover Documentation")
          nmap("<leader>f", format_buffer, "[F]ormat Buffer")
          nmap("<leader>rn", vim.lsp.buf.rename, "[R]e[n]ame")
          nmap("<leader>ca", vim.lsp.buf.code_action, "[C]ode [A]ction")
        end,
      })

      vim.api.nvim_create_user_command("Format", format_buffer, {
        desc = "Format the current buffer with LSP",
      })
    end,
  },

  -- Autocompletion
  {
    "hrsh7th/nvim-cmp",
    dependencies = {
      "L3MON4D3/LuaSnip",
      "saadparwaiz1/cmp_luasnip",
      "hrsh7th/cmp-nvim-lsp",
    },
    config = function()
      local cmp = require("cmp")
      local luasnip = require("luasnip")

      cmp.setup({
        enabled = function()
          -- Disable cmp for markdown files
          if vim.bo.filetype == 'markdown' then
            return false
          end
          return true
        end,
        snippet = {
          expand = function(args)
            luasnip.lsp_expand(args.body)
          end,
        },
        mapping = cmp.mapping.preset.insert({
          ["<C-n>"] = cmp.mapping.select_next_item(),
          ["<C-p>"] = cmp.mapping.select_prev_item(),
          ["<C-d>"] = cmp.mapping.scroll_docs(-4),
          ["<C-f>"] = cmp.mapping.scroll_docs(4),
          ["<C-Space>"] = cmp.mapping.complete(),
          ["<CR>"] = cmp.mapping.confirm({
            behavior = cmp.ConfirmBehavior.Replace,
            select = true,
          }),
        }),
        sources = {
          { name = "nvim_lsp" },
          { name = "luasnip" },
        },
      })
    end,
  },

  -- Go.nvim
  {
    "ray-x/go.nvim",
    dependencies = {
      "ray-x/guihua.lua",
      "neovim/nvim-lspconfig",
      "nvim-treesitter/nvim-treesitter",
    },
    config = function()
      require("go").setup()
    end,
    event = {"CmdlineEnter"},
    ft = {"go", "gomod"},
    build = ':lua require("go.install").update_all_sync()'
  },

  -- Fuzzy Finder (Telescope)
  {
    "nvim-telescope/telescope.nvim",
    branch = "0.1.x",
    dependencies = {
        "nvim-lua/plenary.nvim",
        "nvim-telescope/telescope-ui-select.nvim",
    },
    config = function()
        require("telescope").setup({
            extensions = { ["ui-select"] = { require("telescope.themes").get_dropdown() } },
        })
        require("telescope").load_extension("ui-select")
        local builtin = require("telescope.builtin")
        vim.keymap.set("n", "<leader>sf", builtin.find_files, { desc = "[S]earch [F]iles" })
        vim.keymap.set("n", "<leader>sg", builtin.live_grep, { desc = "[S]earch by [G]rep" })
        vim.keymap.set("n", "<leader>sb", builtin.buffers, { desc = "[S]earch [B]uffers" })
    end
  },

  -- Color scheme (Tokyo Night)
  {
    "folke/tokyonight.nvim",
    lazy = false,
    priority = 1000,
    config = function()
      vim.cmd([[colorscheme tokyonight]])
    end,
  },

  -- Experimental: dim inactive portions of code
  -- Usage:
  --	:Twilight	toggle twilight
  -- Using a personal fork (fix/markdown-expand branch) that fixes two
  -- bugs preventing Markdown constructs from highlighting as units.
  -- See https://github.com/folke/twilight.nvim/issues/16
  --
  -- context=0 disables line-based padding so the treesitter `expand`
  -- types fully control the highlighted region. Do NOT add `section`
  -- to the list -- it spans the whole file and would highlight all.
  {
	  "lukasschwab/twilight.nvim",
	  branch = "fix/markdown-expand",
	  opts = {
		  context = 0,
		  expand = {
			  -- defaults
			  "function",
			  "method",
			  "table",
			  "if_statement",
			  -- markdown
			  "paragraph",
			  "list",
			  "fenced_code_block",
			  "block_quote",
		  },
	  },
  },
  -- Experimental: show an outline of the current buffer
  -- Usage:
  -- 	:Outline	toggle outline
  {
	  "hedyhli/outline.nvim",
	  lazy = true,
	  cmd = {"Outline"},
	  opts = {}
  },
  -- EPUB reader
  -- Usage:
  --	]c / [c	next/prev chapter
  --	gt	table of contents
  --	gi	view image
  {
	  "CrystalDime/epub.nvim",
	  opts = {
		  auto_open = true,
	  },
	  config = function(_, opts)
		  require("epub").setup(opts)
		  -- Show TOC chapter selector when opening an epub
		  local epub = require("epub")
		  local orig_open = epub.open_epub
		  epub.open_epub = function(path)
			  orig_open(path)
			  vim.schedule(function()
				  require("epub.view").show_toc()
			  end)
		  end
	  end,
  },
  -- Mood Atlas: emotion thesaurus
  -- Usage:
  --	<leader>m	pick a more precise synonym
  --	:MoodAtlas	pick a more precise synonym
  {
	  "lukasschwab/mood-atlas.nvim",
	  keys = {
		  { "<leader>m", desc = "Mood Atlas" },
	  },
	  cmd = "MoodAtlas",
	  opts = {},
  },
  -- Obsidian-style Markdown extensions
  {
	  "lukasschwab/knapping.nvim",
	  ft = "markdown",
	  opts = {
		  use_nerd_font = true,
	  },
  },
})

-- Basic Settings
vim.o.number = true
vim.o.relativenumber = true
vim.o.mouse = "a"
vim.o.clipboard = "unnamedplus"
vim.o.breakindent = true
vim.o.undofile = true
vim.o.ignorecase = true
vim.o.smartcase = true
vim.o.updatetime = 250
vim.o.termguicolors = true
vim.o.tabstop = 4
vim.o.shiftwidth = 4
vim.o.softtabstop = 4
vim.o.timeoutlen = 800

local cheatsheet = {
  global = {
    { "Space ?", "open this cheatsheet" },
    { "Space f", "format the current buffer with LSP" },
    { "Space d", "show diagnostic text for the current line" },
    { "[d / ]d", "jump to previous / next diagnostic" },
    { "gd", "go to definition in the current window" },
    { "Space vd", "open definition in a vertical split" },
    { "Space sd", "open definition in a horizontal split" },
    { "K", "show hover docs" },
    { "Space rn", "rename symbol" },
    { "Space ca", "show code actions" },
    { "Space sf", "search files" },
    { "Space sg", "search text with grep" },
    { "Space sb", "search open buffers" },
    { "Ctrl-w h/j/k/l", "move between split panes" },
    { "Ctrl-w =", "make split panes equal size" },
    { ":Format", "format the current buffer with LSP" },
    { ":Outline", "toggle symbol outline" },
  },
  by_filetype = {
    go = {
      { ":GoTestFunc", "run the test under the cursor" },
      { ":GoTestFile", "run tests in the current file" },
      { ":GoTestPkg", "run tests in the current package" },
      { ":GoFillStruct", "fill a Go struct literal" },
      { ":GoImpl", "generate interface method stubs" },
      { ":GoAddTag", "add struct field tags" },
    },
    markdown = {
      { "]c / [c", "next / previous EPUB chapter" },
      { "gt", "show EPUB table of contents" },
      { "Space m", "pick a more precise Mood Atlas synonym" },
    },
  },
}

local function show_cheatsheet()
  local filetype = vim.bo.filetype
  local lines = { "Cheatsheet", "" }

  local function append_section(title, entries)
    if not entries or vim.tbl_isempty(entries) then
      return
    end

    table.insert(lines, title)
    table.insert(lines, string.rep("-", #title))

    for _, entry in ipairs(entries) do
      table.insert(lines, string.format("  %-18s %s", entry[1], entry[2]))
    end

    table.insert(lines, "")
  end

  append_section("Basics", cheatsheet.global)
  append_section(filetype:upper(), cheatsheet.by_filetype[filetype])
  table.insert(lines, "Press q or Esc to close.")

  local width = math.min(78, vim.o.columns - 4)
  local height = math.min(#lines, vim.o.lines - 6)
  local row = math.floor((vim.o.lines - height) / 2)
  local col = math.floor((vim.o.columns - width) / 2)

  local bufnr = vim.api.nvim_create_buf(false, true)
  vim.bo[bufnr].bufhidden = "wipe"
  vim.bo[bufnr].filetype = "markdown"

  vim.api.nvim_buf_set_lines(bufnr, 0, -1, false, lines)
  vim.bo[bufnr].modifiable = false

  local win = vim.api.nvim_open_win(bufnr, true, {
    relative = "editor",
    width = width,
    height = height,
    row = row,
    col = col,
    style = "minimal",
    border = "rounded",
    title = " Cheatsheet ",
    title_pos = "center",
  })

  vim.wo[win].wrap = false
  vim.keymap.set("n", "q", "<cmd>close<CR>", { buffer = bufnr, silent = true })
  vim.keymap.set("n", "<Esc>", "<cmd>close<CR>", { buffer = bufnr, silent = true })
end

vim.api.nvim_create_user_command("Cheatsheet", show_cheatsheet, {
  desc = "Show a configurable Vim cheatsheet",
})
vim.keymap.set("n", "<leader>?", show_cheatsheet, { desc = "Show Cheatsheet" })

-- Markdown Settings
vim.api.nvim_create_autocmd("FileType", {
  pattern = "markdown",
  callback = function()
    vim.opt_local.textwidth = 80
    vim.opt_local.spell = true
  end,
})

-- Remap for dealing with word wrap
vim.keymap.set("n", "k", "v:count == 0 ? 'gk' : 'k'", { expr = true, silent = true })
vim.keymap.set("n", "j", "v:count == 0 ? 'gj' : 'j'", { expr = true, silent = true })
