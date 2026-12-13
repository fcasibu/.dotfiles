local M = {}

local installed, queries = {}, {}

local function error(msg)
	vim.notify(type(msg) == "table" and table.concat(msg, "\n") or msg, vim.log.levels.ERROR)
end

function M.get_installed(update)
	if update then
		installed, queries = {}, {}
		for _, lang in ipairs(require("nvim-treesitter").get_installed("parsers")) do
			installed[lang] = true
		end
	end
	return installed
end

-- is a parser (and optionally a query such as "highlights") available for this filetype/lang?
function M.have(what, query)
	what = what or vim.api.nvim_buf_get_name(0)
	local lang = vim.treesitter.language.get_lang(what)
	if lang == nil or not M.get_installed()[lang] then
		return false
	end
	if query then
		queries[lang] = queries[lang] or {}
		if queries[lang][query] == nil then
			queries[lang][query] = vim.treesitter.query.get(lang, query) ~= nil
		end
		return queries[lang][query]
	end
	return true
end

function M.foldexpr()
	return M.have(nil, "folds") and vim.treesitter.foldexpr() or "0"
end

function M.indentexpr()
	return M.have(nil, "indents") and require("nvim-treesitter").indentexpr() or -1
end

function M.build(cb)
	if vim.fn.executable("tree-sitter") == 0 then
		vim.notify(
			"`tree-sitter` CLI not found. It is required to compile parsers with nvim-treesitter (main).",
			vim.log.levels.WARN
		)
	end
	cb()
end

function M.set_default(option, value)
	local info = vim.api.nvim_get_option_info2(option, { scope = "local" })
	if info.was_set then
		return false
	end
	vim.api.nvim_set_option_value(option, value, { scope = "local" })
	return true
end

return {
	{
		"nvim-treesitter/nvim-treesitter",
		branch = "main",
		commit = vim.fn.has("nvim-0.12") == 0 and "7caec274fd19c12b55902a5b795100d21531391f" or nil,
		version = false,
		init = function()
			vim.api.nvim_create_autocmd("User", {
				pattern = "TSUpdate",
				callback = function()
					local go = require("nvim-treesitter.parsers").go.install_info
					if go.revision == "2346a3ab1bb3857b48b29d779a1ef9799a248cd7" then
						-- Go 1.27 generic methods: https://github.com/tree-sitter/tree-sitter-go/pull/198
						go.revision = "2a37d91d26d36a2709c3d0dbcfa9ba79f9e58a87"
					end
				end,
			})
		end,
		build = function()
			local TS = require("nvim-treesitter")
			if not TS.get_installed then
				error("Please restart Neovim and run `:TSUpdate` to use the `nvim-treesitter` **main** branch.")
				return
			end
			M.build(function()
				TS.update(nil, { summary = true })
			end)
		end,
		-- LazyFile = these three events
		event = { "BufReadPost", "BufNewFile", "BufWritePre", "VeryLazy" },
		cmd = { "TSUpdate", "TSInstall", "TSLog", "TSUninstall" },
		opts_extend = { "ensure_installed" },
		opts = {
			indent = { enable = false },
			highlight = { enable = true },
			folds = { enable = false },
			ensure_installed = {
				"bash",
				"c",
				"diff",
				"go",
				"html",
				"javascript",
				"jsdoc",
				"json",
				"lua",
				"luadoc",
				"luap",
				"markdown",
				"markdown_inline",
				"printf",
				"python",
				"query",
				"regex",
				"toml",
				"tsx",
				"typescript",
				"vim",
				"vimdoc",
				"xml",
				"yaml",
			},
		},
		config = function(_, opts)
			local TS = require("nvim-treesitter")

			setmetatable(require("nvim-treesitter.install"), {
				__newindex = function(_, k)
					if k == "compilers" then
						vim.schedule(function()
							error({
								"Setting custom compilers for `nvim-treesitter` is no longer supported.",
								"",
								"For more info, see:",
								"- [compilers](https://docs.rs/cc/latest/cc/#compile-time-requirements)",
							})
						end)
					end
				end,
			})

			-- some quick sanity checks
			if not TS.get_installed then
				return error("Please use `:Lazy` and update `nvim-treesitter`")
			elseif type(opts.ensure_installed) ~= "table" then
				return error("`nvim-treesitter` opts.ensure_installed must be a table")
			end

			TS.setup(opts)
			M.get_installed(true)

			local install = vim.tbl_filter(function(lang)
				return not M.have(lang)
			end, opts.ensure_installed or {})
			if #install > 0 then
				M.build(function()
					TS.install(install, { summary = true }):await(function()
						M.get_installed(true) -- refresh the installed langs
					end)
				end)
			end

			vim.api.nvim_create_autocmd("FileType", {
				group = vim.api.nvim_create_augroup("treesitter_features", { clear = true }),
				callback = function(ev)
					local ft, lang = ev.match, vim.treesitter.language.get_lang(ev.match)
					if not M.have(ft) then
						return
					end

					---@param feat string
					---@param query string
					local function enabled(feat, query)
						local f = opts[feat] or {}
						return f.enable ~= false
							and not (type(f.disable) == "table" and vim.tbl_contains(f.disable, lang))
							and M.have(ft, query)
					end

					if enabled("highlight", "highlights") then
						pcall(vim.treesitter.start, ev.buf)
					end
				end,
			})
		end,
	},
	{
		"nvim-treesitter/nvim-treesitter-textobjects",
		branch = "main",
		event = "VeryLazy",
		opts = {
			move = {
				enable = true,
				set_jumps = true, -- whether to set jumps in the jumplist
				keys = {
					goto_next_start = {
						["]f"] = "@function.outer",
						["]c"] = "@class.outer",
						["]a"] = "@parameter.inner",
					},
					goto_next_end = { ["]F"] = "@function.outer", ["]C"] = "@class.outer", ["]A"] = "@parameter.inner" },
					goto_previous_start = {
						["[f"] = "@function.outer",
						["[c"] = "@class.outer",
						["[a"] = "@parameter.inner",
					},
					goto_previous_end = {
						["[F"] = "@function.outer",
						["[C"] = "@class.outer",
						["[A"] = "@parameter.inner",
					},
				},
			},
		},
		config = function(_, opts)
			local TS = require("nvim-treesitter-textobjects")
			if not TS.setup then
				error("Please use `:Lazy` and update `nvim-treesitter`")
				return
			end
			TS.setup(opts)

			local function attach(buf)
				local ft = vim.bo[buf].filetype
				if not (vim.tbl_get(opts, "move", "enable") and M.have(ft, "textobjects")) then
					return
				end
				---@type table<string, table<string, string>>
				local moves = vim.tbl_get(opts, "move", "keys") or {}

				for method, keymaps in pairs(moves) do
					for key, query in pairs(keymaps) do
						local queries = type(query) == "table" and query or { query }
						local parts = {}
						for _, q in ipairs(queries) do
							local part = q:gsub("@", ""):gsub("%..*", "")
							part = part:sub(1, 1):upper() .. part:sub(2)
							table.insert(parts, part)
						end
						local desc = table.concat(parts, " or ")
						desc = (key:sub(1, 1) == "[" and "Prev " or "Next ") .. desc
						desc = desc .. (key:sub(2, 2) == key:sub(2, 2):upper() and " End" or " Start")
						vim.keymap.set({ "n", "x", "o" }, key, function()
							if vim.wo.diff and key:find("[cC]") then
								return vim.cmd("normal! " .. key)
							end
							require("nvim-treesitter-textobjects.move")[method](query, "textobjects")
						end, {
							buf = buf,
							desc = desc,
							silent = true,
						})
					end
				end
			end

			vim.api.nvim_create_autocmd("FileType", {
				group = vim.api.nvim_create_augroup("treesitter_textobjects", { clear = true }),
				callback = function(ev)
					attach(ev.buf)
				end,
			})
			vim.tbl_map(attach, vim.api.nvim_list_bufs())
		end,
	},
}
