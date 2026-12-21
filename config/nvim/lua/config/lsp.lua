-- Native Neovim LSP wiring (all servers pre-installed via mise/npm/uv; Mason disabled)

local ok_cmp, cmp_lsp = pcall(require, "cmp_nvim_lsp")
local capabilities = ok_cmp and cmp_lsp.default_capabilities() or vim.lsp.protocol.make_client_capabilities()

vim.lsp.config("*", {
  capabilities = capabilities,
})

local yaml_schemas = {
  {
    name = "GitLab CI/CD",
    uri = "https://gitlab.com/gitlab-org/gitlab/-/raw/master/app/assets/javascripts/editor/schema/ci.json",
  },
  {
    name = "Drone CI Pipeline",
    uri = "https://www.schemastore.org/drone.json",
  },
  {
    name = "Kubernetes",
    uri = "kubernetes",
  },
  {
    name = "Docker / Podman Compose",
    uri = "https://raw.githubusercontent.com/compose-spec/compose-spec/master/schema/compose-spec.json",
  },
  {
    name = "GitHub Actions Workflow",
    uri = "https://json.schemastore.org/github-workflow.json",
  },
  {
    name = "Ansible Playbook",
    uri = "https://json.schemastore.org/ansible-playbook.json",
  },
  {
    name = "Kustomization",
    uri = "https://json.schemastore.org/kustomization.json",
  },
  {
    name = "Helm Chart.yaml",
    uri = "https://json.schemastore.org/chart.json",
  },
  {
    name = "None (plain YAML)",
    uri = nil,
  },
}

vim.lsp.config("yamlls", {
  settings = {
    yaml = {
      validate = true,
      completion = true,
      hover = true,
      schemaStore = { enable = true },
      schemas = {
        kubernetes = { "k8s/**/*.yaml", "k8s/**/*.yml", "manifests/**/*.yaml", "*.k8s.yaml" },
        ["https://www.schemastore.org/drone.json"] = {
          ".drone.yml",
          ".drone.yaml",
          "*drone*.yml",
          "*drone*.yaml",
        },
        ["https://gitlab.com/gitlab-org/gitlab/-/raw/master/app/assets/javascripts/editor/schema/ci.json"] = {
          ".gitlab-ci.yml",
          ".gitlab-ci.yaml",
          ".gitlab/**/*.yml",
          ".gitlab/**/*.yaml",
          "ci/**/*.yml",
          "ci/**/*.yaml",
          "*gitlab-ci*.yml",
          "*gitlab-ci*.yaml",
        },
      },
    },
  },
})

local function apply_yaml_schema(bufnr, schema_uri, label)
  local path = vim.api.nvim_buf_get_name(bufnr)
  if path == "" then
    vim.notify("Save the buffer first before assigning a YAML schema", vim.log.levels.WARN)
    return
  end

  if vim.bo[bufnr].filetype ~= "yaml" then
    vim.bo[bufnr].filetype = "yaml"
  end

  local clients = vim.lsp.get_clients({ bufnr = bufnr, name = "yamlls" })
  if #clients == 0 then
    vim.notify("yamlls not attached yet; wait a second and retry", vim.log.levels.WARN)
    return
  end

  local file_glob = "**/" .. vim.fs.basename(path)
  local rel_path = vim.fn.fnamemodify(path, ":.")
  local target_patterns = { path, rel_path }

  for _, client in ipairs(clients) do
    local settings = client.config.settings or {}
    settings.yaml = settings.yaml or {}
    settings.yaml.schemas = settings.yaml.schemas or {}

    -- Remove previous per-file assignment for this buffer from all schemas
    for uri, patterns in pairs(settings.yaml.schemas) do
      if type(patterns) == "table" then
        local filtered = {}
        for _, p in ipairs(patterns) do
          if p ~= path and p ~= rel_path and p ~= file_glob then
            table.insert(filtered, p)
          end
        end
        settings.yaml.schemas[uri] = filtered
      elseif patterns == path or patterns == rel_path then
        settings.yaml.schemas[uri] = nil
      end
    end

    if schema_uri then
      local existing = settings.yaml.schemas[schema_uri]
      if type(existing) ~= "table" then
        existing = existing and { existing } or {}
      end
      for _, p in ipairs(target_patterns) do
        table.insert(existing, p)
      end
      settings.yaml.schemas[schema_uri] = existing
    end

    client.config.settings = settings
    client:notify("workspace/didChangeConfiguration", { settings = settings })
  end

  vim.notify("YAML schema -> " .. label, vim.log.levels.INFO)
end

-- <Space>ys: interactively pick/toggle YAML schema for the current file
vim.keymap.set("n", "<leader>ys", function()
  local bufnr = vim.api.nvim_get_current_buf()
  vim.ui.select(yaml_schemas, {
    prompt = "Select YAML schema for this file:",
    format_item = function(item) return item.name end,
  }, function(choice)
    if choice then
      apply_yaml_schema(bufnr, choice.uri, choice.name)
    end
  end)
end, { desc = "Select YAML schema (GitLab/K8s/Compose/Ansible)" })

-- <Space>yf: toggle DevOps YAML filetype (yaml / helm / yaml.ansible)
vim.keymap.set("n", "<leader>yf", function()
  vim.ui.select({ "yaml", "helm", "yaml.ansible" }, {
    prompt = "Select YAML filetype:",
  }, function(choice)
    if choice then
      vim.bo.filetype = choice
      vim.notify("Filetype -> " .. choice, vim.log.levels.INFO)
    end
  end)
end, { desc = "Switch YAML filetype (yaml / helm / ansible)" })

-- Native `drone lint` semantic syntax checker wired into vim.diagnostic (auto on save + <Space>yd)
local drone_ns = vim.api.nvim_create_namespace("drone_lint")

local function run_drone_lint(bufnr, notify_ok)
  bufnr = bufnr or vim.api.nvim_get_current_buf()
  local path = vim.api.nvim_buf_get_name(bufnr)
  if path == "" or vim.fn.executable("drone") ~= 1 then
    return
  end

  vim.system({ "drone", "lint", path }, { text = true }, function(res)
    vim.schedule(function()
      if not vim.api.nvim_buf_is_valid(bufnr) then
        return
      end
      if res.code == 0 then
        vim.diagnostic.reset(drone_ns, bufnr)
        if notify_ok then
          vim.notify("drone lint: valid pipeline", vim.log.levels.INFO)
        end
        return
      end
      local msg = vim.trim((res.stderr ~= "" and res.stderr) or res.stdout or "drone lint failed")
      local lnum = tonumber(msg:match("line (%d+)")) or 1
      vim.diagnostic.set(drone_ns, bufnr, {
        {
          lnum = math.max(0, lnum - 1),
          col = 0,
          severity = vim.diagnostic.severity.ERROR,
          source = "drone lint",
          message = msg,
        },
      })
    end)
  end)
end

vim.api.nvim_create_autocmd("BufWritePost", {
  pattern = { ".drone.yml", ".drone.yaml", "*drone*.yml", "*drone*.yaml" },
  callback = function(ev)
    run_drone_lint(ev.buf, false)
  end,
})

vim.keymap.set("n", "<leader>yd", function()
  run_drone_lint(0, true)
end, { desc = "Drone lint current pipeline file" })

vim.lsp.config("lua_ls", {
  settings = {
    Lua = {
      diagnostics = { globals = { "vim" } },
      workspace = { checkThirdParty = false },
      telemetry = { enable = false },
    },
  },
})

local servers = {
  "terraformls",
  "yamlls",
  "helm_ls",
  "bashls",
  "dockerls",
  "ansiblels",
  "basedpyright",
  "ruff",
  "lua_ls",
}

for _, server in ipairs(servers) do
  vim.lsp.enable(server)
end

vim.api.nvim_create_autocmd("LspAttach", {
  callback = function(ev)
    local opts = { buffer = ev.buf, silent = true }
    local map = function(lhs, rhs, desc)
      vim.keymap.set("n", lhs, rhs, vim.tbl_extend("force", opts, { desc = desc }))
    end
    map("gd", vim.lsp.buf.definition, "Go to definition")
    map("<leader>cd", vim.lsp.buf.definition, "Code: go to definition")
    map("gr", vim.lsp.buf.references, "Find references")
    map("K", vim.lsp.buf.hover, "Hover docs")
    map("<leader>ci", vim.lsp.buf.hover, "Code: inspect / hover docs")
    map("<leader>cr", vim.lsp.buf.rename, "Code: rename symbol")
    map("<leader>ca", vim.lsp.buf.code_action, "Code: action")
    map("<leader>cf", function() vim.lsp.buf.format({ async = true }) end, "Code: format buffer")
    map("<leader>cs", "<cmd>Telescope lsp_document_symbols<CR>", "Code: document symbols")
  end,
})
