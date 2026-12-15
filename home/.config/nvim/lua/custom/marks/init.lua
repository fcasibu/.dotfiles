local M = {}
local api = vim.api
local ns = api.nvim_create_namespace("bookmarks")
local eof_ns = api.nvim_create_namespace("bookmarks.eof")
local attached = {}

local function bookmark_row(buf, row)
	return math.min(row, api.nvim_buf_line_count(buf) - 1)
end

local function update_last_line(buf)
	local eof = api.nvim_buf_line_count(buf)
	if #api.nvim_buf_get_extmarks(buf, ns, { eof, 0 }, -1, { limit = 1 }) == 0 then
		api.nvim_buf_del_extmark(buf, eof_ns, 1)
	elseif api.nvim_buf_get_extmark_by_id(buf, eof_ns, 1, {})[1] ~= eof - 1 then
		-- Highlight the last line without moving the anchor that undo restores.
		api.nvim_buf_set_extmark(buf, eof_ns, eof - 1, 0, { id = 1, line_hl_group = "BookmarkLine" })
	end
end

local function watch_edits(buf)
	if attached[buf] then
		return
	end

	local refresh = vim.schedule_wrap(function()
		if api.nvim_buf_is_loaded(buf) then
			update_last_line(buf)
		end
	end)
	attached[buf] = api.nvim_buf_attach(buf, false, {
		on_lines = function(_, _, _, _, _, last)
			if last == api.nvim_buf_line_count(buf) then
				refresh()
			end
		end,
		on_reload = refresh,
		on_detach = function()
			attached[buf] = nil
		end,
	})
end

local function delete_line_marks()
	local buf = api.nvim_get_current_buf()
	local line = api.nvim_win_get_cursor(0)[1]

	for _, extmark in ipairs(api.nvim_buf_get_extmarks(buf, ns, 0, -1, {})) do
		local id, row = unpack(extmark)
		if bookmark_row(buf, row) + 1 == line then
			api.nvim_buf_del_extmark(buf, ns, id)
			api.nvim_buf_del_mark(buf, string.char(96 + id))
		end
	end
	update_last_line(buf)

	local marks = vim.list_extend(vim.fn.getmarklist(buf), vim.fn.getmarklist())
	for _, mark in ipairs(marks) do
		if mark.pos[1] == buf and mark.pos[2] == line and mark.mark:match("^'[a-zA-Z]$") then
			vim.cmd.delmarks(mark.mark:sub(2))
		end
	end
end

function M.setup()
	vim.keymap.set("n", "<leader>j", "'", { desc = "Jump to named mark" })
	vim.keymap.set("n", "<leader>dm", delete_line_marks, { desc = "Delete marks on current line" })

	for id = 1, 26 do
		local mark = string.char(96 + id)

		vim.keymap.set({ "n", "x" }, "m" .. mark, function()
			local buf = api.nvim_get_current_buf()
			local row, col = unpack(api.nvim_win_get_cursor(0))
			api.nvim_buf_set_mark(buf, mark, row, col, {})
			api.nvim_buf_set_extmark(buf, ns, row - 1, col, {
				id = id,
				invalidate = false,
				line_hl_group = "BookmarkLine",
			})
			watch_edits(buf)
			update_last_line(buf)
		end, { desc = "Set bookmark " .. mark })

		local function jump(motion)
			return function()
				local pos = api.nvim_buf_get_extmark_by_id(0, ns, id, {})
				if #pos > 0 then
					-- Use the native motion for the jumplist, operators, and exact jumps.
					api.nvim_buf_set_mark(0, mark, bookmark_row(0, pos[1]) + 1, pos[2], {})
				end
				return motion .. mark
			end
		end

		vim.keymap.set("n", "<leader>j" .. mark, jump("'"), { expr = true, desc = "Jump to mark " .. mark })
		vim.keymap.set({ "n", "x", "o" }, "'" .. mark, jump("'"), { expr = true })
		vim.keymap.set({ "n", "x", "o" }, "`" .. mark, jump("`"), { expr = true })
	end
end

return M
