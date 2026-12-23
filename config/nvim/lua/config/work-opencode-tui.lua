local ui = require("config.work-opencode")
local Promise = require("opencode.promise")

local M = {}

local function request(socket, path, method)
  local result = Promise.system({
    "curl", "--silent", "--show-error", "--max-time", "2", "--noproxy", "*",
    "--unix-socket", socket, "-X", method, "http://localhost" .. path,
  }, { text = true }):await()
  if result.code ~= 0 then
    error("Could not reach OpenCode's TUI bridge: " .. vim.trim(result.stderr or ""), 0)
  end
  local response = vim.json.decode(result.stdout)
  assert(not response.error, response.error)
  return response
end

local function palette(socket, inspect)
  local target = { win = vim.api.nvim_get_current_win() }
  local snapshot = inspect or request(socket, "/commands", "GET")
  local entries = vim.tbl_map(function(command)
    local group = command.group and command.group .. ": " or ""
    local keys = #command.keys > 0 and "  [" .. table.concat(command.keys, ", ") .. "]" or ""
    return { label = group .. command.title .. keys, id = command.id }
  end, snapshot.commands)
  ui.pick(target, "OpenCode native commands", entries, function(entry)
    local path = "/dispatch?id=" .. vim.uri_encode(entry.id, "rfc3986")
      .. "&state=" .. vim.uri_encode(snapshot.state, "rfc3986")
    request(socket, path, "POST")
    if vim.api.nvim_get_current_win() == target.win then
      vim.cmd.startinsert()
    end
  end)
end

local function global_plugins()
  local config_home = vim.env.XDG_CONFIG_HOME or vim.fn.expand("~/.config")
  local directory = config_home .. "/opencode"
  local path = directory .. "/cli.json"
  if vim.fn.filereadable(path) == 0 then
    return {}
  end
  local plugins = vim.json.decode(table.concat(vim.fn.readfile(path), "\n")).plugins or {}
  return vim.tbl_map(function(entry)
    local name = type(entry) == "string" and entry or entry.package
    if name and (vim.startswith(name, "./") or vim.startswith(name, "../")) then
      name = vim.fs.normalize(directory .. "/" .. name)
      return type(entry) == "string" and name or vim.tbl_extend("force", entry, { package = name })
    end
    return entry
  end, plugins)
end

local function bridge_env()
  local config = vim.env.OPENCODE_CLI_CONFIG_CONTENT and vim.json.decode(vim.env.OPENCODE_CLI_CONFIG_CONTENT) or {}
  config.plugins = config.plugins or global_plugins()
  local package = vim.fn.stdpath("config") .. "/opencode-tui"
  if not vim.tbl_contains(config.plugins, package) then
    table.insert(config.plugins, package)
  end
  local temp = assert(vim.uv.fs_mkdtemp(vim.fn.tempname() .. "-XXXXXX"))
  return {
    OPENCODE_CLI_CONFIG_CONTENT = vim.json.encode(config),
    WORK_OPENCODE_TUI_SOCKET = temp .. "/palette.sock",
  }, function()
    vim.uv.fs_unlink(temp .. "/palette.sock")
    vim.uv.fs_rmdir(temp)
  end
end

local function after_start(socket, win, buf, session)
  local deadline = vim.uv.now() + 8000
  local function ready()
    if vim.api.nvim_get_current_win() ~= win or vim.api.nvim_get_current_buf() ~= buf then
      return
    end
    if vim.uv.now() >= deadline then
      vim.notify("OpenCode's Telescope bridge did not start. Use Ctrl+P in the terminal for native commands.",
        vim.log.levels.WARN)
    elseif vim.uv.fs_stat(socket) then
      ui.run(function()
        local snapshot = request(socket, "/commands", "GET")
        if session and snapshot.sessionID ~= session.id then
          vim.defer_fn(ready, 100)
        elseif vim.api.nvim_get_current_win() == win and vim.api.nvim_get_current_buf() == buf then
          palette(socket, snapshot)
        end
      end)
    else
      vim.defer_fn(ready, 100)
    end
  end
  ready()
end

function M.open(target, session, show_palette)
  if vim.api.nvim_get_current_win() ~= target.win then
    return
  end
  local directory = session and session.location.directory or target.directory
  local args = { require("opencode.config").opencode_executable, directory }
  if session then
    vim.list_extend(args, { "--session", session.id })
  end
  local env, cleanup
  if show_palette then
    env, cleanup = bridge_env()
  end
  vim.cmd.tabnew()
  local buf = vim.api.nvim_get_current_buf()
  vim.bo[buf].bufhidden = "wipe"
  local id = vim.fn.jobstart(args, {
    term = true,
    env = env,
    cwd = directory,
    on_exit = function(_, code)
      vim.schedule(function()
        if cleanup then
          cleanup()
        end
        if code == 0 and vim.api.nvim_buf_is_valid(buf) then
          vim.api.nvim_buf_delete(buf, { force = true })
        end
      end)
    end,
  })
  if id <= 0 then
    if cleanup then
      cleanup()
    end
    vim.api.nvim_buf_delete(buf, { force = true })
    error("Could not start the native OpenCode TUI", 0)
  end
  if show_palette then
    local socket = env.WORK_OPENCODE_TUI_SOCKET
    vim.keymap.set("n", "<leader>aa", function()
      ui.run(function() palette(socket) end)
    end, { buffer = buf, desc = "OpenCode native command palette" })
    after_start(socket, vim.api.nvim_get_current_win(), buf, session)
  end
  vim.cmd.startinsert()
end

return M
