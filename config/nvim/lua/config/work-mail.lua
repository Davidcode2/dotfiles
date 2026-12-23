local M = {}
local api = vim.api
local headers = { from = "From", to = "To", cc = "Cc", bcc = "Bcc", subject = "Subject" }
local header_order = { "from", "to", "cc", "bcc", "subject" }

local function report(message, level)
  vim.notify(message, level or vim.log.levels.ERROR, { title = "Work mail" })
end

local function run(args, account, input, done)
  local command = { "himalaya" }
  if account ~= "" then
    table.insert(command, "--account=" .. account)
  end
  vim.list_extend(command, args)

  local stdout, stderr, stdin_failed = "", "", false
  local ok, job = pcall(vim.fn.jobstart, command, {
    stdin = input and "pipe" or "null",
    stdout_buffered = true,
    stderr_buffered = true,
    on_stdout = function(_, lines)
      stdout = table.concat(lines, "\n")
    end,
    on_stderr = function(_, lines)
      stderr = table.concat(lines, "\n")
    end,
    on_exit = function(_, code)
      if stdin_failed then
        done(nil, "Could not write the complete message to Himalaya stdin.")
      elseif code ~= 0 then
        local details = vim.trim(stderr ~= "" and stderr or stdout)
        done(nil, ("Himalaya exited with status %d.\n%s"):format(code, details))
      else
        done(stdout)
      end
    end,
  })
  if not ok or job <= 0 then
    done(nil, "Could not start Himalaya. Check that the Himalaya 2.2 CLI is on PATH.")
    return
  end
  if input then
    local sent, bytes = pcall(vim.fn.chansend, job, input)
    if not sent or bytes ~= #input then
      stdin_failed = true
      vim.fn.jobstop(job)
      return
    end
    local closed, status = pcall(vim.fn.chanclose, job, "stdin")
    if not closed or status ~= 1 then
      stdin_failed = true
      vim.fn.jobstop(job)
    end
  end
end

local function scratch(title, keep)
  local buf = api.nvim_create_buf(false, true)
  api.nvim_buf_set_name(buf, ("work-mail://%d/%s"):format(buf, title))
  vim.bo[buf].bufhidden = keep and "hide" or "wipe"
  vim.cmd("botright split")
  api.nvim_win_set_buf(0, buf)
  return buf
end

local function display(buf, lines)
  vim.bo[buf].modifiable = true
  api.nvim_buf_set_lines(buf, 0, -1, false, lines)
  vim.bo[buf].modifiable = false
end

local function read_message(account, mailbox, id)
  run({ "message", "read", "--mailbox=" .. mailbox, "--", id }, account, nil, function(output, err)
    if not output then
      return report(err)
    end
    local buf = scratch("message")
    display(buf, vim.split(output:gsub("\r\n", "\n"), "\n", { plain = true }))
    vim.keymap.set("n", "q", "<cmd>bdelete<cr>", { buffer = buf, desc = "Close message" })
  end)
end

local function envelope_line(envelope)
  local senders = vim.tbl_map(function(address)
    return type(address.name) == "string" and address.name ~= "" and address.name or address.email
  end, envelope.from or {})
  local date = type(envelope.date) == "string" and envelope.date:sub(1, 10) or ""
  local subject = envelope.subject ~= "" and envelope.subject or "(no subject)"
  return ("%s  %-10s  %s  |  %s"):format(envelope.id, date, table.concat(senders, ", "), subject):gsub("%c", " ")
end

local function search_mailbox(mailbox, search)
  vim.ui.input({ prompt = "Search " .. mailbox .. " (e.g. subject project): " }, function(query)
    if query and vim.trim(query) ~= "" then
      search(query)
    end
  end)
end

local function envelope_list(account, mailbox, query)
  local buf = scratch(query and "search" or "mailbox")
  local page, request, envelopes = 1, 0, {}
  local function load(target)
    request = request + 1
    local current = request
    local args = { "--json", "envelope", query and "search" or "list", "--mailbox=" .. mailbox, "--page=" .. target }
    if query then
      vim.list_extend(args, { "--", query })
    end
    envelopes = {}
    display(buf, { "Loading " .. mailbox .. "…" })
    run(args, account, nil, function(output, err)
      if not api.nvim_buf_is_valid(buf) or current ~= request then
        return
      end
      local ok, result = pcall(vim.json.decode, output or "")
      page = target
      local rows = ok and type(result) == "table" and result.envelopes
      local valid = type(rows) == "table" and vim.islist(rows)
      local lines = { ("%s · page %d%s"):format(mailbox, page, query and " · " .. query or "") }
      if valid then
        envelopes = rows
        vim.list_extend(lines, vim.tbl_map(envelope_line, envelopes))
        if #envelopes == 0 then
          lines[2] = "No messages."
        end
      else
        report(err or "Unexpected Himalaya envelope response.")
        lines[2] = "Could not load messages."
      end
      display(buf, lines)
    end)
  end

  local function map(key, action, description)
    vim.keymap.set("n", key, action, { buffer = buf, desc = description })
  end
  map("<cr>", function()
    local envelope = envelopes[api.nvim_win_get_cursor(0)[1] - 1]
    if envelope then
      read_message(account, mailbox, envelope.id)
    end
  end, "Read message")
  map("]p", function()
    load(page + 1)
  end, "Next mail page")
  map("[p", function()
    load(math.max(1, page - 1))
  end, "Previous mail page")
  map("/", function()
    search_mailbox(mailbox, function(filter)
      envelope_list(account, mailbox, filter)
    end)
  end, "Search this mailbox")
  map("q", "<cmd>bdelete<cr>", "Close mail list")
  load(1)
end

local function draft_fields(buf)
  local lines = api.nvim_buf_get_lines(buf, 0, -1, false)
  local separator = vim.fn.index(lines, "") + 1
  if separator == 0 then
    return nil, "Leave an empty line between the headers and body."
  end
  local fields = {}
  for index = 1, separator - 1 do
    local name, value = lines[index]:match("^([%a]+):[ \t]*(.-)[ \t]*$")
    name = name and name:lower() or ""
    if not headers[name] or fields[name] or value:find("%c") then
      return nil, ("Invalid or duplicate mail header on line %d."):format(index)
    end
    fields[name] = value
  end
  local body = table.concat(lines, "\n", separator + 1)
  if (fields.to or "") == "" or (fields.subject or "") == "" or not body:find("%S") or body:find("%z") then
    return nil, "Enter a To address, a subject, and a non-empty text body."
  end
  return fields, body
end

local function send_draft(buf, account)
  if not vim.bo[buf].modifiable then
    return
  end
  local fields, body = draft_fields(buf)
  if not fields then
    return report(body)
  end

  local args = { "--json", "message", "compose", "--send" }
  local review = { "Send this email via " .. (account ~= "" and account or "the default Himalaya account") .. "?" }
  for _, name in ipairs(header_order) do
    local value = fields[name]
    if value and value ~= "" then
      table.insert(args, "--" .. name .. "=" .. value)
      table.insert(review, headers[name] .. ": " .. value)
    end
  end
  if vim.fn.confirm(table.concat(review, "\n"), "&Send\n&Cancel", 2) ~= 1 then
    return
  end
  vim.bo[buf].modifiable = false
  run(args, account, body, function(output, err)
    local ok, result = pcall(vim.json.decode, output or "")
    if not (ok and type(result) == "table" and type(result.message) == "string") then
      if api.nvim_buf_is_valid(buf) then
        vim.bo[buf].modifiable = true
      end
      local message = err or "Unexpected Himalaya send response."
      return report(message .. "\nCheck whether delivery occurred before retrying.")
    end
    if api.nvim_buf_is_valid(buf) then
      api.nvim_buf_delete(buf, { force = true })
    end
    report(result.message, vim.log.levels.INFO)
  end)
end

function M.draft(text)
  if not text:find("%S") then
    return report("Select non-empty mail text.")
  end
  local account = vim.g.work_mail_account or ""
  local buf = scratch("draft", true)
  local lines = { "From:", "To:", "Cc:", "Bcc:", "Subject:", "" }
  vim.list_extend(lines, vim.split(text, "\n", { plain = true }))
  api.nvim_buf_set_lines(buf, 0, -1, false, lines)
  api.nvim_win_set_cursor(0, { 2, 0 })
  local send = function()
    send_draft(buf, account)
  end
  api.nvim_buf_create_user_command(buf, "WorkMailSend", send, { desc = "Review and send this mail draft" })
  vim.keymap.set("n", "<leader>ms", send, { buffer = buf, desc = "Review and send mail" })
  report("Edit To and Subject, then use <leader>ms or :WorkMailSend to review and send.", vim.log.levels.INFO)
end

function M.setup()
  local function open(mailbox, query)
    envelope_list(vim.g.work_mail_account or "", mailbox, query)
  end
  api.nvim_create_user_command("WorkMail", function(command)
    open(command.args ~= "" and command.args or "inbox")
  end, { nargs = "?", desc = "List mail in the inbox or given mailbox" })
  api.nvim_create_user_command("WorkMailSearch", function(command)
    if command.args ~= "" then
      return open("inbox", command.args)
    end
    search_mailbox("inbox", function(query)
      open("inbox", query)
    end)
  end, { nargs = "*", desc = "Search the inbox with a Himalaya query" })
end

return M
