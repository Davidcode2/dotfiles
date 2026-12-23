local note = require("config.work-note")

local function send()
  local prompt = note.prompt()
  if prompt:match("^%s*$") then
    vim.notify("Select text or put the cursor in a paragraph to send it.", vim.log.levels.INFO)
    return
  end
  local origin = note.origin()
  origin.prompt = prompt
  require("opencode.note").send(origin)
end

return {
  {
    name = "work-opencode.nvim",
    dir = vim.fn.stdpath("data") .. "/dotfiles-plugins/opencode.nvim",
    keys = {
      { "<leader>as", send, mode = { "n", "x" }, desc = "Send note text to OpenCode" },
      {
        "<leader>at",
        function()
          require("opencode.note").toggle(note.origin())
        end,
        desc = "Toggle OpenCode answer",
      },
      {
        "<leader>ax",
        function()
          require("opencode.note").cancel(note.origin())
        end,
        desc = "Interrupt OpenCode answer",
      },
    },
  },
}
