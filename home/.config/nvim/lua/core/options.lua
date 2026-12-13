vim.opt.number = false
vim.opt.relativenumber = false
vim.opt.tabstop = 2
vim.opt.vartabstop = "4"
vim.opt.shiftwidth = 4
vim.opt.expandtab = true
vim.opt.smartindent = true
vim.opt.wrap = false
vim.opt.termguicolors = true
vim.opt.mouse = "a"
vim.opt.hidden = true

vim.opt.backup = false
vim.opt.writebackup = false
vim.opt.swapfile = false

vim.opt.showmode = false
vim.opt.cursorline = true

vim.opt.undodir = vim.fn.stdpath("data") .. "/undo"
vim.opt.undofile = true
vim.opt.ignorecase = true
vim.opt.smartcase = true
vim.opt.updatetime = 300
vim.opt.timeoutlen = 300
vim.opt.ttimeoutlen = 10
vim.opt.splitbelow = true
vim.opt.splitright = true
vim.opt.scrolloff = 8
vim.opt.sidescrolloff = 8
vim.opt.signcolumn = "no"
vim.opt.winborder = "rounded"
vim.opt.completeopt = { "menu", "menuone", "noselect" }
vim.opt.list = false
-- vim.opt.listchars = { tab = "» ", trail = "·", nbsp = "␣" }
vim.opt.clipboard = "unnamedplus"
vim.opt.laststatus = 3
vim.opt.guicursor = table.concat({
	"n-c:block",
	"i-ci:ver25",
	"v-ve-r-o:hor20",
}, ",")
vim.g.mapleader = " "
vim.g.maplocalleader = " "

vim.diagnostic.config({
	jump = {
		on_jump = function(diagnostic, bufnr)
			if diagnostic then
				vim.diagnostic.open_float({ bufnr = bufnr, scope = "cursor", focus = false })
			end
		end,
	},
	virtual_text = true,
	signs = {
		linehl = { "DiagnosticErrorLn", "DiagnosticWarnLn", "DiagnosticInfoLn", "DiagnosticHintLn" },
	},
	update_in_insert = true,
	underline = false,
	severity_sort = true,
})
vim.diagnostic.enable(false)
