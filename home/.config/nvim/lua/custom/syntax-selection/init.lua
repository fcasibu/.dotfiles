local M = {}
local api = vim.api
local fn = vim.fn

local history = {}
local last_selection

local function selection()
	return {
		mode = fn.mode(),
		anchor = fn.getpos("v"),
		cursor = fn.getpos("."),
		window = api.nvim_get_current_win(),
		buffer = api.nvim_get_current_buf(),
		tick = api.nvim_buf_get_changedtick(0),
		style = vim.o.selection,
	}
end

local function before(first, second)
	if first[2] ~= second[2] then
		return first[2] < second[2]
	end
	if first[3] ~= second[3] then
		return first[3] < second[3]
	end
	return first[4] < second[4]
end

local function apply(target)
	if fn.mode() ~= "n" then
		vim.cmd.normal({ bang = true, args = { "\027" } })
	end
	if target.mode == "n" then
		fn.setpos(".", target.cursor)
		return
	end

	-- Set the later position in Visual mode so an exclusive end can sit past EOL.
	local backward = before(target.cursor, target.anchor)
	fn.setpos(".", backward and target.cursor or target.anchor)
	vim.cmd.normal({ bang = true, args = { target.mode } })
	fn.setpos(".", backward and target.anchor or target.cursor)
	if backward then
		vim.cmd.normal({ bang = true, args = { "o" } })
	end
end

local function after_character(line, col)
	if col >= #line then
		return #line
	end
	return fn.byteidx(line, fn.charidx(line, col) + 1)
end

local function selection_range(current)
	local first, last = current.cursor, current.cursor
	if current.mode ~= "n" then
		local region = fn.getregionpos(current.anchor, current.cursor, { type = current.mode, eol = true })
		first, last = region[1][1], region[#region][2]
	end
	local line = fn.getline(last[2])
	return { first[2] - 1, first[3] - 1, last[2] - 1, after_character(line, last[3] - 1) }
end

local function larger_range(current, range)
	local parser = vim.treesitter.get_parser(current.buffer)
	if not parser then
		return
	end
	parser:parse()

	local node = parser:named_node_for_range(range)
	while node do
		local start_row, start_col, end_row, end_col = node:range()
		-- End at the last selected character rather than on the trailing newline.
		while end_col == 0 and end_row > start_row do
			end_row = end_row - 1
			end_col = #fn.getline(end_row + 1)
		end
		local starts_earlier = start_row < range[1] or (start_row == range[1] and start_col < range[2])
		local ends_later = end_row > range[3] or (end_row == range[3] and end_col > range[4])
		local contains_end = ends_later or (end_row == range[3] and end_col == range[4])
		local nonempty = end_row > start_row or end_col > start_col
		if contains_end and nonempty and (starts_earlier or ends_later or current.mode == "n") then
			return start_row, start_col, end_row, end_col
		end
		node = node:parent()
	end
end

local function grow()
	local current = selection()
	if current.mode ~= "n" and current.mode ~= "v" and current.mode ~= "V" then
		return
	end
	local range = selection_range(current)
	local start_row, start_col, end_row, end_col = larger_range(current, range)
	if not start_row then
		return
	end

	-- Follow the edge that moves vertically, or horizontally on the same lines.
	local grows_before = start_row < range[1]
	local grows_after = end_row > range[3]
	if not grows_before and not grows_after then
		grows_before = start_col < range[2]
		grows_after = end_col > range[4]
	end
	local backward = grows_before
	if grows_before == grows_after then
		-- If both edges grow, keep the current active edge.
		backward = before(current.cursor, current.anchor)
	end

	if current.style ~= "exclusive" then
		local line = fn.getline(end_row + 1)
		end_col = fn.byteidx(line, fn.charidx(line, end_col - 1))
	end

	local first = { 0, start_row + 1, start_col + 1, 0 }
	local last = { 0, end_row + 1, end_col + 1, 0 }
	local steps = vim.deep_equal(current, last_selection) and history or {}
	apply({
		mode = "v",
		anchor = backward and last or first,
		cursor = backward and first or last,
	})
	steps[#steps + 1] = current
	history = steps
	last_selection = selection()
end

local function shrink()
	if not vim.deep_equal(selection(), last_selection) then
		return
	end
	local steps = history
	local previous = table.remove(steps)
	if previous then
		apply(previous)
		history = steps
		last_selection = selection()
	end
end

function M.setup()
	vim.keymap.set({ "n", "x" }, "<C-Space>", grow, { desc = "Grow syntax selection" })
	-- Terminals without extended keys send Ctrl-Space as NUL (Ctrl-@).
	vim.keymap.set({ "n", "x" }, "<C-@>", grow, { desc = "Grow syntax selection" })
	vim.keymap.set("x", "<BS>", shrink, { desc = "Shrink syntax selection" })
	api.nvim_create_autocmd("ModeChanged", {
		group = api.nvim_create_augroup("syntax_selection", { clear = true }),
		pattern = "[vV]:*",
		callback = function()
			history = {}
			last_selection = nil
		end,
	})
end

return M
