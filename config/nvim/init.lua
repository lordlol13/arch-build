-- ============================================================================
-- Neovim 0.12 Configuration - Native Lua TokyoNight Setup (Zero Startup Lag)
-- ============================================================================

vim.g.mapleader = " "
vim.g.maplocalleader = " "

-- Core Editor Options
local opt = vim.opt
opt.number         = true
opt.relativenumber = true
opt.cursorline     = true
opt.signcolumn     = "yes"
opt.termguicolors  = true
opt.mouse          = "a"
opt.clipboard      = "unnamedplus" -- Seamless Wayland clipboard via wl-clipboard
opt.undofile       = true
opt.swapfile       = false
opt.backup         = false
opt.ignorecase     = true
opt.smartcase      = true
opt.hlsearch       = true
opt.incsearch      = true
opt.expandtab      = true
opt.shiftwidth     = 4
opt.tabstop        = 4
opt.softtabstop    = 4
opt.smartindent    = true
opt.wrap           = false
opt.scrolloff      = 8
opt.sidescrolloff  = 8
opt.updatetime     = 200
opt.timeoutlen     = 300
opt.splitright     = true
opt.splitbelow     = true
opt.showmode       = false
opt.laststatus     = 3 -- Global statusline
opt.fillchars      = { eob = " ", vert = "│", horiz = "─" }

-- Native TokyoNight Color Palette & Highlights
local function apply_tokyonight()
    vim.cmd("highlight clear")
    if vim.fn.exists("syntax_on") == 1 then
        vim.cmd("syntax reset")
    end
    vim.o.background = "dark"
    vim.g.colors_name = "tokyonight-native"

    local c = {
        bg        = "NONE", -- Respects Kitty 0.90 opacity + Hyprland 3-pass Kawase blur
        bg_dark   = "#16161e",
        bg_float  = "#1a1b26",
        bg_hl     = "#24283b",
        bg_visual = "#33467c",
        fg        = "#c0caf5",
        fg_muted  = "#a9b1d6",
        fg_dim    = "#565f89",
        border    = "#414868",
        blue      = "#7aa2f7",
        cyan      = "#7dcfff",
        purple    = "#bb9af7",
        green     = "#9ece6a",
        teal      = "#73daca",
        yellow    = "#e0af68",
        orange    = "#ff9e64",
        red       = "#f7768e",
    }

    local hl = function(group, opts)
        vim.api.nvim_set_hl(0, group, opts)
    end

    -- UI Chrome
    hl("Normal",       { fg = c.fg, bg = c.bg })
    hl("NormalFloat",  { fg = c.fg, bg = c.bg_float })
    hl("FloatBorder",  { fg = c.blue, bg = c.bg_float })
    hl("CursorLine",   { bg = c.bg_hl })
    hl("CursorLineNr", { fg = c.blue, bold = true })
    hl("LineNr",       { fg = c.fg_dim })
    hl("SignColumn",   { fg = c.fg_dim, bg = c.bg })
    hl("VertSplit",    { fg = c.border, bg = c.bg })
    hl("WinSeparator", { fg = c.border, bg = c.bg })
    hl("Visual",       { bg = c.bg_visual })
    hl("Search",       { fg = c.bg_dark, bg = c.yellow, bold = true })
    hl("IncSearch",    { fg = c.bg_dark, bg = c.orange, bold = true })
    hl("Pmenu",        { fg = c.fg, bg = c.bg_float })
    hl("PmenuSel",     { fg = c.bg_dark, bg = c.blue, bold = true })
    hl("StatusLine",   { fg = c.fg, bg = c.bg_hl })
    hl("StatusLineNC", { fg = c.fg_dim, bg = c.bg_dark })
    hl("MatchParen",   { fg = c.orange, bold = true, underline = true })
    hl("NonText",      { fg = c.border })
    hl("Directory",    { fg = c.blue, bold = true })

    -- Syntax & Treesitter
    hl("Comment",      { fg = c.fg_dim, italic = true })
    hl("Constant",     { fg = c.orange })
    hl("String",       { fg = c.green })
    hl("Character",    { fg = c.green })
    hl("Number",       { fg = c.orange })
    hl("Boolean",      { fg = c.orange, bold = true })
    hl("Float",        { fg = c.orange })
    hl("Identifier",   { fg = c.fg })
    hl("Function",     { fg = c.blue, bold = true })
    hl("Statement",    { fg = c.purple })
    hl("Conditional",  { fg = c.purple, italic = true })
    hl("Repeat",       { fg = c.purple, italic = true })
    hl("Operator",     { fg = c.cyan })
    hl("Keyword",      { fg = c.purple, italic = true })
    hl("PreProc",      { fg = c.cyan })
    hl("Type",         { fg = c.teal })
    hl("Special",      { fg = c.cyan })
    hl("Todo",         { fg = c.bg_dark, bg = c.yellow, bold = true })
    hl("Error",        { fg = c.red, bold = true })

    -- Neovim 0.12 Treesitter Captures
    hl("@variable",              { fg = c.fg })
    hl("@variable.builtin",      { fg = c.red })
    hl("@variable.parameter",    { fg = c.yellow })
    hl("@variable.member",       { fg = c.teal })
    hl("@property",              { fg = c.teal })
    hl("@constant.builtin",      { fg = c.orange })
    hl("@function.builtin",      { fg = c.cyan })
    hl("@constructor",           { fg = c.purple })
    hl("@punctuation.delimiter", { fg = c.cyan })
    hl("@punctuation.bracket",   { fg = c.fg_muted })
    hl("@tag",                   { fg = c.red })
    hl("@tag.attribute",         { fg = c.teal })
    hl("@tag.delimiter",         { fg = c.fg_dim })

    -- Diagnostics
    hl("DiagnosticError", { fg = c.red })
    hl("DiagnosticWarn",  { fg = c.yellow })
    hl("DiagnosticInfo",  { fg = c.blue })
    hl("DiagnosticHint",  { fg = c.teal })
end

apply_tokyonight()

-- Custom TokyoNight Statusline
vim.o.statusline = " %#CursorLineNr#  %#StatusLine# %f %m%r%=%y  %{&fileencoding?&fileencoding:&encoding}  %l:%c  %p%% "

-- Quality-of-Life Keybindings
local map = vim.keymap.set
map("n", "<Esc>", "<cmd>nohlsearch<CR>", { silent = true, desc = "Clear search highlight" })
map("n", "<leader>w", "<cmd>w<CR>", { desc = "Save file" })
map("n", "<leader>q", "<cmd>q<CR>", { desc = "Quit window" })
map("n", "<leader>e", "<cmd>Ex<CR>", { desc = "Open file explorer" })

-- Window navigation with Ctrl + hjkl
map("n", "<C-h>", "<C-w>h", { desc = "Focus left split" })
map("n", "<C-j>", "<C-w>j", { desc = "Focus lower split" })
map("n", "<C-k>", "<C-w>k", { desc = "Focus upper split" })
map("n", "<C-l>", "<C-w>l", { desc = "Focus right split" })

-- Move selected lines up/down in Visual mode
map("v", "J", ":m '>+1<CR>gv=gv", { silent = true })
map("v", "K", ":m '<-2<CR>gv=gv", { silent = true })

-- Highlight on yank
vim.api.nvim_create_autocmd("TextYankPost", {
    callback = function()
        vim.highlight.on_yank({ timeout = 150 })
    end,
})
