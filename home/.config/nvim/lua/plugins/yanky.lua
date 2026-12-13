return {
	{
		"gbprod/yanky.nvim",
		dependencies = { "folke/snacks.nvim" },
		lazy = false,
		opts = {
			ring = { sync_with_numbered_registers = false },
			highlight = { timer = 250 },
		},
		keys = {
			{ "p", "<Plug>(YankyPutAfter)", mode = { "n", "x" }, desc = "Put after cursor" },
			{ "P", "<Plug>(YankyPutBefore)", mode = { "n", "x" }, desc = "Put before cursor" },
			{ "gp", "<Plug>(YankyGPutAfter)", mode = { "n", "x" }, desc = "Put after and move past text" },
			{ "gP", "<Plug>(YankyGPutBefore)", mode = { "n", "x" }, desc = "Put before and move past text" },
			{ "[y", "<Plug>(YankyPreviousEntry)", desc = "Cycle to older yank" },
			{ "]y", "<Plug>(YankyNextEntry)", desc = "Cycle to newer yank" },
			{
				"<leader>fy",
				function()
					Snacks.picker.yanky()
				end,
				desc = "Find yank history",
			},
		},
	},
}
