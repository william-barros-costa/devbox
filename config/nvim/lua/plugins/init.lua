-- Pre-baked DevOps Neovim plugin set (synced at container build time)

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
    "nvim-treesitter/nvim-treesitter",
    lazy = false,
    build = ":TSUpdate",
  },

  { "neovim/nvim-lspconfig" },

  {
    "hrsh7th/nvim-cmp",
    dependencies = {
      "hrsh7th/cmp-nvim-lsp",
      "hrsh7th/cmp-buffer",
      "hrsh7th/cmp-path",
    },
    config = function()
      local cmp = require("cmp")
      cmp.setup({
        mapping = cmp.mapping.preset.insert({
          ["<C-Space>"] = cmp.mapping.complete(),
          ["<CR>"] = cmp.mapping.confirm({ select = true }),
          ["<Tab>"] = cmp.mapping.select_next_item(),
          ["<S-Tab>"] = cmp.mapping.select_prev_item(),
        }),
        sources = cmp.config.sources({
          { name = "nvim_lsp" },
          { name = "path" },
          { name = "buffer" },
        }),
      })
    end,
  },

  {
    "nvim-telescope/telescope.nvim",
    dependencies = { "nvim-lua/plenary.nvim" },
    keys = {
      { "<leader>ff", "<cmd>Telescope find_files<CR>", desc = "Find files" },
      { "<leader>fg", "<cmd>Telescope live_grep<CR>", desc = "Live grep (rg)" },
      { "<leader>fb", "<cmd>Telescope buffers<CR>", desc = "Switch buffer" },
      { "<leader>fh", "<cmd>Telescope help_tags<CR>", desc = "Help tags" },
      { "<leader>gb", "<cmd>Telescope git_branches<CR>", desc = "Git branches (Telescope)" },
      { "<leader>gc", "<cmd>Telescope git_commits<CR>", desc = "Git commits (Telescope)" },
      { "<leader>gs", "<cmd>Telescope git_status<CR>", desc = "Git status (Telescope)" },
    },
    opts = {
      defaults = {
        file_ignore_patterns = { "^%.git/" },
      },
    },
  },

  {
    "stevearc/oil.nvim",
    dependencies = { "nvim-tree/nvim-web-devicons" },
    keys = {
      { "-", "<cmd>Oil<CR>", desc = "Open parent directory (Oil)" },
      { "<leader>e", "<cmd>Oil<CR>", desc = "File explorer (Oil)" },
    },
    opts = {
      view_options = { show_hidden = true },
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
    opts = {},
  },
}
