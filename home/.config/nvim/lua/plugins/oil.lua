local api = vim.api
local oil = function()
	return require("oil")
end
local search_icons = api.nvim_create_namespace("OilSearchIcons")

-- Recursive search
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

local function get_target_dir()
	local dir = oil().get_current_dir()
	local entry = oil().get_cursor_entry()

	if dir and entry and entry.type == "directory" then
		return vim.fs.joinpath(dir, entry.name)
	end

	return dir
end

local function pick(source, dir)
	if not dir then
		return
	end

	Snacks.picker[source]({
		cwd = dir,
		hidden = true,
		main = { current = true },
		jump = { reuse_win = false },
	})
end

local function open_search(choose_dir, search_dir)
	local win = api.nvim_get_current_win()
	local buf = api.nvim_get_current_buf()
	local oil_dir = oil().get_current_dir()

	if not oil_dir or vim.bo[buf].modified then
		return
	end

	search_dir = search_dir or vim.fs.root(oil_dir, ".git") or oil_dir

	local previous_winbar = vim.wo[win].winbar
	vim.wo[win].winbar = " "

	local input_buf = api.nvim_create_buf(false, true)
	vim.bo[input_buf].bufhidden = "wipe"
	vim.bo[input_buf].completeopt = "menu,menuone,noinsert"
	vim.b[input_buf].completion = false
	if choose_dir then
		api.nvim_buf_set_lines(input_buf, 0, -1, false, { search_dir })
	end

	local input_win = api.nvim_open_win(input_buf, true, {
		relative = "win",
		win = win,
		row = -1,
		col = 0,
		width = api.nvim_win_get_width(win),
		height = 1,
		style = "minimal",
		border = "none",
		zindex = 51,
	})

	-- Keep recursive paths separate from Oil's editable directory entries.
	local results_win, results_buf
	local icon_provider = require("oil.util").get_icon_provider()
	local icons = {}
	local process

	local function hide_results()
		if results_win and api.nvim_win_is_valid(results_win) then
			api.nvim_win_close(results_win, true)
		end
		results_win, results_buf = nil, nil
	end

	local function show_results(lines, paths)
		if not results_win or not api.nvim_win_is_valid(results_win) then
			results_buf = api.nvim_create_buf(false, true)
			vim.bo[results_buf].bufhidden = "wipe"
			results_win = api.nvim_open_win(results_buf, false, {
				relative = "win",
				win = win,
				row = 0,
				col = 0,
				width = api.nvim_win_get_width(win),
				height = math.max(1, api.nvim_win_get_height(win) - 1),
				style = "minimal",
				border = "none",
				focusable = false,
				zindex = 50,
			})
			vim.wo[results_win].wrap = false
			vim.wo[results_win].cursorline = true
			vim.wo[results_win].winhighlight = "Normal:Normal,NormalNC:Normal"
		end

		api.nvim_buf_set_lines(results_buf, 0, -1, false, lines)
		api.nvim_buf_clear_namespace(results_buf, search_icons, 0, -1)
		if paths and icon_provider then
			for row, path in ipairs(paths) do
				if not icons[path] then
					local stat = vim.uv.fs_stat(vim.fs.joinpath(search_dir, path))
					local icon, highlight = icon_provider(stat and stat.type or "file", vim.fs.basename(path))
					icons[path] = { icon .. " ", highlight }
				end
				api.nvim_buf_set_extmark(results_buf, search_icons, row - 1, 0, {
					virt_text = { icons[path] },
					virt_text_pos = "inline",
				})
			end
		end
	end

	local function active()
		return api.nvim_get_current_win() == input_win
			and api.nvim_win_is_valid(win)
			and api.nvim_win_get_buf(win) == buf
			and not vim.bo[buf].modified
	end

	local function close()
		if api.nvim_win_is_valid(input_win) then
			vim.cmd.stopinsert()
			api.nvim_win_close(input_win, true)
		end
		if api.nvim_win_is_valid(win) then
			api.nvim_set_current_win(win)
		end
	end

	local function open_directory(path)
		close()
		local target_buf
		oil().open(
			path,
			{},
			vim.schedule_wrap(function()
				if api.nvim_get_current_win() == win and api.nvim_get_current_buf() == target_buf then
					open_search(false, path)
				end
			end)
		)
		target_buf = api.nvim_get_current_buf()
	end

	api.nvim_create_autocmd("WinClosed", {
		pattern = tostring(input_win),
		once = true,
		callback = function()
			if process and not process:is_closing() then
				process:kill(15)
			end
			hide_results()
			if api.nvim_win_is_valid(win) then
				vim.wo[win].winbar = previous_winbar
			end
		end,
	})
	api.nvim_create_autocmd("BufLeave", {
		buf = input_buf,
		callback = vim.schedule_wrap(function()
			if api.nvim_win_is_valid(input_win) and api.nvim_get_current_win() ~= input_win then
				api.nvim_win_close(input_win, true)
			end
		end),
	})

	local function map(key, callback, mode)
		vim.keymap.set(mode or { "n", "i" }, key, callback, { buf = input_buf, silent = true, nowait = true })
	end

	local function popup_key(key)
		if vim.fn.pumvisible() == 0 then
			return false
		end
		api.nvim_feedkeys(vim.keycode(key), "in", false)
		return true
	end

	local function complete_input(candidates)
		if api.nvim_get_mode().mode ~= "i" then
			return
		end
		local words = vim.tbl_filter(function(word)
			return not word:find("\n", 1, true)
		end, candidates)
		if #words == 1 then
			api.nvim_set_current_line(words[1])
			api.nvim_win_set_cursor(input_win, { 1, #words[1] })
		elseif #words > 1 then
			vim.fn.complete(1, words)
		end
	end

	local function complete_path(kind)
		local input = api.nvim_get_current_line()
		local prefix = input:match("^[/~]") and "" or (search_dir:gsub("/$", "") .. "/")
		local candidates = {}
		for _, path in ipairs(vim.fn.getcompletion(vim.fn.fnameescape(prefix .. input), kind)) do
			local name = vim.fs.basename(path:gsub("/$", ""))
			local ignored = name == ".git" or (vim.endswith(path, "/") and vim.tbl_contains(ignored_search_dirs, name))
			if kind == "dir" or not ignored then
				candidates[#candidates + 1] = path:sub(#prefix + 1)
			end
		end
		complete_input(candidates)
	end

	map("<Esc>", function()
		if not popup_key("<C-e>") then
			close()
		end
	end)
	map("<C-c>", close)
	map("<S-Tab>", function()
		popup_key("<C-p>")
	end, "i")

	if choose_dir then
		map("<Tab>", function()
			if not popup_key("<C-n>") then
				complete_path("dir")
			end
		end, "i")
		map("<CR>", function()
			if popup_key("<C-y>") or not active() then
				return
			end

			local input = api.nvim_get_current_line()
			if input == "" then
				return
			end

			local path = vim.fs.normalize(input)
			if not vim.startswith(path, "/") then
				path = vim.fs.joinpath(search_dir, path)
			end
			if vim.fn.isdirectory(path) == 0 then
				vim.notify("Not a directory: " .. path, vim.log.levels.WARN)
				return
			end

			open_directory(path)
		end)
		vim.cmd("startinsert!")
		return
	end

	local paths, scan_error
	local query, matches
	local selection, movement, accepting = 1, 0, false
	local completing = false
	local update

	local function scan()
		local fd = vim.fn.executable("fd") == 1 and "fd" or "fdfind"
		local command
		if vim.fn.executable(fd) == 1 then
			command =
				{ fd, "--type", "file", "--hidden", "--no-ignore", "--exclude", ".git", "--color", "never", "--print0" }
			for _, name in ipairs(ignored_search_dirs) do
				vim.list_extend(command, { "--exclude", name .. "/" })
			end
		else
			command = { "find", ".", "-mindepth", "1", "-name", ".git", "-prune", "-o", "-type", "d", "(" }
			for _, name in ipairs(ignored_search_dirs) do
				vim.list_extend(command, { "-name", name, "-o" })
			end
			table.remove(command)
			vim.list_extend(command, { ")", "-prune", "-o", "-type", "f", "-print0" })
		end

		process = vim.system(
			command,
			{ cwd = search_dir },
			vim.schedule_wrap(function(result)
				process = nil
				if not api.nvim_win_is_valid(input_win) then
					return
				end

				if result.code ~= 0 and (not result.stdout or result.stdout == "") then
					scan_error = "Could not search this directory"
				else
					paths = vim.split(result.stdout or "", "\0", { plain = true, trimempty = true })
					for i, path in ipairs(paths) do
						paths[i] = path:gsub("^%./", "")
					end
					table.sort(paths)
				end
				update()
			end)
		)
	end

	local function select_path(path, from_oil)
		if vim.fn.isdirectory(path) == 1 then
			open_directory(path)
		else
			close()
			if from_oil then
				oil().select()
			else
				if vim.w.is_oil_win then
					oil().close()
				end
				local file_buf = vim.fn.bufadd(path)
				vim.bo[file_buf].buflisted = true
				vim.cmd.buffer(file_buf)
			end
		end
	end

	update = function(delta, accept, complete)
		if not active() then
			return
		end

		local text = api.nvim_get_current_line():lower()
		if text ~= query then
			query, matches = text, nil
			selection, movement, accepting = 1, 0, false
			completing = false
		end

		if query == "" then
			hide_results()
			if complete then
				complete_path("file")
				return
			end
			if delta then
				local line = api.nvim_win_get_cursor(win)[1]
				api.nvim_win_set_cursor(win, { (line - 1 + delta) % api.nvim_buf_line_count(buf) + 1, 0 })
			end
			if accept then
				local entry = oil().get_entry_on_line(buf, api.nvim_win_get_cursor(win)[1])
				if entry then
					select_path(vim.fs.joinpath(oil_dir, entry.name), true)
				end
			end
			return
		end

		movement = movement + (delta or 0)
		accepting = accepting or accept
		completing = completing or complete
		if not paths then
			show_results({ scan_error or "Searching..." })
			if not process and not scan_error then
				scan()
			end
			return
		end

		if not matches then
			matches = {}
			local lines = {}
			for _, path in ipairs(paths) do
				if path:lower():find(query, 1, true) then
					matches[#matches + 1] = path
					lines[#lines + 1] = path:gsub("\n", "\\n")
				end
			end
			show_results(#lines > 0 and lines or { "No matches" }, matches)
		end

		if completing then
			completing = false
			complete_input(matches)
		end

		local should_accept = accepting
		accepting = false
		if #matches > 0 then
			selection = (selection - 1 + movement) % #matches + 1
			api.nvim_win_set_cursor(results_win, { selection, 0 })
			if should_accept then
				select_path(vim.fs.joinpath(search_dir, matches[selection]), false)
			end
		end
		movement = 0
	end

	api.nvim_buf_attach(input_buf, false, {
		on_lines = function()
			vim.schedule(update)
		end,
	})
	map("<CR>", function()
		if not popup_key("<C-y>") then
			update(nil, true)
		end
	end)
	map("<C-n>", function()
		if not popup_key("<C-n>") then
			update(1)
		end
	end)
	map("<C-p>", function()
		if not popup_key("<C-p>") then
			update(-1)
		end
	end)
	map("<Tab>", function()
		if not popup_key("<C-n>") then
			update(nil, nil, true)
		end
	end, "i")
	vim.cmd.startinsert()
end

-- Column display
local detailed = false

local simple_columns = { "icon" }

local detailed_columns = {
	"icon",
	{ "permissions", highlight = "Comment" },
	{ "size", align = "right", highlight = "Comment" },
	{ "mtime", format = "%b %d %H:%M", highlight = "Comment" },
}

local function toggle_columns()
	detailed = not detailed
	oil().set_columns(detailed and detailed_columns or simple_columns)
end

local function toggle_recursive_search()
	if vim.bo.filetype ~= "oil" then
		oil().open()
		open_search(false)
	elseif not vim.bo.modified then
		oil().close()
	else
		vim.notify("Save or discard pending Oil changes first", vim.log.levels.WARN)
	end
end

-- Plugin
return {
	"stevearc/oil.nvim",
	dependencies = { "nvim-tree/nvim-web-devicons" },
	lazy = false,

	init = function()
		vim.g.loaded_netrw = 1
		vim.g.loaded_netrwPlugin = 1
	end,

	keys = {
		{ "<C-/>", toggle_recursive_search, desc = "Find files recursively" },
		-- Some terminals report Ctrl-/ as Ctrl-_.
		{ "<C-_>", toggle_recursive_search, desc = "Find files recursively" },
		{
			"<C-e>",
			function()
				if vim.bo.filetype ~= "oil" then
					oil().open()
				elseif not vim.bo.modified then
					oil().close()
				else
					vim.notify("Save or discard pending Oil changes first", vim.log.levels.WARN)
				end
			end,
			desc = "Toggle Oil",
		},
	},

	opts = {
		default_file_explorer = true,
		columns = simple_columns,

		delete_to_trash = true,
		skip_confirm_for_simple_edits = true,
		watch_for_changes = true,
		constrain_cursor = "name",

		lsp_file_methods = {
			enabled = true,
			timeout_ms = 1000,
			autosave_changes = "unmodified",
		},

		win_options = {
			cursorline = true,
			number = false,
			relativenumber = false,
		},

		view_options = {
			show_hidden = true,
			natural_order = "fast",
			case_insensitive = true,
			sort = {
				{ "type", "asc" },
				{ "name", "asc" },
			},
		},

		keymaps = {
			-- Search
			["/"] = {
				desc = "Find files recursively",
				mode = "n",
				callback = function()
					open_search(false)
				end,
			},

			["fd"] = {
				desc = "Find files recursively in a chosen directory",
				mode = "n",
				callback = function()
					open_search(true)
				end,
			},

			["gF"] = {
				desc = "Find files in directory",
				mode = "n",
				callback = function()
					pick("files", get_target_dir())
				end,
			},

			["g/"] = {
				desc = "Live grep in directory",
				mode = "n",
				callback = function()
					pick("grep", get_target_dir())
				end,
			},

			-- Display
			["gd"] = {
				desc = "Toggle detailed view",
				mode = "n",
				callback = toggle_columns,
			},

			-- Paths
			["gy"] = {
				"actions.yank_entry",
				desc = "Yank absolute path",
			},

			["gY"] = {
				"actions.yank_entry",
				opts = { modify = ":." },
				desc = "Yank relative path",
			},

			-- Clipboard
			["gC"] = {
				"actions.copy_to_system_clipboard",
				mode = { "n", "v" },
			},

			["gP"] = "actions.paste_from_system_clipboard",

			["gM"] = {
				"actions.paste_from_system_clipboard",
				opts = { delete_original = true },
				desc = "Move files from system clipboard",
			},

			-- Navigation
			["gT"] = "actions.open_terminal",
			["zL"] = "actions.preview_scroll_right",
			["zH"] = "actions.preview_scroll_left",
		},
	},
}
