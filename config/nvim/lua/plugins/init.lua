-- Pre-baked DevOps Neovim plugin set (synced at container build time; Mason disabled)

return {
  {
    "catppuccin/nvim",
    name = "catppuccin",
    priority = 1000,
    config = function()
      require("catppuccin").setup({ flavour = "mocha" })
      vim.cmd.colorscheme("catppuccin")
    end,
  },

  {
    "goolord/alpha-nvim",
    dependencies = { "nvim-tree/nvim-web-devicons" },
    config = function()
      local alpha = require("alpha")
      local dashboard = require("alpha.themes.dashboard")
      dashboard.section.header.val = {
        [[                                                                           ]],
        [[                                                                           ]],
        [[       ████████╗██╗  ██╗███████╗██╗  ██╗ █████╗ ███╗   ██╗███████╗         ]],
        [[       ╚══██╔══╝██║  ██║██╔════╝██║ ██╔╝██╔══██╗████╗  ██║██╔════╝         ]],
        [[          ██║   ███████║█████╗  █████╔╝ ███████║██╔██╗ ██║█████╗           ]],
        [[          ██║   ██╔══██║██╔══╝  ██╔═██╗ ██╔══██║██║╚██╗██║██╔══╝           ]],
        [[          ██║   ██║  ██║███████╗██║  ██╗██║  ██║██║ ╚████║███████╗         ]],
        [[          ╚═╝   ╚═╝  ╚═╝╚══════╝╚═╝  ╚═╝╚═╝  ╚═╝╚═╝  ╚═══╝╚══════╝         ]],
        [[                                                                           ]],
      }
      dashboard.section.buttons.val = {
        dashboard.button("f", "󰈞  Find file", "<cmd>Telescope find_files<CR>"),
        dashboard.button("g", "󰊄  Live grep", "<cmd>Telescope live_grep<CR>"),
        dashboard.button("r", "󰋚  Recent files", "<cmd>Telescope oldfiles<CR>"),
        dashboard.button("e", "󰙅  File explorer (Yazi)", "<cmd>Yazi cwd<CR>"),
        dashboard.button("q", "󰅚  Quit", "<cmd>qa<CR>"),
      }

      local ok_devicons, devicons = pcall(require, "nvim-web-devicons")
      local function recent_files_buttons()
        local items = {}
        local seen = {}
        local count = 0
        for _, fn in ipairs(vim.v.oldfiles or {}) do
          if count >= 10 then
            break
          end
          if
            not seen[fn]
            and vim.fn.filereadable(fn) == 1
            and not fn:match("/%.git/")
            and not fn:match("COMMIT_EDITMSG$")
          then
            seen[fn] = true
            local short = vim.fn.fnamemodify(fn, ":~:.")
            if #short > 42 then
              short = "…" .. short:sub(-41)
            end
            local icon = "󰈔"
            if ok_devicons then
              icon = devicons.get_icon(vim.fn.fnamemodify(fn, ":t"), vim.fn.fnamemodify(fn, ":e"), { default = true })
                or icon
            end
            local sc = tostring(count)
            table.insert(items, dashboard.button(sc, icon .. "  " .. short, "<cmd>edit " .. vim.fn.fnameescape(fn) .. "<CR>"))
            count = count + 1
          end
        end
        if #items == 0 then
          table.insert(items, {
            type = "text",
            val = "No recent files yet",
            opts = { position = "center", hl = "Comment" },
          })
        end
        return items
      end

      local recent_section = {
        type = "group",
        val = {
          {
            type = "text",
            val = "Recent Files (0-9)",
            opts = { position = "center", hl = "SpecialComment" },
          },
          { type = "padding", val = 1 },
          {
            type = "group",
            val = recent_files_buttons,
            opts = { spacing = 0 },
          },
        },
      }

      dashboard.config.layout = {
        { type = "padding", val = 1 },
        dashboard.section.header,
        { type = "padding", val = 1 },
        dashboard.section.buttons,
        { type = "padding", val = 1 },
        recent_section,
        { type = "padding", val = 1 },
        dashboard.section.footer,
      }

      alpha.setup(dashboard.opts)
    end,
  },

  {
    "christoomey/vim-tmux-navigator",
    cmd = {
      "TmuxNavigateLeft",
      "TmuxNavigateDown",
      "TmuxNavigateUp",
      "TmuxNavigateRight",
      "TmuxNavigatePrevious",
    },
  },

  {
    "nvim-treesitter/nvim-treesitter",
    lazy = false,
    build = ":TSUpdate",
  },

  { "neovim/nvim-lspconfig" },

  {
    "windwp/nvim-autopairs",
    event = "InsertEnter",
    config = function()
      require("nvim-autopairs").setup({
        enable_check_bracket_line = true,
        enable_moveright = true,
        enable_afterquote = true,
      })
      local ok_cmp, cmp = pcall(require, "cmp")
      if ok_cmp then
        local cmp_autopairs = require("nvim-autopairs.completion.cmp")
        cmp.event:on("confirm_done", cmp_autopairs.on_confirm_done())
      end
    end,
  },

  {
    "L3MON4D3/LuaSnip",
    dependencies = {
      "saadparwaiz1/cmp_luasnip",
      "rafamadriz/friendly-snippets",
    },
    config = function()
      require("luasnip.loaders.from_vscode").lazy_load()
    end,
  },

  {
    "hrsh7th/nvim-cmp",
    dependencies = {
      "hrsh7th/cmp-nvim-lsp",
      "hrsh7th/cmp-buffer",
      "hrsh7th/cmp-path",
      "saadparwaiz1/cmp_luasnip",
    },
    config = function()
      local cmp = require("cmp")
      local luasnip = require("luasnip")

      local has_words_before = function()
        local line, col = unpack(vim.api.nvim_win_get_cursor(0))
        return col ~= 0 and vim.api.nvim_buf_get_lines(0, line - 1, line, true)[1]:sub(col, col):match("%s") == nil
      end

      cmp.setup({
        snippet = {
          expand = function(args)
            luasnip.lsp_expand(args.body)
          end,
        },
        window = {
          completion = cmp.config.window.bordered(),
          documentation = cmp.config.window.bordered(),
        },
        mapping = cmp.mapping.preset.insert({
          ["<C-Space>"] = cmp.mapping.complete(),
          ["<C-e>"] = cmp.mapping.abort(),
          ["<C-n>"] = cmp.mapping.select_next_item(),
          ["<C-p>"] = cmp.mapping.select_prev_item(),
          ["<CR>"] = cmp.mapping.confirm({ select = true }),
          ["<Tab>"] = cmp.mapping(function(fallback)
            if cmp.visible() then
              cmp.select_next_item()
            elseif luasnip.expand_or_jumpable() then
              luasnip.expand_or_jump()
            elseif has_words_before() then
              cmp.complete()
            else
              fallback()
            end
          end, { "i", "s" }),
          ["<S-Tab>"] = cmp.mapping(function(fallback)
            if cmp.visible() then
              cmp.select_prev_item()
            elseif luasnip.jumpable(-1) then
              luasnip.jump(-1)
            else
              fallback()
            end
          end, { "i", "s" }),
        }),
        sources = cmp.config.sources({
          { name = "nvim_lsp", priority = 100 },
          { name = "luasnip", priority = 90 },
          { name = "path", priority = 20 },
          { name = "buffer", priority = 10 },
        }),
      })
    end,
  },

  {
    "lukas-reineke/indent-blankline.nvim",
    main = "ibl",
    config = function()
      local highlight = {
        "RainbowRed",
        "RainbowYellow",
        "RainbowBlue",
        "RainbowOrange",
        "RainbowGreen",
        "RainbowViolet",
        "RainbowCyan",
      }
      local hooks = require("ibl.hooks")
      hooks.register(hooks.type.HIGHLIGHT_SETUP, function()
        vim.api.nvim_set_hl(0, "RainbowRed", { fg = "#E06C75" })
        vim.api.nvim_set_hl(0, "RainbowYellow", { fg = "#E5C07B" })
        vim.api.nvim_set_hl(0, "RainbowBlue", { fg = "#61AFEF" })
        vim.api.nvim_set_hl(0, "RainbowOrange", { fg = "#D19A66" })
        vim.api.nvim_set_hl(0, "RainbowGreen", { fg = "#98C379" })
        vim.api.nvim_set_hl(0, "RainbowViolet", { fg = "#C678DD" })
        vim.api.nvim_set_hl(0, "RainbowCyan", { fg = "#56B6C2" })
      end)
      require("ibl").setup({ indent = { highlight = highlight } })
    end,
  },

  { "hiphish/rainbow-delimiters.nvim" },

  {
    "folke/trouble.nvim",
    cmd = "Trouble",
    opts = {},
    keys = {
      { "<leader>xx", "<cmd>Trouble diagnostics toggle<CR>", desc = "Workspace diagnostics (Trouble)" },
      { "<leader>xX", "<cmd>Trouble diagnostics toggle filter.buf=0<CR>", desc = "Buffer diagnostics (Trouble)" },
      { "<leader>cl", "<cmd>Trouble lsp toggle focus=false win.position=right<CR>", desc = "LSP refs/defs (Trouble)" },
      { "<leader>xQ", "<cmd>Trouble qflist toggle<CR>", desc = "Quickfix list (Trouble)" },
    },
  },

  {
    "jake-stewart/multicursor.nvim",
    branch = "1.0",
    config = function()
      local mc = require("multicursor-nvim")
      mc.setup()
      local set = vim.keymap.set

      set({ "n", "x" }, "<leader>su", function() mc.lineAddCursor(-1) end, { desc = "Multicursor: add above" })
      set({ "n", "x" }, "<leader>sj", function() mc.lineAddCursor(1) end, { desc = "Multicursor: add below" })
      set({ "n", "x" }, "<leader>sn", function() mc.matchAddCursor(1) end, { desc = "Multicursor: match next" })
      set({ "n", "x" }, "<leader>sp", function() mc.matchAddCursor(-1) end, { desc = "Multicursor: match prev" })
      set({ "n", "x" }, "<leader>sa", mc.matchAllAddCursors, { desc = "Multicursor: match all" })
      set("n", "<leader>sal", mc.alignCursors, { desc = "Multicursor: align cursors" })

      -- Esc clears multicursors / search highlight in Normal mode, and ALWAYS exits Visual mode
      set("n", "<Esc>", function()
        if mc.hasCursors() then
          mc.clearCursors()
        else
          vim.cmd("nohlsearch")
        end
      end, { desc = "Clear multicursors / search highlight" })

      set("x", "<Esc>", function()
        if mc.hasCursors() then
          mc.clearCursors()
        end
        return "<Esc>"
      end, { expr = true, desc = "Clear multicursors & exit visual mode" })

      local hl = vim.api.nvim_set_hl
      hl(0, "MultiCursorCursor", { reverse = true })
      hl(0, "MultiCursorVisual", { link = "Visual" })
      hl(0, "MultiCursorSign", { link = "SignColumn" })
      hl(0, "MultiCursorMatchPreview", { link = "Search" })
    end,
  },

  {
    "nvim-telescope/telescope.nvim",
    dependencies = { "nvim-lua/plenary.nvim" },
    cmd = "Telescope",
    keys = {
      { "<C-p>", "<cmd>Telescope git_files<CR>", desc = "Find git files" },
      { "<leader>ff", "<cmd>Telescope find_files<CR>", desc = "Find files" },
      { "<leader>fg", "<cmd>Telescope live_grep<CR>", desc = "Live grep (rg)" },
      { "<leader>fb", "<cmd>Telescope buffers<CR>", desc = "Switch buffer" },
      { "<leader>fr", "<cmd>Telescope oldfiles<CR>", desc = "Recent files" },
      { "<leader>fs", "<cmd>Telescope lsp_document_symbols<CR>", desc = "LSP document symbols" },
      { "<leader>fh", "<cmd>Telescope help_tags<CR>", desc = "Help tags" },
      { "<leader>gb", "<cmd>Telescope git_branches<CR>", desc = "Git branches" },
      { "<leader>gc", "<cmd>Telescope git_commits<CR>", desc = "Git commits" },
      { "<leader>gs", "<cmd>Telescope git_status<CR>", desc = "Git status" },
    },
    opts = {
      defaults = {
        file_ignore_patterns = { "^%.git/" },
      },
    },
  },

  {
    "mikavilpas/yazi.nvim",
    dependencies = { "nvim-lua/plenary.nvim" },
    event = "VeryLazy",
    keys = {
      { "-", mode = { "n", "v" }, "<cmd>Yazi cwd<CR>", desc = "Open file popup in working dir (Yazi)" },
      {
        "<leader>e",
        function()
          require("yazi").yazi({ change_neovim_cwd_on_close = true }, vim.fn.getcwd())
        end,
        desc = "Change Neovim directory (Yazi)",
      },
    },
    opts = {
      open_for_directories = false,
      change_neovim_cwd_on_close = false,
      floating_window_scaling_factor = 0.9,
      yazi_floating_window_border = "rounded",
      keymaps = {
        show_help = "<f1>",
        open_file_in_horizontal_split = "<c-s>",
        open_file_in_vertical_split = "<c-v>",
        open_file_in_tab = "<c-t>",
        grep_in_directory = "<c-f>",
        cycle_open_buffers = "<tab>",
        copy_relative_path_to_selected_files = "<c-y>",
        send_to_quickfix_list = "<c-q>",
        change_working_directory = "<c-w>",
      },
      integrations = {
        grep_in_directory = "telescope",
      },
    },
  },

  {
    "stevearc/oil.nvim",
    dependencies = { "nvim-tree/nvim-web-devicons" },
    cmd = "Oil",
    keys = {
      { "<leader>E", "<cmd>Oil<CR>", desc = "File explorer (Oil)" },
    },
    opts = {
      view_options = { show_hidden = true },
      keymaps = {
        ["q"] = "actions.close",
        ["<C-h>"] = false,
        ["<C-l>"] = false,
        ["<C-s>"] = "actions.select_split",
        ["<C-v>"] = "actions.select_vsplit",
      },
    },
  },

  {
    "sindrets/diffview.nvim",
    dependencies = { "nvim-tree/nvim-web-devicons" },
    cmd = { "DiffviewOpen", "DiffviewClose", "DiffviewFileHistory" },
    keys = {
      { "<leader>gd", "<cmd>DiffviewOpen<CR>", desc = "Git diff / merge view (Diffview)" },
      { "<leader>gh", "<cmd>DiffviewFileHistory %<CR>", desc = "Git current file history" },
      { "<leader>gH", "<cmd>DiffviewFileHistory<CR>", desc = "Git repo commit history" },
      { "<leader>gq", "<cmd>DiffviewClose<CR>", desc = "Close Diffview" },
    },
    opts = function()
      local actions = require("diffview.actions")
      return {
        keymaps = {
          view = {
            -- Portuguese-keyboard friendly merge conflict navigation & resolution (no [ / ])
            { "n", "<leader>cn", actions.next_conflict, { desc = "Next merge conflict" } },
            { "n", "<leader>cp", actions.prev_conflict, { desc = "Previous merge conflict" } },
            { "n", "<leader>co", actions.conflict_choose("ours"), { desc = "Conflict: choose ours" } },
            { "n", "<leader>ct", actions.conflict_choose("theirs"), { desc = "Conflict: choose theirs" } },
            { "n", "<leader>cb", actions.conflict_choose("base"), { desc = "Conflict: choose base" } },
            { "n", "<leader>ca", actions.conflict_choose("all"), { desc = "Conflict: choose all" } },
          },
        },
      }
    end,
  },

  {
    "lewis6991/gitsigns.nvim",
    opts = {
      on_attach = function(bufnr)
        local gs = require("gitsigns")
        local map = function(lhs, rhs, desc)
          vim.keymap.set("n", lhs, rhs, { buffer = bufnr, desc = desc })
        end
        -- Portuguese-keyboard friendly hunk keymaps (no [ / ] AltGr chords)
        map("<leader>hn", function() gs.nav_hunk("next") end, "Next git hunk")
        map("<leader>hp", function() gs.nav_hunk("prev") end, "Previous git hunk")
        map("<leader>hs", gs.stage_hunk, "Stage git hunk")
        map("<leader>hr", gs.reset_hunk, "Reset git hunk")
        map("<leader>hb", gs.blame_line, "Blame current line")
      end,
    },
  },

  {
    "nvim-lualine/lualine.nvim",
    dependencies = { "nvim-tree/nvim-web-devicons" },
    opts = {
      options = { theme = "auto", globalstatus = true },
    },
  },

  {
    "folke/which-key.nvim",
    event = "VeryLazy",
    opts = {
      spec = {
        { "<leader>f", group = "Find (Telescope)" },
        { "<leader>c", group = "Code / LSP" },
        { "<leader>d", group = "Diagnostics" },
        { "<leader>g", group = "Git" },
        { "<leader>h", group = "Git Hunks" },
        { "<leader>j", group = "Junie AI" },
        { "<leader>s", group = "Multicursor / Surround" },
        { "<leader>x", group = "Trouble" },
        { "<leader>y", group = "YAML / DevOps" },
        { "<leader>q", group = "Quit / Macros" },
      },
    },
  },
}
