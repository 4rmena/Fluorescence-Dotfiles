-- ~/.config/hypr/hyprland.lua

-- Globals other modules read (mainMod, terminal, browser, ide, notion).
require("modules.programs")

-- Environment must be set before any program starts.
require("modules.environment")

require("modules.input")
require("modules.decorations")
require("modules.misc")
require("modules.monitors")
require("modules.animations")
require("modules.rules")

-- Programs launched by Hyprland itself.
require("modules.startup")

-- Registers the special-workspace rules and exports the table keybinds.lua uses.
require("modules.specialworkspaces")

-- Keybinds last: they read globals and the specials table above.
require("modules.keybinds")
