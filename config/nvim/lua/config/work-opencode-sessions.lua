local ui = require("config.work-opencode")
local util = require("opencode.util")

local M = {}

function M.new(target)
  ui.select(target, function()
    return ui.create(target, ui.connection(), {})
  end, true)
end

function M.switch(target, all)
  local connection = ui.connection()
  local location = { directory = target.directory }
  local sessions
  if all then
    sessions = ui.call(connection, "list_sessions_global", util.apply_reverse_path_map)
  else
    sessions = ui.catalog(connection, "list_sessions_project", location)
  end
  local active = require("opencode.note").session(target)
  local entries = vim.tbl_map(function(session)
    local marker = active and active.id == session.id and " • current" or ""
    local archived = session.time.archived and " • archived" or ""
    return {
      label = ("%s%s%s — %s"):format(session.title, marker, archived, session.location.directory),
      id = session.id,
    }
  end, sessions)
  ui.pick(target, all and "All OpenCode sessions" or "OpenCode sessions in this directory", entries, function(entry)
    ui.select(target, function()
      return ui.get_session(connection, entry.id)
    end, true)
  end)
end

function M.fork(target, session, before)
  ui.select(target, function()
    local connection = ui.connection()
    local fork = ui.call(connection, "fork_session", session.id, session.location,
      { messageID = before }, nil, util.apply_reverse_path_map)
    return ui.get_session(connection, fork.id)
  end, true)
end

function M.fork_at(target, session)
  local connection = ui.connection()
  local messages = ui.pages(function(cursor)
    return ui.call(connection, "list_messages", session.id, cursor, 100, util.apply_reverse_path_map)
  end)
  local entries = {}
  for _, message in ipairs(messages) do
    if message.type == "user" then
      entries[#entries + 1] = {
        label = ("Before: %s"):format(vim.fn.strcharpart(vim.trim(message.text), 0, 150)),
        id = message.id,
      }
    end
  end
  ui.pick(target, "Fork before a prompt", entries, function(entry)
    M.fork(target, session, entry.id)
  end)
end

function M.rename(session)
  ui.input({ prompt = "Session title: ", default = session.title }, function(title)
    if title:match("%S") then
      ui.call(ui.connection(), "rename_session", session.id, session.location, vim.trim(title))
    end
  end)
end

return M
