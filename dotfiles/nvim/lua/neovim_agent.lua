local M = {}

local agent_running = false
local agent_session
local function ask(args)
  if agent_running then
    vim.notify("Codex is already answering a question.", vim.log.levels.WARN)
    return
  end
  if args.bang and not agent_session then
    vim.notify("Ask a question with :agent first.", vim.log.levels.WARN)
    return
  end
  if vim.fn.executable("codex") == 0 then
    vim.notify("Codex CLI is missing from Neovim's PATH.", vim.log.levels.ERROR)
    return
  end

  local config_path = vim.env.MYVIMRC or (vim.fn.stdpath("config") .. "/init.lua")
  local prompt = ([[
Answer a question about using Neovim. Prefer commands and mappings from the
config files at the start of this conversation. Use Neovim defaults otherwise.
Give the exact command or keys first, with a brief clarification if needed.
Use one to three sentences of plain text for Neovim's command area.
Answer directly from the supplied context and your knowledge without tools.

Current filetype: %s
Current buffer type: %s
Windows in the current tab: %d

Question: %s
]]):format(vim.bo.filetype, vim.bo.buftype, vim.fn.winnr("$"), args.args)

  local command = { "codex", "exec" }
  if args.bang then
    table.insert(command, "resume")
  else
    local context = {}
    local module_path = vim.api.nvim_get_runtime_file("lua/neovim_agent.lua", false)[1]
    for _, path in ipairs({ config_path, module_path }) do
      local ok, lines = pcall(vim.fn.readfile, path)
      if not ok then
        vim.notify("Could not read " .. path, vim.log.levels.ERROR)
        return
      end
      table.insert(context, vim.fn.fnamemodify(path, ":t") .. ":\n" .. table.concat(lines, "\n"))
    end
    prompt = table.concat(context, "\n\n") .. "\n\n" .. prompt
  end
  vim.list_extend(command, {
    "--json", "--ignore-user-config", "--skip-git-repo-check", "-m", "gpt-6-luna",
    "--enable", "fast_mode",
    "-c", 'sandbox_mode="read-only"', "-c", 'approval_policy="never"',
    "-c", 'model_reasoning_effort="low"', "-c", 'service_tier="fast"',
  })
  if args.bang then
    table.insert(command, agent_session)
  end
  table.insert(command, "-")

  local question = { args.args, "Question" }
  local spinner
  local started, err = pcall(vim.system, command, {
    cwd = vim.fn.fnamemodify(config_path, ":p:h"),
    stdin = prompt,
    text = true,
    timeout = 90000,
  }, vim.schedule_wrap(function(result)
    agent_running = false
    spinner:close()
    local answer, session, failure
    for line in (result.stdout or ""):gmatch("[^\n]+") do
      local ok, event = pcall(vim.json.decode, line)
      if ok and type(event) == "table" then
        if event.type == "thread.started" then
          session = event.thread_id
        elseif event.type == "item.completed" and event.item.type == "agent_message" then
          answer = vim.trim(event.item.text)
        elseif event.type == "turn.failed" then
          failure = event.error.message
        end
      end
    end
    if result.code == 0 and answer and answer ~= "" then
      agent_session = session
      vim.api.nvim_echo({
        question,
        { "\n:", "Delimiter" },
        { " " .. answer:gsub("\n([^\n])", "\n    %1") .. "\n" },
      }, true, {})
      return
    end

    vim.api.nvim_echo({ question }, true, {})
    if result.code ~= 0 then
      local stderr = vim.trim(result.stderr or "")
      local detail = failure or stderr:match("ERROR: ([^\n]+)") or stderr:match("[^\n]+$")
      vim.notify("Codex failed. " .. (detail or ("Exit code " .. result.code)), vim.log.levels.ERROR)
    else
      vim.notify("Codex returned an empty answer.", vim.log.levels.WARN)
    end
  end))
  if started then
    agent_running = true
    local frames = { "⠋", "⠙", "⠹", "⠸", "⠼", "⠴", "⠦", "⠧", "⠇", "⠏" }
    local frame = 1
    spinner = vim.uv.new_timer()
    spinner:start(0, 100, vim.schedule_wrap(function()
      if spinner:is_closing() or vim.api.nvim_get_mode().mode ~= "n" then
        return
      end
      local label = vim.fn.strdisplaywidth(args.args) + 3 < vim.o.columns
        and question or { "Codex", "Question" }
      vim.api.nvim_echo({ { frames[frame] .. " ", "Comment" }, label }, false, {})
      frame = frame % #frames + 1
    end))
  else
    vim.notify("Could not start Codex. " .. tostring(err), vim.log.levels.ERROR)
  end
end

function M.setup()
  vim.api.nvim_create_user_command("Agent", ask, {
    nargs = "+",
    bang = true,
    desc = "Ask Codex about Neovim (use ! to follow up)",
  })
  vim.keymap.set("n", "<leader>af", ":Agent! ", { desc = "Ask Codex a follow-up" })

  -- User commands start with a capital letter. Also accept :agent when typed.
  vim.cmd([[
    cnoreabbrev <expr> agent getcmdtype() ==# ':' && getcmdline() ==# 'agent' ? 'Agent' : 'agent'
  ]])
end

return M
