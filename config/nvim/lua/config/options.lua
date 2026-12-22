-- Core editor options, OSC 52 write-only clipboard, safe auto-save, and DevOps filetypes

local opt = vim.opt

-- Let our smart edge-splitting navigate() own Ctrl-h/j/k/l
vim.g.tmux_navigator_no_mappings = 1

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
opt.inccommand = "nosplit"

opt.splitright = true
opt.splitbelow = true
opt.scrolloff = 6
opt.sidescrolloff = 8
opt.wrap = false
opt.updatetime = 250
opt.timeoutlen = 300
opt.undofile = true
opt.swapfile = false
opt.autoread = true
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

-- Auto-save real file buffers when leaving insert mode (skips Oil, Telescope, Diffview, terminals)
vim.api.nvim_create_autocmd("InsertLeave", {
  callback = function(args)
    local bo = vim.bo[args.buf]
    if bo.buftype == "" and bo.modifiable and not bo.readonly and vim.api.nvim_buf_get_name(args.buf) ~= "" then
      vim.cmd("silent! update")
    end
  end,
})

-- Real-time auto-reload when external tools (e.g. Junie in tmux side-pane) modify open files on disk
local autoreload_group = vim.api.nvim_create_augroup("DevboxAutoReload", { clear = true })
vim.api.nvim_create_autocmd({ "FocusGained", "BufEnter", "CursorHold", "CursorHoldI", "TermClose", "TermLeave" }, {
  group = autoreload_group,
  callback = function()
    if vim.fn.mode() ~= "c" then
      vim.cmd("silent! checktime")
    end
  end,
})

local uv = vim.uv or vim.loop
local fs_watchers = {}

local function stop_buf_watcher(buf)
  local entry = fs_watchers[buf]
  if not entry then
    return
  end
  fs_watchers[buf] = nil
  if entry.timer then
    pcall(function() entry.timer:stop(); entry.timer:close() end)
  end
  if entry.handle then
    pcall(function() entry.handle:stop(); entry.handle:close() end)
  end
end

local function watch_buf_file(buf)
  stop_buf_watcher(buf)
  if not vim.api.nvim_buf_is_valid(buf) or vim.bo[buf].buftype ~= "" then
    return
  end
  local path = vim.api.nvim_buf_get_name(buf)
  if path == "" then
    return
  end
  local dir = vim.fn.fnamemodify(path, ":h")
  local base = vim.fn.fnamemodify(path, ":t")
  if dir == "" or base == "" or vim.fn.isdirectory(dir) ~= 1 then
    return
  end
  local handle = uv.new_fs_event()
  if not handle then
    return
  end
  local timer = uv.new_timer()
  fs_watchers[buf] = { handle = handle, timer = timer }
  -- Watch parent directory so atomic temp-file renames (used by AI agents) are caught too
  handle:start(dir, {}, function(err, fname)
    if err or (fname and fname ~= base) then
      return
    end
    if not timer then
      return
    end
    timer:stop()
    timer:start(150, 0, vim.schedule_wrap(function()
      if vim.api.nvim_buf_is_valid(buf) and vim.fn.mode() ~= "c" then
        vim.cmd("silent! checktime " .. buf)
      end
    end))
  end)
end

vim.api.nvim_create_autocmd({ "BufReadPost", "BufFilePost" }, {
  group = autoreload_group,
  callback = function(args)
    watch_buf_file(args.buf)
  end,
})

vim.api.nvim_create_autocmd({ "BufDelete", "BufWipeout" }, {
  group = autoreload_group,
  callback = function(args)
    stop_buf_watcher(args.buf)
  end,
})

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
