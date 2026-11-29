local context = require("rex-context")

vim.api.nvim_create_user_command("RexContextTarget", function(opts)
  context.target(opts.args)
end, { nargs = "?", desc = "Pick a Rex terminal pane or specify its full block ID" })

vim.api.nvim_create_user_command("RexContextSend", context.send, {
  range = true,
  desc = "Paste the current location, visual selection, or line range into the Rex agent pane",
})
