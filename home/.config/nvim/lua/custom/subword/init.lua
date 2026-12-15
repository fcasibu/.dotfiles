local M = {}

local keyword = vim.regex([[\k]])
local space = vim.regex([=[[[:space:]]]=])
local upper = vim.regex([=[[[:upper:]]]=])
local lower = vim.regex([=[[[:lower:]]]=])

local function kind(char)
	if char == "_" or space:match_str(char) then
		return "gap"
	elseif not keyword:match_str(char) then
		return "punctuation"
	elseif char:match("^[0-9]") then
		return "digit"
	elseif upper:match_str(char) then
		return "upper"
	elseif lower:match_str(char) then
		return "lower"
	end
	return "word"
end

local function starts_segment(previous, current, next_kind)
	return previous == "gap"
		or (previous == "punctuation") ~= (current == "punctuation")
		or (previous == "digit") ~= (current == "digit")
		or (current == "upper" and (previous == "lower" or (previous == "upper" and next_kind == "lower")))
end

local function line_stops(line, at_end)
	-- Vim's split keeps combining marks attached to the preceding character.
	local chars = vim.fn.split(line, [[\zs]])
	local kinds = {}
	for i, char in ipairs(chars) do
		kinds[i] = kind(char)
	end

	local stops = {}
	local col, last_col = 0, 0
	local previous = "gap"
	for i, char in ipairs(chars) do
		local current = kinds[i]
		if current == "gap" or starts_segment(previous, current, kinds[i + 1]) then
			if at_end and previous ~= "gap" then
				stops[#stops + 1] = last_col
			elseif not at_end and current ~= "gap" then
				stops[#stops + 1] = col
			end
		end
		previous = current
		last_col = col
		col = col + #char
	end
	if at_end and previous ~= "gap" then
		stops[#stops + 1] = last_col
	end
	return stops
end

local function delete_previous_subword()
	local _, col = unpack(vim.api.nvim_win_get_cursor(0))
	local text = vim.api.nvim_get_current_line()
	local stops = line_stops(text, false)
	for i = #stops, 1, -1 do
		local stop = stops[i]
		if stop < col then
			local count = vim.fn.strchars(text:sub(stop + 1, col), not vim.o.delcombine)
			return ("<BS>"):rep(count)
		end
	end
	-- Keep the native behavior at line boundaries and in leading whitespace.
	return "<C-w>"
end

local function destination(direction, at_end)
	local row, col = unpack(vim.api.nvim_win_get_cursor(0))
	local remaining = vim.v.count1
	local last_row = direction == 1 and vim.api.nvim_buf_line_count(0) or 1

	for line = row, last_row, direction do
		local text = vim.api.nvim_buf_get_lines(0, line - 1, line, true)[1]
		local stops = line_stops(text, at_end)
		local first, last = 1, #stops
		if direction == -1 then
			first, last = last, first
		end
		for i = first, last, direction do
			local stop = stops[i]
			if line ~= row or (stop - col) * direction > 0 then
				remaining = remaining - 1
				if remaining == 0 then
					return { line, stop }
				end
			end
		end
	end
end

local motions = {
	w = { 1, false, "Next subword start" },
	b = { -1, false, "Previous subword start" },
	e = { 1, true, "Next subword end" },
}

function M.motion(key)
	local direction, at_end = unpack(motions[key])
	local target = destination(direction, at_end)
	local operator_pending = vim.fn.mode(1):sub(1, 2) == "no"
	if target then
		vim.api.nvim_win_set_cursor(0, target)
		if not operator_pending and vim.fn.foldclosed(target[1]) ~= -1 then
			vim.cmd.foldopen({ range = { target[1] }, bang = true })
		end
	elseif operator_pending then
		-- Dot repeat reruns the command without the expression mapping below.
		-- Abort the pending operator if the repeated motion cannot finish.
		vim.api.nvim_echo({ { "No further subword stop" } }, false, { err = true })
	end
end

function M.setup()
	vim.keymap.set("i", "<C-w>", function()
		-- Read the buffer after preceding typed keys have been inserted.
		vim.api.nvim_feedkeys(vim.keycode(delete_previous_subword()), "in", false)
	end, { desc = "Delete previous subword" })

	for key, motion in pairs(motions) do
		local direction, at_end, desc = unpack(motion)
		vim.keymap.set({ "n", "x" }, key, function()
			M.motion(key)
		end, { desc = desc })
		vim.keymap.set("o", key, function()
			if not destination(direction, at_end) then
				return "<Esc>"
			end
			-- <Cmd> is exclusive. Force inclusivity for an unmodified end motion.
			local force = at_end and vim.fn.mode(1) == "no" and "v" or ""
			return force .. ("<Cmd>lua require('custom.subword').motion(%q)<CR>"):format(key)
		end, { expr = true, desc = desc })
	end
end

return M
