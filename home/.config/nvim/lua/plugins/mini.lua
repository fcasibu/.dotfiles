return {
	{
		"nvim-mini/mini.animate",
		version = "*",
		event = "VeryLazy",
		opts = {
			cursor = { enable = false },
			resize = { enable = false },
			open = { enable = false },
			close = { enable = false },
			scroll = {
				timing = function(step)
					return step == 1 and 18 or 16
				end,
				subscroll = function(lines)
					-- Animation moves the real cursor, which changes the selection.
					if lines < 2 or vim.fn.mode():match("^[vV\22]") then
						return {}
					end
					local remaining = math.min(math.floor(lines * 0.35), vim.api.nvim_win_get_height(0))
					local steps = { lines - remaining }
					while remaining > 0 do
						local step = math.ceil(remaining / 4)
						steps[#steps + 1] = step
						remaining = remaining - step
					end
					return steps
				end,
			},
		},
	},
	{
		"echasnovski/mini.comment",
		version = "*",
		event = "VeryLazy",
		opts = {},
	},
	{
		"echasnovski/mini.surround",
		version = "*",
		event = "VeryLazy",
		opts = {},
	},
	{
		"nvim-mini/mini.pick",
		version = "*",
		event = "VeryLazy",
		opts = {},
	},
}
