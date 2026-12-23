local ui = require("config.work-opencode")
local sessions = require("config.work-opencode-sessions")
local catalog = require("config.work-opencode-catalog")
local native = require("config.work-opencode-tui").open
local note = require("opencode.note")

local M = {}

local function with_session(target, fn)
  return function()
    local session = assert(ui.current(target), "Start or switch to a session first")
    fn(session)
  end
end

function M.open(origin)
  local target = vim.tbl_extend("force", origin, { win = vim.api.nvim_get_current_win() })
  local action = ui.action
  local entries = {
    action("Switch session in this directory", function() sessions.switch(target, false) end),
    action("Switch session across all directories", function() sessions.switch(target, true) end),
    action("New session in this directory", function() sessions.new(target) end),
    action("Switch model or reasoning variant", function() catalog.models(target) end),
    action("Switch agent", function() catalog.agents(target) end),
    action("MCP servers", function() catalog.mcps(target, native) end),
    action("Project commands", function() catalog.commands(target) end),
    action("Activate a skill", function() catalog.skills(target) end),
    action("Browse native OpenCode commands in Telescope", function()
      native(target, ui.current(target), true)
    end),
    action("Open native OpenCode (permissions, questions, providers, all menus)", function()
      native(target, ui.current(target))
    end),
  }
  local active = note.session(target)
  if active then
    table.insert(entries, 1, action("Fork session", with_session(target, function(session)
      sessions.fork(target, session)
    end)))
    vim.list_extend(entries, {
      action("Fork session before a prompt", with_session(target, function(session) sessions.fork_at(target, session) end)),
      action("Rename session", with_session(target, sessions.rename)),
      action("Compact session", with_session(target, function(session)
        ui.call(ui.connection(), "summarize_session", session.id)
      end)),
      action("Interrupt session", with_session(target, function(session)
        ui.call(ui.connection(), "interrupt", session.id)
      end)),
      action("Open native OpenCode home for this directory", function() native(target) end),
    })
  end
  ui.menu(target, active and active.title and "OpenCode — " .. active.title or "OpenCode", entries)
end

return M
