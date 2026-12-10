return {
	{
		"nvim-mini/mini.animate",
		version = "*",
		event = "VeryLazy",
		opts = function()
			local animate = require("mini.animate")
			return {
				cursor = { enable = false },
				resize = { enable = false },
				open = { enable = false },
				close = { enable = false },
				scroll = {
					timing = animate.gen_timing.linear({ duration = 45, unit = "total" }),
					subscroll = animate.gen_subscroll.equal({
						max_output_steps = 3,
						predicate = function(lines)
							return lines >= 8
						end,
					}),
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
