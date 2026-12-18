-- Core editor options & OSC 52 write-only clipboard (avoids Kitty read prompts)

local opt = vim.opt

opt.number = true
opt.relativenumber = true
opt.signcolumn = "yes"
opt.cursorline = true
opt.termguicolors = true

opt.expandtab = true
opt.shiftwidth = 2
opt.tabstop = 2
opt.softtabstop = 2
opt.smartindent = true

opt.ignorecase = true
opt.smartcase = true
opt.incsearch = true
opt.hlsearch = true

opt.splitright = true
opt.splitbelow = true
opt.scrolloff = 6
opt.sidescrolloff = 8
opt.wrap = false
opt.updatetime = 250
opt.timeoutlen = 300
opt.undofile = true
opt.swapfile = false
opt.completeopt = { "menu", "menuone", "noselect" }

-- OSC 52 write-only clipboard: yank copies to host Kitty clipboard; paste uses Ctrl+Shift+V
local osc52 = require("vim.ui.clipboard.osc52")
local function paste_noop()
  return { vim.split(vim.fn.getreg(""), "\n"), vim.fn.getregtype("") }
end

vim.g.clipboard = {
  name = "OSC 52 (write-only)",
  copy = {
    ["+"] = osc52.copy("+"),
    ["*"] = osc52.copy("*"),
  },
  paste = {
    ["+"] = paste_noop,
    ["*"] = paste_noop,
  },
}
opt.clipboard = "unnamedplus"

-- DevOps filetype associations (only mark templates/*.yml as helm inside a real Helm chart)
local function helm_or_yaml(path)
  if vim.fs.find("Chart.yaml", { path = vim.fs.dirname(path), upward = true })[1] then
    return "helm"
  end
  return "yaml"
end

vim.filetype.add({
  filename = {
    ["Containerfile"] = "dockerfile",
    ["Dockerfile"] = "dockerfile",
  },
  pattern = {
    [".*/Containerfile%..*"] = "dockerfile",
    [".*%.tf"] = "terraform",
    [".*%.tfvars"] = "terraform-vars",
    [".*%.hcl"] = "hcl",
    [".*/templates/.*%.ya?ml"] = helm_or_yaml,
    [".*/templates/.*%.tpl"] = helm_or_yaml,
    [".*/templates/.*%.txt"] = function(path)
      if vim.fs.find("Chart.yaml", { path = vim.fs.dirname(path), upward = true })[1] then
        return "helm"
      end
      return "text"
    end,
  },
})

-- Enable native Treesitter highlighting whenever a baked parser exists
vim.api.nvim_create_autocmd("FileType", {
  callback = function(args)
    pcall(vim.treesitter.start, args.buf)
  end,
})
