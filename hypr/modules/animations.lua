-- ~/.config/hypr/modules/animations.lua
local function curve(name, p1, p2)
    hl.curve(name, { type = "bezier", points = { p1, p2 } })
end

local function animate(leaf, speed, bezier, style)
    hl.animation({ leaf = leaf, enabled = true, speed = speed, bezier = bezier, style = style })
end

-- Curves --

curve("easeOut",     { 0.0,  0.0 }, { 0.58, 1.0 })
curve("easeOutExpo", { 0.16, 1.0 }, { 0.3,  1.0 })
curve("easeInExpo",  { 0.3,  1.0 }, { 0.16, 1.0 })
curve("wpCurve",     { 0.16, 1.0 }, { 0.16, 1.0 })

curve("new",         { 0.2,  1.0 }, { 0.50, 1.0 })

animate("global", 4.0, "default")

animate("windowsIn",   8.0, "easeOutExpo", "popin 100%")
animate("windowsOut",  1.0, "easeOutExpo", "popin 100%")
animate("windowsMove", 3.5, "new")
animate("fadeOut",     1.0, "easeOut")

animate("workspacesIn",  4.5, "wpCurve", "slidefade")
animate("workspacesOut", 4.5, "wpCurve", "slidefade")

animate("layersIn",  2.5, "easeOutExpo")
animate("layersOut", 2.0, "easeOutExpo")

local M = {}

M.special = {
    open       = { speed = 8,  bezier = "easeOutExpo", style = "slidefadevert top" },
    close      = { speed = 8,  bezier = "easeInExpo",  style = "slidefadevert bottom" },
    switch_in  = { speed = 12, bezier = "default",     style = "fade" },
    switch_out = { speed = 12, bezier = "default",     style = "fade" },
}

function M.apply(leaf, p)
    animate(leaf, p.speed, p.bezier, p.style)
end

return M