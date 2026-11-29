local M = {}
local target

local function report(message)
  vim.notify("Rex context: " .. message, vim.log.levels.ERROR)
end

local function rex(args, input, done)
  local started, err = pcall(
    vim.system,
    args,
    { stdin = input, text = true },
    vim.schedule_wrap(function(result)
      if result.code ~= 0 then
        report(
          vim.trim(result.stderr or "") ~= "" and vim.trim(result.stderr) or "Rex exited with code " .. result.code
        )
        return
      end
      done(result.stdout)
    end)
  )
  if not started then
    report(tostring(err))
  end
end

local function pick(done)
  rex({ "rex", "session", "inspect", "--json" }, nil, function(stdout)
    local ok, session = pcall(vim.json.decode, stdout)
    if not ok or type(session) ~= "table" or type(session.windows) ~= "table" then
      report("Could not read the Rex session layout")
      return
    end
    local panes = {}
    for _, window in ipairs(session.windows) do
      for _, layer in ipairs(window.layers) do
        for _, block in ipairs(layer.blocks) do
          if block.creator_name == "com.superlogical.terminal" and block.block_id ~= vim.env.REX_BLOCK then
            table.insert(panes, {
              id = block.block_id,
              label = ("%s / %s (%s)"):format(window.label, block.label, block.block_id:sub(-8)),
            })
          end
        end
      end
    end
    if #panes == 0 then
      report("Open a Rex terminal pane for the agent first")
      return
    end
    vim.ui.select(panes, {
      prompt = "Rex agent pane",
      format_item = function(pane)
        return pane.label
      end,
    }, function(pane)
      if pane then
        target = pane.id
        done(target)
      end
    end)
  end)
end

function M.target(id)
  local function confirm(block)
    vim.notify("Rex agent pane: " .. block)
  end
  if id == "" then
    pick(confirm)
  elseif id == vim.env.REX_BLOCK or not id:match("^block:[%w%-]+$") then
    report("Use the agent pane's full Rex block ID")
  else
    target = id
    confirm(target)
  end
end

function M.send(opts)
  local path = vim.api.nvim_buf_get_name(0)
  if path == "" or vim.bo.buftype ~= "" then
    report("Open a named file buffer to send context")
    return
  end

  local mode = vim.fn.mode()
  local first, last = opts.line1, opts.line2
  local lines
  if mode == "v" or mode == "V" or mode == "\22" then
    local anchor, cursor = vim.fn.getpos("v"), vim.fn.getpos(".")
    lines = vim.fn.getregion(anchor, cursor, { type = mode })
    first = math.min(anchor[2], cursor[2])
    last = first + #lines - 1
    vim.cmd.normal({ args = { "\27" }, bang = true })
  elseif opts.range > 0 then
    lines = vim.api.nvim_buf_get_lines(0, first - 1, last, true)
  end
  local location = path .. ":" .. first
  if last > first then
    location = location .. "-" .. last
  end
  local context = lines and location .. "\n" .. table.concat(lines, "\n") or location
  if context:find("\27", 1, true) then
    report("Context contains a terminal escape character")
    return
  end

  local function paste(block)
    -- Bracketed paste keeps embedded newlines inside the agent's prompt.
    local input = "\27[200~" .. context .. "\n\27[201~"
    rex({ "rex", "send", "-s", block, "-b", block }, input, function()
      vim.notify("Sent " .. location .. " to Rex pane " .. block:sub(-8))
    end)
  end
  if target then
    paste(target)
  else
    pick(paste)
  end
end

return M
