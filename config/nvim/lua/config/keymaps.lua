-- Core ergonomic keymaps (Portuguese-keyboard friendly: zero AltGr [ ] { } or dead keys)

local map = vim.keymap.set

-- Save, quit, macros
map("n", "<leader>w", "<cmd>w<CR>", { desc = "Save buffer" })
map("n", "<leader>qq", "<cmd>q<CR>", { desc = "Quit window" })
map("n", "<leader>qj", "@q", { desc = "Replay @q macro" })

-- Centered half-page scrolling, visual block, buffer cycling
map("n", "<C-d>", "<C-d>zz", { desc = "Half-page down (centered)" })
map("n", "<C-u>", "<C-u>zz", { desc = "Half-page up (centered)" })
map("n", "<C-b>", "<C-v>", { desc = "Visual block mode" })
map("n", "H", "<cmd>bprevious<CR>", { desc = "Previous buffer" })
map("n", "L", "<cmd>bnext<CR>", { desc = "Next buffer" })

-- Resize splits with Ctrl+Arrows
map("n", "<C-Up>", "<cmd>resize -2<CR>", { desc = "Decrease split height" })
map("n", "<C-Down>", "<cmd>resize +2<CR>", { desc = "Increase split height" })
map("n", "<C-Left>", "<cmd>vertical resize -2<CR>", { desc = "Decrease split width" })
map("n", "<C-Right>", "<cmd>vertical resize +2<CR>", { desc = "Increase split width" })

-- Smart Ctrl-h/j/k/l navigation: Neovim split -> tmux pane -> auto-create split at edge
local function navigate(direction)
  local has_nvim_win = vim.fn.winnr(direction) ~= vim.fn.winnr()
  if has_nvim_win then
    vim.cmd("wincmd " .. direction)
    return
  end

  if vim.env.TMUX then
    local tmux_edge = ({ h = "left", j = "bottom", k = "top", l = "right" })[direction]
    local at_edge = vim.fn.system('tmux display-message -p "#{pane_at_' .. tmux_edge .. '}"')
    if not string.find(at_edge, "1") then
      local nav_dir = ({ h = "Left", j = "Down", k = "Up", l = "Right" })[direction]
      vim.cmd("TmuxNavigate" .. nav_dir)
      return
    end
  end

  local split_cmd = ({ h = "vsplit", j = "split", k = "split", l = "vsplit" })[direction]
  vim.cmd(split_cmd)
  vim.cmd("wincmd " .. direction)
end

map("n", "<C-h>", function() navigate("h") end, { desc = "Navigate/split left" })
map("n", "<C-j>", function() navigate("j") end, { desc = "Navigate/split down" })
map("n", "<C-k>", function() navigate("k") end, { desc = "Navigate/split up" })
map("n", "<C-l>", function() navigate("l") end, { desc = "Navigate/split right" })

-- Diagnostics (Portuguese-keyboard friendly)
map("n", "<leader>dp", function() vim.diagnostic.jump({ count = -1 }) end, { desc = "Previous diagnostic" })
map("n", "<leader>dn", function() vim.diagnostic.jump({ count = 1 }) end, { desc = "Next diagnostic" })
map("n", "<leader>dd", vim.diagnostic.open_float, { desc = "Show line diagnostics" })

-- Visual mode ergonomics: keep indent selection, move lines, paste without overwriting register
map("v", "<", "<gv")
map("v", ">", ">gv")
map("v", "<A-j>", ":m '>+1<CR>gv=gv", { desc = "Move selection down" })
map("v", "<A-k>", ":m '<-2<CR>gv=gv", { desc = "Move selection up" })
map("v", "p", '"_dP', { desc = "Paste without overwriting yank register" })

-- Custom visual surround (<Space>sw: zero conflict with multicursor <Space>su/sj/sn/sp/sa)
local function surround_selection()
  local key = vim.fn.input("Surround with: ")
  if key == "" then
    return
  end
  local tag = key:match("<%s*(%a+)")
  local closing = ({ ["["] = "]", ["{"] = "}", ["("] = ")" })[key] or (tag and ("</" .. tag .. ">")) or key
  local cmd = "di" .. key .. "<Esc>pa" .. closing .. "<Esc>"
  vim.fn.feedkeys(vim.api.nvim_replace_termcodes(cmd, true, true, true))
end
map("v", "<leader>sw", surround_selection, { desc = "Surround visual selection" })

-- Replace visually selected text across file (interactive prompt; never auto-executes)
map("x", "<leader>r", function()
  local m = vim.fn.mode()
  if m ~= "v" and m ~= "V" and m ~= "\22" then
    m = "v"
  end
  local lines = vim.fn.getregion(vim.fn.getpos("v"), vim.fn.getpos("."), { type = m })
  local selected = table.concat(lines, "\n")
  if selected == "" then
    return
  end

  local esc = vim.api.nvim_replace_termcodes("<Esc>", true, false, true)
  vim.api.nvim_feedkeys(esc, "nx", false)

  local preview = selected:gsub("\n", "\\n")
  if #preview > 40 then
    preview = preview:sub(1, 37) .. "..."
  end

  vim.schedule(function()
    vim.ui.input({ prompt = 'Replace "' .. preview .. '" with: ' }, function(replacement)
      if replacement == nil then
        return
      end
      local pat = vim.fn.escape(selected, [[/\]]):gsub("\r", [[\r]]):gsub("\n", [[\n]])
      local rep = vim.fn.escape(replacement, [[/\&~]]):gsub("\r", [[\r]]):gsub("\n", [[\n]])
      local ok, err = pcall(vim.cmd, string.format("%%s/\\V%s/%s/g", pat, rep))
      if ok then
        vim.cmd("nohlsearch")
      else
        vim.notify(tostring(err), vim.log.levels.WARN)
      end
    end)
  end)
end, { desc = "Replace selected text globally" })

-- Floating lazygit popup (Telescope-style rounded window; real PTY for GPG/SSH prompts)
local function open_floating_lazygit()
  local width = math.floor(vim.o.columns * 0.92)
  local height = math.floor(vim.o.lines * 0.90)
  local row = math.floor((vim.o.lines - height) / 2)
  local col = math.floor((vim.o.columns - width) / 2)

  local buf = vim.api.nvim_create_buf(false, true)
  local win = vim.api.nvim_open_win(buf, true, {
    relative = "editor",
    width = width,
    height = height,
    row = row,
    col = col,
    style = "minimal",
    border = "rounded",
    title = " lazygit ",
    title_pos = "center",
  })

  vim.fn.termopen("lazygit", {
    on_exit = function()
      if vim.api.nvim_win_is_valid(win) then
        vim.api.nvim_win_close(win, true)
      end
      if vim.api.nvim_buf_is_valid(buf) then
        vim.api.nvim_buf_delete(buf, { force = true })
      end
      vim.cmd("checktime")
    end,
  })
  vim.cmd("startinsert")
end

map("n", "<leader>gg", open_floating_lazygit, { desc = "Git UI (floating lazygit)" })

-- Persistent toggleable floating Junie CLI window (Telescope-style frame; preserves session when hidden)
local junie_state = { buf = nil, win = nil, job = nil }

local function junie_float_opts(title)
  local width = math.floor(vim.o.columns * 0.92)
  local height = math.floor(vim.o.lines * 0.90)
  return {
    relative = "editor",
    width = width,
    height = height,
    row = math.floor((vim.o.lines - height) / 2),
    col = math.floor((vim.o.columns - width) / 2),
    style = "minimal",
    border = "rounded",
    title = title or " junie (Ctrl-q to hide) ",
    title_pos = "center",
  }
end

local function toggle_junie()
  if junie_state.win and vim.api.nvim_win_is_valid(junie_state.win) then
    vim.api.nvim_win_close(junie_state.win, true)
    junie_state.win = nil
    vim.cmd("checktime")
    return
  end

  if not (junie_state.buf and vim.api.nvim_buf_is_valid(junie_state.buf)) then
    junie_state.buf = vim.api.nvim_create_buf(false, true)
    junie_state.win = vim.api.nvim_open_win(junie_state.buf, true, junie_float_opts())
    junie_state.job = vim.fn.termopen("junie", {
      on_exit = function()
        if junie_state.win and vim.api.nvim_win_is_valid(junie_state.win) then
          vim.api.nvim_win_close(junie_state.win, true)
        end
        if junie_state.buf and vim.api.nvim_buf_is_valid(junie_state.buf) then
          vim.api.nvim_buf_delete(junie_state.buf, { force = true })
        end
        junie_state = { buf = nil, win = nil, job = nil }
        vim.cmd("checktime")
      end,
    })
    -- Ctrl-q hides the Junie float without killing your active session
    vim.keymap.set("t", "<C-q>", function()
      vim.cmd("stopinsert")
      toggle_junie()
    end, { buffer = junie_state.buf, desc = "Hide Junie window (keep session alive)" })
  else
    junie_state.win = vim.api.nvim_open_win(junie_state.buf, true, junie_float_opts())
  end
  vim.cmd("startinsert")
end

local function send_file_to_junie()
  local rel = vim.fn.fnamemodify(vim.api.nvim_buf_get_name(0), ":.")
  if rel == "" then
    vim.notify("No file in current buffer to send to Junie", vim.log.levels.WARN)
    return
  end
  if not (junie_state.win and vim.api.nvim_win_is_valid(junie_state.win)) then
    toggle_junie()
  end
  if junie_state.job then
    vim.fn.chansend(junie_state.job, "@" .. rel .. " ")
  end
end

local function open_junie_review()
  local buf = vim.api.nvim_create_buf(false, true)
  local win = vim.api.nvim_open_win(buf, true, junie_float_opts(" junie --review "))
  vim.fn.termopen("junie --review", {
    on_exit = function()
      if vim.api.nvim_win_is_valid(win) then vim.api.nvim_win_close(win, true) end
      if vim.api.nvim_buf_is_valid(buf) then vim.api.nvim_buf_delete(buf, { force = true }) end
      vim.cmd("checktime")
    end,
  })
  vim.cmd("startinsert")
end

map("n", "<leader>jj", toggle_junie, { desc = "Junie AI (toggle floating window)" })
map("n", "<leader>jf", send_file_to_junie, { desc = "Junie AI: send current @file" })
map("n", "<leader>jr", open_junie_review, { desc = "Junie AI: review current branch" })
