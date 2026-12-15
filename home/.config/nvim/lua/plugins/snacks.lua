local ignored_search_dirs = {
	"node_modules",
	".turbo",
	"turbo",
	"build",
	"dist",
	"target",
	"out",
	"coverage",
	".next",
	".nuxt",
	".svelte-kit",
	".cache",
}

local function recursive_files(_, ctx)
	local cmd = vim.fn.executable("fd") == 1 and "fd" or "fdfind"
	local args
	if vim.fn.executable(cmd) == 1 then
		args = { "--type", "file", "--hidden", "--no-ignore", "--exclude", ".git", "--color", "never", "--print0" }
		for _, name in ipairs(ignored_search_dirs) do
			vim.list_extend(args, { "--exclude", name .. "/" })
		end
	else
		cmd = "find"
		args = { ".", "-mindepth", "1", "-name", ".git", "-prune", "-o", "-type", "d", "(" }
		for _, name in ipairs(ignored_search_dirs) do
			vim.list_extend(args, { "-name", name, "-o" })
		end
		table.remove(args)
		vim.list_extend(args, { ")", "-prune", "-o", "-type", "f", "-print0" })
	end

	return require("snacks.picker.source.proc").proc({
		cmd = cmd,
		args = args,
		cwd = ctx.filter.cwd,
		sep = "\0",
		transform = function(item)
			item.file = item.text:gsub("^%./", "")
			item.text = item.file
			item.cwd = ctx.filter.cwd
		end,
	}, ctx)
end

local function find_files(dir)
	if not dir then
		if vim.bo.filetype == "oil" then
			dir = require("oil").get_current_dir()
		elseif vim.bo.buftype == "" then
			dir = vim.fs.dirname(vim.api.nvim_buf_get_name(0))
		end
		dir = dir and dir ~= "" and dir or vim.fn.getcwd()
		dir = vim.fs.root(dir, ".git") or dir
	end

	Snacks.picker.files({
		cwd = dir,
		finder = recursive_files,
		supports_live = false,
		matcher = { fuzzy = false, smartcase = false, sort_empty = true },
		sort = { fields = { "text" } },
		main = { current = true },
		jump = { reuse_win = false },
		win = {
			input = {
				keys = {
					["<Esc>"] = { "cancel", mode = { "n", "i" } },
					["<a-f>"] = false,
					["<a-h>"] = false,
					["<a-i>"] = false,
				},
			},
			list = {
				keys = {
					["<a-f>"] = false,
					["<a-h>"] = false,
					["<a-i>"] = false,
				},
			},
		},
	})
end

return {
	{
		"folke/snacks.nvim",
		lazy = false,
		keys = {
			{ "<C-/>", find_files, desc = "Find files recursively" },
			-- Some terminals report Ctrl-/ as Ctrl-_.
			{ "<C-_>", find_files, desc = "Find files recursively" },
			{
				"<leader>fg",
				function()
					Snacks.picker.grep({ hidden = true, main = { current = true }, jump = { reuse_win = false } })
				end,
				desc = "Live grep",
			},
			{
				"<leader>fw",
				function()
					Snacks.picker.grep_word({ hidden = true, main = { current = true }, jump = { reuse_win = false } })
				end,
				desc = "Grep word under cursor",
			},
			{
				"<leader>fk",
				function()
					Snacks.picker.keymaps()
				end,
				desc = "Show keymaps",
			},
			{
				"<leader>fs",
				function()
					Snacks.picker.lsp_symbols({ show_delay = 0 })
				end,
				desc = "Show LSP symbols",
			},
			{
				"<leader>fd",
				function()
					local dir = vim.fn.input("Directory: ", vim.fn.getcwd(), "dir")
					if dir and dir ~= "" then
						find_files(dir)
					end
				end,
				desc = "Find files in directory",
			},
			{
				"<leader>fD",
				function()
					local dir = vim.fn.input("Directory: ", vim.fn.getcwd(), "dir")
					if dir and dir ~= "" then
						Snacks.picker.grep({ cwd = dir, main = { current = true }, jump = { reuse_win = false } })
					end
				end,
				desc = "Live grep in directory",
			},
			{
				"<leader>fb",
				function()
					Snacks.picker.buffers()
				end,
				desc = "Buffers",
			},
			{
				"<leader>fe",
				function()
					Snacks.picker.git_files()
				end,
				desc = "Git files",
			},
			{
				"<leader>gi",
				function()
					Snacks.picker.gh_issue()
				end,
				desc = "GH Issues (open)",
			},
			{
				"<leader>gp",
				function()
					Snacks.picker.gh_pr()
				end,
				desc = "GH PRs (open)",
			},
		},
		opts = {
			picker = {
				layout = { preset = "full_horz", hidden = { "preview" } },
				win = {
					list = {
						wo = {
							foldenable = false,
						},
					},
					preview = {
						wo = {
							foldenable = false,
						},
					},
				},
				layouts = {
					full_horz = {
						layout = {
							box = "horizontal",
							relative = "win",
							width = 0,
							height = 0,
							border = "none",
							backdrop = false,
							{
								box = "vertical",
								{
									win = "input",
									height = 1,
									border = "none",
									title = "{title} {live} {flags}",
									title_pos = "center",
								},
								{ win = "list", title = " Results ", title_pos = "center", border = "none" },
							},
							{
								win = "preview",
								title = "{preview:Preview}",
								width = 0.6,
								border = "none",
								title_pos = "center",
							},
						},
					},
					full_vert = {
						layout = {
							backdrop = false,
							fullscreen = true,
							box = "vertical",
							border = "rounded",
							title = "{title} {live} {flags}",
							title_pos = "center",
							{ win = "list", border = "none" },
							{ win = "preview", title = "{preview}", height = 0.4, border = "top" },
							{
								win = "input",
								height = 1,
								border = "none",
								title = "{title} {live} {flags}",
								title_pos = "center",
							},
						},
					},
				},
			},
		},
	},
}
