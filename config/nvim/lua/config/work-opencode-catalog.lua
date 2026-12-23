local ui = require("config.work-opencode")
local Promise = require("opencode.promise")

local M = {}

local function location(target, session)
  return session and session.location or { directory = target.directory }
end

local function pick_variant(target, model, select)
  local entries = { { label = "Default" } }
  for _, variant in ipairs(model.variants or {}) do
    if variant.id ~= "default" then
      entries[#entries + 1] = { label = variant.id, id = variant.id }
    end
  end
  if #entries == 1 then
    select()
  else
    ui.pick(target, "Reasoning variant — " .. model.name, entries, function(entry)
      select(entry.id)
    end)
  end
end

function M.models(target)
  local session = ui.current(target)
  local connection = ui.connection()
  local scope = location(target, session)
  local models = ui.catalog(connection, "list_models", scope)
  local deadline = vim.uv.now() + 1500
  while #models == 0 and vim.uv.now() < deadline do
    Promise.delay(100):await()
    models = ui.catalog(connection, "list_models", scope)
  end
  local entries = {}
  for _, model in ipairs(models) do
    if (model.type == nil or model.type == "chat") and model.enabled ~= false then
      local selected = session and session.model
      local current = selected and selected.providerID == model.providerID and selected.id == model.id
      entries[#entries + 1] = {
        model = model,
        label = ("%s — %s/%s%s"):format(model.name, model.providerID, model.id,
          current and (" • current (" .. (selected.variant or "default") .. ")") or ""),
      }
    end
  end
  ui.pick(target, "OpenCode models", entries, function(entry)
    local model = entry.model
    pick_variant(target, model, function(variant)
      ui.update_selection(target, session, "set_session_model", { providerID = model.providerID, id = model.id,
        variant = variant or "default" })
    end)
  end)
end

function M.agents(target)
  local session = ui.current(target)
  local names = ui.catalog(ui.connection(), "list_primary_agents", location(target, session))
  local entries = vim.tbl_map(function(name)
    return { label = session and name == session.agent and name .. " • current" or name, id = name }
  end, names)
  ui.pick(target, "OpenCode agents", entries, function(entry)
    ui.update_selection(target, session, "set_session_agent", entry.id)
  end)
end

function M.mcps(target, open_native)
  local connection = ui.connection()
  local session = ui.current(target)
  local scope = location(target, session)
  local servers = ui.catalog(connection, "list_mcp_servers", scope)
  local entries = {}
  local action = ui.action
  for _, name in ipairs(vim.fn.sort(vim.tbl_keys(servers))) do
    local server = servers[name]
    local label = ("%s — %s"):format(name, server.status)
    entries[#entries + 1] = action(label, function()
      local connected = server.status == "connected"
      local operation = connected and "disconnect_mcp" or "connect_mcp"
      local choices = {
        action(connected and "Disconnect" or "Connect", function()
          ui.call(connection, operation, vim.uri_encode(name, "rfc3986"), scope, require("opencode.util").apply_path_map)
          M.mcps(target, open_native)
        end),
        action("Open native MCP management / sign-in", function() open_native(target, session) end),
      }
      ui.menu(target, label, choices)
    end)
  end
  entries[#entries + 1] = action("Open native OpenCode for MCP setup or sign-in", function()
    open_native(target, session)
  end)
  ui.menu(target, "OpenCode MCP servers", entries)
end

local function for_session(target, expected, connection)
  local current = require("opencode.note").session(target)
  assert((current and current.id) == (expected and expected.id), "The note's session changed; reopen the picker")
  return current or ui.select(target, function()
    return ui.create(target, connection, {})
  end, true)
end

function M.commands(target)
  local connection, session = ui.connection(), ui.current(target)
  local commands = ui.catalog(connection, "list_commands", location(target, session))
  local entries = vim.tbl_map(function(command)
    return { label = "/" .. command.name .. " — " .. (command.description or ""), name = command.name }
  end, commands)
  ui.pick(target, "OpenCode project commands", entries, function(entry)
    ui.input({ prompt = "/" .. entry.name .. " arguments: " }, function(arguments)
      local selected = for_session(target, session, connection)
      if vim.api.nvim_get_current_win() == target.win then
        require("opencode.note").show(target)
      end
      ui.call(connection, "send_command", selected.id, selected.location, { command = entry.name, arguments = arguments })
    end)
  end)
end

function M.skills(target)
  local connection, session = ui.connection(), ui.current(target)
  local skills = ui.catalog(connection, "list_skills", location(target, session))
  local entries = vim.tbl_map(function(skill)
    return { label = skill.name .. " — " .. (skill.description or ""), id = skill.id }
  end, skills)
  ui.pick(target, "OpenCode skills", entries, function(entry)
    local selected = for_session(target, session, connection)
    ui.call(connection, "activate_skill", selected.id, entry.id)
    vim.notify("OpenCode: activated " .. entry.label:match("^(.-) — "))
  end)
end

return M
