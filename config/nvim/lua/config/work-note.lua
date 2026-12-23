local M = {}

function M.origin()
  local buf = vim.api.nvim_get_current_buf()
  local path = vim.api.nvim_buf_get_name(buf)
  local directory = vim.fn.getcwd()
  if path ~= "" and vim.bo[buf].buftype == "" then
    path = vim.uv.fs_realpath(path) or vim.fs.normalize(path)
    local root = vim.fs.root(path, ".git") or vim.fs.dirname(path)
    return { key = path, directory = vim.fn.isdirectory(root) == 1 and root or directory }
  end
  local instance = vim.v.servername ~= "" and vim.v.servername or tostring(vim.fn.getpid())
  return { key = ("buffer:%s:%d"):format(instance, buf), directory = directory }
end

local function paragraph()
  local lines = vim.api.nvim_buf_get_lines(0, 0, -1, false)
  local first = vim.api.nvim_win_get_cursor(0)[1]
  local last = first
  if not lines[first] or lines[first]:match("^%s*$") then
    return ""
  end
  while first > 1 and not lines[first - 1]:match("^%s*$") do
    first = first - 1
  end
  while last < #lines and not lines[last + 1]:match("^%s*$") do
    last = last + 1
  end
  return table.concat(lines, "\n", first, last)
end

function M.prompt()
  local mode = vim.fn.mode()
  if mode ~= "v" and mode ~= "V" and mode ~= "\22" then
    return paragraph()
  end
  local text = table.concat(vim.fn.getregion(vim.fn.getpos("v"), vim.fn.getpos("."), { type = mode }), "\n")
  vim.cmd.normal({ args = { vim.keycode("<Esc>") }, bang = true })
  return text
end

return M
