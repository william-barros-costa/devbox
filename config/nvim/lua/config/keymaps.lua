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

-- Persistent Junie CLI integration: native tmux right-side pane (with float fallback outside tmux)
local junie_float = { buf = nil, win = nil, job = nil }

local function tmux_run(args)
  local res = vim.system(vim.list_extend({ "tmux" }, args), { text = true }):wait()
  if res.code ~= 0 then
    return nil
  end
  return (res.stdout or ""):gsub("%s+$", "")
end

local function find_junie_pane()
  local out = tmux_run({ "list-panes", "-a", "-F", "#{pane_id}\t#{window_id}\t#{@devbox_junie}\t#{pane_dead}" })
  if not out or out == "" then
    return nil
  end
  for line in out:gmatch("[^\r\n]+") do
    local pid, wid, tag, dead = line:match("^([^\t]+)\t([^\t]+)\t([^\t]*)\t([^\t]*)$")
    if tag == "1" and dead ~= "1" then
      return { pane_id = pid, window_id = wid }
    end
  end
  return nil
end

local function spawn_junie_pane(cmd)
  local cwd = vim.fn.getcwd()
  local pid = tmux_run({ "split-window", "-h", "-l", "40%", "-c", cwd, "-P", "-F", "#{pane_id}", cmd or "junie" })
  if pid and pid ~= "" and (not cmd or cmd == "junie") then
    tmux_run({ "set-option", "-p", "-t", pid, "@devbox_junie", "1" })
  end
  return pid
end

local function ensure_junie_pane()
  local cur_win = tmux_run({ "display-message", "-p", "#{window_id}" })
  local existing = find_junie_pane()
  if existing then
    if existing.window_id ~= cur_win then
      tmux_run({ "join-pane", "-h", "-l", "40%", "-s", existing.pane_id })
    end
    tmux_run({ "select-pane", "-t", existing.pane_id })
    return existing.pane_id, false
  end
  local pid = spawn_junie_pane("junie")
  return pid, true
end

local function send_to_junie_pane(pane_id, text, cold_start)
  if not pane_id or pane_id == "" then
    return
  end
  if not cold_start then
    vim.defer_fn(function()
      tmux_run({ "send-keys", "-t", pane_id, "-l", "--", text })
    end, 80)
    return
  end

  -- Poll capture-pane until Junie finishes rendering its initial TUI prompt (settled for 600ms, max 4.5s)
  local uv = vim.uv or vim.loop
  local timer = uv.new_timer()
  local last_snap = ""
  local stable_ticks = 0
  local elapsed = 0
  local sent = false

  local function finish()
    if sent then
      return
    end
    sent = true
    if timer then
      pcall(function() timer:stop(); timer:close() end)
      timer = nil
    end
    tmux_run({ "send-keys", "-t", pane_id, "-l", "--", text })
  end

  timer:start(300, 300, vim.schedule_wrap(function()
    elapsed = elapsed + 300
    local snap = tmux_run({ "capture-pane", "-p", "-t", pane_id }) or ""
    local non_empty = snap:gsub("%s+", "") ~= ""
    if non_empty and snap == last_snap then
      stable_ticks = stable_ticks + 1
    else
      stable_ticks = 0
      last_snap = snap
    end
    if stable_ticks >= 2 or elapsed >= 4500 then
      finish()
    end
  end))
end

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

local function toggle_junie_float()
  if junie_float.win and vim.api.nvim_win_is_valid(junie_float.win) then
    vim.api.nvim_win_close(junie_float.win, true)
    junie_float.win = nil
    vim.cmd("checktime")
    return false
  end
  local cold = false
  if not (junie_float.buf and vim.api.nvim_buf_is_valid(junie_float.buf)) then
    cold = true
    junie_float.buf = vim.api.nvim_create_buf(false, true)
    junie_float.win = vim.api.nvim_open_win(junie_float.buf, true, junie_float_opts())
    junie_float.job = vim.fn.termopen("junie", {
      on_exit = function()
        if junie_float.win and vim.api.nvim_win_is_valid(junie_float.win) then
          vim.api.nvim_win_close(junie_float.win, true)
        end
        if junie_float.buf and vim.api.nvim_buf_is_valid(junie_float.buf) then
          vim.api.nvim_buf_delete(junie_float.buf, { force = true })
        end
        junie_float = { buf = nil, win = nil, job = nil }
        vim.cmd("checktime")
      end,
    })
    vim.keymap.set("t", "<C-q>", function()
      vim.cmd("stopinsert")
      toggle_junie_float()
    end, { buffer = junie_float.buf, desc = "Hide Junie window (keep session alive)" })
  else
    junie_float.win = vim.api.nvim_open_win(junie_float.buf, true, junie_float_opts())
  end
  vim.cmd("startinsert")
  return cold
end

local function toggle_junie()
  if not vim.env.TMUX then
    toggle_junie_float()
    return
  end
  local cur_win = tmux_run({ "display-message", "-p", "#{window_id}" })
  local existing = find_junie_pane()
  if existing and existing.window_id == cur_win then
    -- Hide Junie into a detached tmux background window without killing the session
    tmux_run({ "break-pane", "-d", "-s", existing.pane_id, "-n", "junie-bg" })
    vim.cmd("silent! checktime")
  else
    ensure_junie_pane()
  end
end

local function send_refs_to_junie(refs)
  if #refs == 0 then
    vim.notify("No file buffer(s) to send to Junie", vim.log.levels.WARN)
    return
  end
  local text = table.concat(refs, " ") .. " "
  if vim.env.TMUX then
    local pid, cold = ensure_junie_pane()
    send_to_junie_pane(pid, text, cold)
  else
    local cold = false
    if not (junie_float.win and vim.api.nvim_win_is_valid(junie_float.win)) then
      cold = toggle_junie_float()
    end
    if junie_float.job then
      vim.defer_fn(function()
        if junie_float.job then
          vim.fn.chansend(junie_float.job, text)
        end
      end, cold and 2000 or 80)
    end
  end
end

local function send_file_to_junie(with_range)
  local rel = vim.fn.fnamemodify(vim.api.nvim_buf_get_name(0), ":.")
  if rel == "" or vim.bo.buftype ~= "" then
    vim.notify("No file in current buffer to send to Junie", vim.log.levels.WARN)
    return
  end
  local ref = "@" .. rel
  if with_range then
    local l1 = vim.fn.line("v")
    local l2 = vim.fn.line(".")
    if l1 > l2 then
      l1, l2 = l2, l1
    end
    ref = string.format("@%s:%d-%d", rel, l1, l2)
    local esc = vim.api.nvim_replace_termcodes("<Esc>", true, false, true)
    vim.api.nvim_feedkeys(esc, "nx", false)
  end
  send_refs_to_junie({ ref })
end

local function send_open_buffers_to_junie()
  local refs = {}
  local seen = {}
  -- Include currently visible windows first, then any other listed real file buffers
  for _, win in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
    local buf = vim.api.nvim_win_get_buf(win)
    if vim.bo[buf].buftype == "" then
      local name = vim.api.nvim_buf_get_name(buf)
      if name ~= "" then
        local rel = vim.fn.fnamemodify(name, ":.")
        if not seen[rel] then
          seen[rel] = true
          table.insert(refs, "@" .. rel)
        end
      end
    end
  end
  for _, buf in ipairs(vim.api.nvim_list_bufs()) do
    if vim.api.nvim_buf_is_loaded(buf) and vim.bo[buf].buflisted and vim.bo[buf].buftype == "" then
      local name = vim.api.nvim_buf_get_name(buf)
      if name ~= "" then
        local rel = vim.fn.fnamemodify(name, ":.")
        if not seen[rel] then
          seen[rel] = true
          table.insert(refs, "@" .. rel)
        end
      end
    end
  end
  send_refs_to_junie(refs)
end

local function open_junie_review()
  if vim.env.TMUX then
    spawn_junie_pane("junie --review")
    return
  end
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

map("n", "<leader>jj", toggle_junie, { desc = "Junie AI: toggle tmux side-pane" })
map("n", "<leader>jf", function() send_file_to_junie(false) end, { desc = "Junie AI: send focused @file" })
map("x", "<leader>jf", function() send_file_to_junie(true) end, { desc = "Junie AI: send selected @file:lines" })
map("n", "<leader>jb", send_open_buffers_to_junie, { desc = "Junie AI: send all open @buffers" })
map("n", "<leader>jr", open_junie_review, { desc = "Junie AI: review current branch" })
