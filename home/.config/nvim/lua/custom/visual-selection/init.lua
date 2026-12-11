local M = {}
local api = vim.api
local namespace = api.nvim_create_namespace("visual-selection")
local selection_modes = { v = true, V = true, ["\22"] = true, s = true, S = true, ["\19"] = true }

local function uses_ghostty()
	if vim.env.TMUX and vim.env.TMUX_PANE then
		if vim.fn.executable("tmux") == 0 then
			return false
		end
		local client = vim.system({ "tmux", "display-message", "-p", "-t", vim.env.TMUX_PANE, "#{client_termname}" },
			{ text = true }):wait(50)
		return client.code == 0 and vim.trim(client.stdout) == "xterm-ghostty"
	end
	return vim.env.TERM_PROGRAM == "ghostty" or vim.env.TERM == "xterm-ghostty"
end

local function draw_mark(buf, pos, group)
	local row, col = pos[2] - 1, pos[3] - 1
	local slice_size = 32
	local text = api.nvim_buf_get_text(buf, row, col, row, col + slice_size, {})[1]
	local character = vim.fn.strcharpart(text, 0, 1, true)
	if #text == slice_size and #text - #character < 4 then
		-- The slice might end inside this character or a following combining mark.
		local line = api.nvim_buf_get_lines(buf, row, row + 1, false)[1]
		character = vim.fn.strcharpart(line:sub(col + 1), 0, 1, true)
	end
	local mark = { ephemeral = true }
	if character == "" then
		mark.virt_text = { { string.rep(" ", pos[4]) }, { " ", group } }
		mark.virt_text_pos = "overlay"
		mark.hl_mode = "combine"
	else
		mark.end_col = col + #character
		mark.hl_group = group
	end
	api.nvim_buf_set_extmark(buf, namespace, row, col, mark)
end

function M.setup()
	local ghostty = uses_ghostty()
	if ghostty then
		-- The shader uses the block cursor's height to locate the terminal rows.
		vim.opt.guicursor:append("v-ve:block")
	end

	api.nvim_set_decoration_provider(namespace, {
		on_win = function(_, win, buf, top, bottom)
			if win ~= api.nvim_get_current_win() then
				return false
			end
			local mode = api.nvim_get_mode().mode
			if not selection_modes[mode] then
				return false
			end

			local anchor = vim.fn.getpos("v")
			local anchor_line = anchor[2]
			local anchor_row = anchor_line - 1
			local anchor_visible = anchor_row >= top and anchor_row <= bottom
			if not ghostty then
				if anchor_visible then
					draw_mark(buf, anchor, "VisualAnchor")
				end
				return
			end

			local cursor = vim.fn.getpos(".")
			local same_line = cursor[2] == anchor_line
			local same_column = cursor[3] == anchor[3]
			local backward
			if same_line then
				backward = cursor[3] < anchor[3] or (same_column and cursor[4] < anchor[4])
			elseif mode == "\22" or mode == "\19" then
				backward = vim.fn.virtcol(".") < vim.fn.virtcol({ anchor_line, anchor[3], anchor[4] })
			else
				backward = cursor[2] < anchor_line
			end

			local same_cell = same_line and same_column and cursor[4] == anchor[4]
			if anchor_visible and not same_cell then
				draw_mark(buf, anchor, backward and "VisualRight" or "VisualLeft")
			end
			draw_mark(buf, cursor, (backward or same_cell) and "VisualLeft" or "VisualRight")
		end,
	})
end

return M
