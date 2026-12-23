local function is_url(url)
  return type(url) == "string" and url:match("^https?://[^/?#]+") and not url:find("[%s%c]")
end

local function open_url(url)
  if not is_url(url) then
    vim.notify("Enter a full HTTP or HTTPS URL.", vim.log.levels.WARN)
    return
  end

  vim.fn.jobstart({ "work-browser", url }, {
    detach = true,
    on_exit = function(_, code)
      if code ~= 0 then
        vim.notify("work-browser exited with status " .. code, vim.log.levels.ERROR)
      end
    end,
  })
end

local function read_links()
  -- Runtime config, outside the managed Neovim directory:
  -- $XDG_CONFIG_HOME/work-launcher/links.json (or ~/.config/work-launcher/links.json)
  -- Example: { "Docs": "https://example.com/docs" }
  local config_home = vim.env.XDG_CONFIG_HOME
  if not config_home or config_home == "" then
    config_home = vim.uv.os_homedir() .. "/.config"
  end
  local path = config_home .. "/work-launcher/links.json"
  if vim.fn.filereadable(path) == 0 then
    return {}
  end

  local ok, links = pcall(function()
    return vim.json.decode(table.concat(vim.fn.readfile(path), "\n"))
  end)
  if ok and type(links) == "table" and not vim.islist(links) then
    return links
  end

  vim.notify("Expected a JSON object with named URLs in " .. path, vim.log.levels.WARN)
  return {}
end

local function launcher_entries()
  local links = read_links()
  local names = vim.tbl_keys(links)
  table.sort(names)
  local entries = {}
  for _, name in ipairs(names) do
    local url = links[name]
    if name:find("%S") and not name:find("%c") and is_url(url) then
      table.insert(entries, { name = name, url = url })
    else
      vim.notify("Skipping an invalid name or URL in work-launcher/links.json.", vim.log.levels.WARN)
    end
  end
  table.insert(entries, { name = "Open URL…" })
  return entries
end

local function select_link(prompt_bufnr)
  local entry = require("telescope.actions.state").get_selected_entry()
  if not entry then
    return
  end

  require("telescope.actions").close(prompt_bufnr)
  if entry.value.url then
    open_url(entry.value.url)
  else
    vim.ui.input({ prompt = "URL: " }, function(url)
      if url and url ~= "" then
        open_url(vim.trim(url))
      end
    end)
  end
end

local function pick_link()
  local picker = require("telescope.pickers").new({}, {
    prompt_title = "Work Launcher",
    finder = require("telescope.finders").new_table({
      results = launcher_entries(),
      entry_maker = function(entry)
        return { value = entry, display = entry.name, ordinal = entry.name }
      end,
    }),
    sorter = require("telescope.config").values.generic_sorter({}),
    attach_mappings = function(prompt_bufnr)
      require("telescope.actions").select_default:replace(function()
        select_link(prompt_bufnr)
      end)
      return true
    end,
  })
  picker:find()
end

if vim.fn.executable("work-browser") ~= 1 then
  return {}
end

return {
  "nvim-telescope/telescope.nvim",
  dependencies = { "nvim-lua/plenary.nvim" },
  opts = {},
  keys = { { "<leader>fw", pick_link, desc = "Work launcher" } },
  init = function()
    vim.api.nvim_create_user_command("WorkLauncher", function(command)
      if command.args == "" then
        pick_link()
      else
        open_url(command.args)
      end
    end, { nargs = "?", desc = "Open the work launcher or a URL in Chromium app mode" })
  end,
}
