return {
	{
		"nvim-mini/mini.animate",
		version = "*",
		event = "VeryLazy",
		opts = function()
			local animate = require("mini.animate")
			local subscroll = animate.gen_subscroll.equal()
			return {
				cursor = { enable = false },
				resize = { enable = false },
				open = { enable = false },
				close = { enable = false },
				scroll = {
					timing = animate.gen_timing.linear({ duration = 45, unit = "total" }),
					subscroll = function(lines)
						-- Animation moves the real cursor, which changes the selection.
						if vim.fn.mode():match("^[vV\22]") then
							return {}
						end
						return subscroll(lines)
					end,
				},
			}
		end,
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
