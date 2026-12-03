-- Globals shared by the other modules and the shell scripts below.
-- mainMod is read by keybinds.lua and special-workspaces.lua.

---@diagnostic disable: lowercase-global

mainMod  = "SUPER"
terminal = "kitty"
browser  = "brave"
ide      = "code"
menu     = os.getenv("HOME") .. "/.config/rofi/type-1/launcher.sh"

-- Notion runs as a browser app window.
notion = browser .. " --app=https://app.notion.com"
