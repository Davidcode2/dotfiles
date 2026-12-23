return {
  "work-mail",
  virtual = true,
  cmd = { "WorkMail", "WorkMailSearch" },
  keys = {
    { "<leader>mi", "<cmd>WorkMail<cr>", desc = "Mail inbox" },
    { "<leader>mf", "<cmd>WorkMailSearch<cr>", desc = "Search mail" },
    {
      "<leader>ms",
      function()
        require("config.work-mail").draft(require("config.work-note").prompt())
      end,
      mode = "x",
      desc = "Draft mail from selection",
    },
  },
  config = function()
    require("config.work-mail").setup()
  end,
}
