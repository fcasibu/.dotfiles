local M = {}
local api = vim.api
local terminal_buf
local terminal_win

local function terminal_visible()
	return terminal_win and api.nvim_win_is_valid(terminal_win) and api.nvim_win_get_buf(terminal_win) == terminal_buf
end

local function terminal_geometry()
	local gap = 1
	local width = math.max(1, math.floor(vim.o.columns * 0.45))
	return {
		relative = "editor",
		row = gap,
		col = vim.o.columns - width - 2,
		width = width,
		height = math.max(1, vim.o.lines - vim.o.cmdheight - 2 - 2 * gap),
	}
end

local function toggle_terminal()
	if terminal_visible() then
		api.nvim_win_close(terminal_win, true)
		terminal_win = nil
		return
	end

	local new_terminal = not terminal_buf or not api.nvim_buf_is_valid(terminal_buf)
	if new_terminal then
		terminal_buf = api.nvim_create_buf(false, false)
	end

	local config = terminal_geometry()
	config.border = "rounded"
	config.style = "minimal"
	terminal_win = api.nvim_open_win(terminal_buf, true, config)

	if new_terminal then
		vim.cmd.terminal()
		terminal_buf = api.nvim_get_current_buf()
		vim.bo[terminal_buf].bufhidden = "hide"
		vim.keymap.set("t", "<C-t>", toggle_terminal, { buf = terminal_buf, desc = "Toggle floating terminal" })
	end
	vim.cmd.startinsert()
end

function M.setup()
	vim.keymap.set("n", "<C-t>", toggle_terminal, { desc = "Toggle floating terminal" })

	api.nvim_create_autocmd("VimResized", {
		callback = function()
			if terminal_visible() then
				api.nvim_win_set_config(terminal_win, terminal_geometry())
			end
		end,
	})
end

return M
