-- Fluorescence: matches kitty's monochrome palette
vim.cmd("hi clear")
if vim.fn.exists("syntax_on") == 1 then
  vim.cmd("syntax reset")
end
vim.o.termguicolors = true
vim.o.background = "dark"
vim.g.colors_name = "fluorescence"

local c = {
  bg = "#0b0b0b", -- kitty background
  bg_alt = "#111111", -- floats, sidebars
  bg_sel = "#1a1a1a", -- cursorline (kitty inactive tab)
  line = "#333333", -- borders (kitty inactive border)
  fg = "#d0d0d0", -- kitty foreground
  fg_dim = "#8c8c8c",
  fg_mute = "#555555", -- kitty color8
  fg_hi = "#ffffff", -- kitty cursor / color15
  accent = "#ffffff", -- change to "#00e5ff" for neon cyan highlights
  red = "#b0b0b0", -- diagnostics, grey by default (see note below)
  warn = "#9e9e9e",
}

local function hl(group, o)
  vim.api.nvim_set_hl(0, group, o)
end

-- Editor
hl("Normal", { fg = c.fg, bg = c.bg })
hl("NormalFloat", { fg = c.fg, bg = c.bg_alt })
hl("FloatBorder", { fg = c.line, bg = c.bg_alt })
hl("CursorLine", { bg = c.bg_sel })
hl("CursorLineNr", { fg = c.accent, bold = true })
hl("LineNr", { fg = c.fg_mute })
hl("SignColumn", { bg = c.bg })
hl("Visual", { fg = c.bg, bg = c.fg }) -- same as kitty selection
hl("Search", { fg = c.bg, bg = "#bdbdbd" })
hl("IncSearch", { fg = c.bg, bg = c.fg_hi })
hl("MatchParen", { fg = c.fg_hi, bold = true, underline = true })
hl("WinSeparator", { fg = c.line })
hl("VertSplit", { fg = c.line })
hl("Pmenu", { fg = c.fg, bg = c.bg_alt })
hl("PmenuSel", { fg = c.bg, bg = c.fg })
hl("StatusLine", { fg = c.fg, bg = c.bg_alt })
hl("StatusLineNC", { fg = c.fg_mute, bg = c.bg_alt })
hl("Folded", { fg = c.fg_dim, bg = c.bg_alt })
hl("NonText", { fg = c.line })
hl("Whitespace", { fg = c.line })
hl("Directory", { fg = c.fg_hi })
hl("Title", { fg = c.fg_hi, bold = true })
hl("Cursor", { fg = c.bg, bg = c.fg_hi })

-- Syntax: hierarchy through brightness and style, not hue
hl("Comment", { fg = c.fg_mute, italic = true })
hl("Constant", { fg = c.fg_hi })
hl("String", { fg = "#9e9e9e" })
hl("Number", { fg = c.fg_hi })
hl("Boolean", { fg = c.fg_hi, italic = true })
hl("Identifier", { fg = c.fg })
hl("Function", { fg = c.fg_hi, bold = true })
hl("Statement", { fg = c.accent, italic = true })
hl("Keyword", { fg = c.accent, italic = true })
hl("Operator", { fg = c.fg_dim })
hl("PreProc", { fg = "#b0b0b0" })
hl("Type", { fg = "#bdbdbd" })
hl("Special", { fg = "#b0b0b0" })
hl("Delimiter", { fg = c.fg_dim })
hl("Todo", { fg = c.bg, bg = c.fg, bold = true })
hl("Error", { fg = c.fg_hi, underline = true })

-- Treesitter
hl("@variable", { fg = c.fg })
hl("@variable.builtin", { fg = "#b0b0b0", italic = true })
hl("@parameter", { fg = c.fg_dim, italic = true })
hl("@property", { fg = c.fg })
hl("@function.builtin", { fg = c.fg_hi, bold = true })
hl("@constructor", { fg = "#bdbdbd" })
hl("@punctuation", { fg = c.fg_dim })
hl("@tag", { fg = c.accent })
hl("@tag.attribute", { fg = c.fg_dim })

-- Diagnostics: told apart by style (underline, curl), not color
hl("DiagnosticError", { fg = c.fg_hi, bold = true })
hl("DiagnosticWarn", { fg = c.warn })
hl("DiagnosticInfo", { fg = c.fg_dim })
hl("DiagnosticHint", { fg = c.fg_mute })
hl("DiagnosticUnderlineError", { undercurl = true, sp = c.fg_hi })
hl("DiagnosticUnderlineWarn", { undercurl = true, sp = c.warn })
hl("DiagnosticUnderlineInfo", { underdotted = true, sp = c.fg_dim })
hl("DiagnosticUnderlineHint", { underdotted = true, sp = c.fg_mute })

-- Git / diff
hl("GitSignsAdd", { fg = c.fg_hi })
hl("GitSignsChange", { fg = c.fg_dim })
hl("GitSignsDelete", { fg = c.fg_mute })
hl("DiffAdd", { bg = "#1f1f1f" })
hl("DiffChange", { bg = "#181818" })
hl("DiffDelete", { fg = c.fg_mute, bg = "#141414" })
hl("DiffText", { bg = "#2a2a2a" })

-- Explorer (neo-tree)
hl("NeoTreeNormal", { fg = c.fg, bg = c.bg_alt })
hl("NeoTreeNormalNC", { fg = c.fg, bg = c.bg_alt })
hl("NeoTreeDirectoryName", { fg = c.fg })
hl("NeoTreeDirectoryIcon", { fg = c.fg_dim })
hl("NeoTreeRootName", { fg = c.fg_hi, bold = true })
hl("NeoTreeGitModified", { fg = c.fg_hi })
hl("NeoTreeGitAdded", { fg = c.fg })
hl("NeoTreeGitUntracked", { fg = c.fg_dim })
hl("NeoTreeIndentMarker", { fg = c.line })

-- Which-key
hl("WhichKey", { fg = c.fg_hi })
hl("WhichKeyDesc", { fg = c.fg })
hl("WhichKeyGroup", { fg = c.fg_dim })
