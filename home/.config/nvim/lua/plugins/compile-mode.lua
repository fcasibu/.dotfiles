return {
	event = "VeryLazy",
	"ej-shafran/compile-mode.nvim",
	version = "^5.0.0",
	-- you can just use the latest version:
	-- branch = "latest",
	-- or the most up-to-date updates:
	-- branch = "nightly",
	dependencies = {
		"nvim-lua/plenary.nvim",
		-- if you want to enable coloring of ANSI escape codes in
		-- compilation output, add:
		{ "m00qek/baleia.nvim", tag = "v1.3.0", submodules = false },
	},
	config = function()
		---@type CompileModeOpts
		vim.g.compile_mode = {
			-- to add ANSI escape code support, add:
			ansi_color = { kind = "render" },
			input_word_completion = true,
			default_command = "",
			recompile_no_fail = true,
			ask_about_save = false,
			ask_to_interrupt = false,

			error_regexp_table = {
				rustc = {
					regex = [[^\s*-->\s*\([^:]\+\):\(\d\+\):\(\d\+\)]],
					filename = 1,
					row = 2,
					col = 3,
				},
				ols = {
					regex = [[^\([^(]\+\)(\(\d\+\):\(\d\+\))]],
					filename = 1,
					row = 2,
					col = 3,
				},
			},

			-- to make `:Compile` replace special characters (e.g. `%`) in
			-- the command (and behave more like `:!`), add:
			bang_expansion = true,
		}

		local output_name = "*compilation*"
		local function panel_window()
			local win = vim.t.compile_output_win
			if win and vim.api.nvim_win_is_valid(win) then
				return win
			end
		end

		local function open_panel(bufnr, height)
			local win = panel_window()
			if win then
				if vim.api.nvim_win_get_buf(win) ~= bufnr then
					vim.api.nvim_win_set_buf(win, bufnr)
				end
				return
			end

			local rows = vim.o.lines - vim.o.cmdheight - (vim.o.laststatus == 3 and 1 or 0)
			vim.t.compile_output_win = vim.api.nvim_open_win(bufnr, false, {
				win = -1,
				split = "below",
				height = math.max(1, height or math.floor(rows / 3)),
			})
		end

		vim.keymap.set("n", "<leader>te", function()
			local win = panel_window()
			if win then
				vim.api.nvim_win_close(win, false)
				return
			end

			local bufnr = vim.fn.bufnr(output_name)
			if bufnr == -1 then
				bufnr = vim.fn.bufadd(output_name)
			end
			open_panel(bufnr)
		end, { desc = "Toggle compilation panel", silent = true })

		local commands = vim.api.nvim_get_commands({})
		for _, name in ipairs({ "Compile", "Recompile" }) do
			local original = commands[name]
			vim.api.nvim_create_user_command(name, function(opts)
				if not opts.smods.hide then
					local height = opts.count > 0 and opts.count or nil
					open_panel(vim.fn.bufadd(output_name), height)
					opts.smods.hide = true
				end
				original.callback(opts)
			end, {
				nargs = tonumber(original.nargs) or original.nargs,
				bang = original.bang,
				count = true,
				complete = original.complete,
			})
		end

		vim.keymap.set("n", "<leader>tr", "<CMD>Recompile<CR>", { noremap = true, silent = true })
		vim.keymap.set("n", "<leader>ti", require("compile-mode").interrupt, { desc = "Interrupt compilation" })

		vim.keymap.set("n", "<leader>tqf", "<CMD>QuickfixErrors<CR>", { noremap = true, silent = true })
	end,
}
