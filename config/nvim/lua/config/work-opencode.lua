local note = require("opencode.note")
local Promise = require("opencode.promise")
local util = require("opencode.util")

local M = {}

function M.action(label, run)
  return { label = label, run = run }
end

function M.run(fn)
  return Promise.async(fn)():catch(function(err)
    vim.notify("OpenCode: " .. (type(err) == "string" and err or vim.inspect(err)), vim.log.levels.ERROR)
  end)
end

function M.pick(target, title, entries, select)
  if vim.api.nvim_get_current_win() ~= target.win then
    return
  end
  if #entries == 0 then
    vim.notify("OpenCode: no " .. title:lower(), vim.log.levels.INFO)
    return
  end
  local actions = require("telescope.actions")
  require("telescope.pickers").new({}, {
    prompt_title = title,
    finder = require("telescope.finders").new_table({
      results = entries,
      entry_maker = function(entry)
        local label = entry.label:gsub("%s+", " ")
        return { value = entry, display = label, ordinal = label .. " " .. (entry.id or "") }
      end,
    }),
    sorter = require("telescope.config").values.generic_sorter({}),
    attach_mappings = function(buf)
      actions.select_default:replace(function()
        local entry = require("telescope.actions.state").get_selected_entry()
        actions.close(buf)
        if entry then
          M.run(function()
            select(entry.value)
          end)
        end
      end)
      return true
    end,
  }):find()
end

function M.menu(target, title, entries)
  M.pick(target, title, entries, function(entry)
    entry.run()
  end)
end

function M.input(opts, select)
  vim.ui.input(opts, function(value)
    if value ~= nil then
      M.run(function()
        select(value)
      end)
    end
  end)
end

function M.connection()
  local connection = require("opencode.server_job").ensure_server():await()
  assert(connection.protocol == "v2", "The OpenCode palette requires OpenCode v2")
  return connection
end

function M.call(connection, operation, ...)
  return connection.operations[operation](connection, ...):await()
end

function M.catalog(connection, operation, location)
  return M.call(connection, operation, location, util.apply_path_map, util.apply_reverse_path_map)
end

function M.current(target)
  local session = note.session(target)
  if session then
    return M.get_session(M.connection(), session.id)
  end
end

function M.get_session(connection, id)
  return M.call(connection, "get_session", id, nil, nil, util.apply_reverse_path_map)
end

function M.select(target, choose, reveal)
  local session = note.select(target, choose):await()
  if reveal and vim.api.nvim_get_current_win() == target.win then
    note.show(target)
  end
  return session
end

function M.create(target, connection, input)
  local created = M.call(connection, "create_session", { directory = target.directory },
    vim.tbl_extend("force", { agent = "plan" }, input),
    util.apply_path_map, util.apply_reverse_path_map)
  return M.get_session(connection, created.id)
end

function M.update_selection(target, expected, operation, value)
  local connection = M.connection()
  local current = note.session(target)
  assert((current and current.id) == (expected and expected.id), "The note's session changed; reopen the picker")
  if expected then
    M.call(connection, operation, expected.id, value)
    return
  end
  local field = operation == "set_session_model" and "model" or "agent"
  M.select(target, function()
    return M.create(target, connection, { [field] = value })
  end)
end

function M.pages(fetch)
  local entries, seen, cursor = {}, {}, nil
  repeat
    local page = fetch(cursor)
    vim.list_extend(entries, page.data)
    cursor = page.cursor.next
    if cursor then
      assert(not seen[cursor], "OpenCode returned a repeated page cursor")
      seen[cursor] = true
    end
  until not cursor
  return entries
end

return M
