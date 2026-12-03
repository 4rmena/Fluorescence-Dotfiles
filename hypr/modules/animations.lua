-- Bezier curves
hl.curve("easeOut",     { type = "bezier", points = { {0.0, 0.0},  {0.58, 1.0} } })
hl.curve("easeOutExpo", { type = "bezier", points = { {0.16, 1.0}, {0.3, 1.0} } })
hl.curve("easeInExpo",  { type = "bezier", points = { {0.3, 1},    {0.16, 1} } })

hl.curve("wpCurve", { type = "bezier", points = { {0.16, 1.0}, {0.16, 1.0} } })

-- Animations
hl.animation({  leaf = "global",     enabled = true, speed = 4.0, bezier = "default"  })

hl.animation({  leaf = "windowsIn",   enabled = true, speed = 2.0, bezier = "default",  style = "popin"  })
hl.animation({  leaf = "windowsOut",  enabled = true, speed = 2.0, bezier = "easeOut",  style = "popin"  })
hl.animation({  leaf = "windowsMove", enabled = true, speed = 6.0,   bezier = "easeInExpo"  })

hl.animation({  leaf = "workspacesIn",  enabled = true, speed = 4.5, bezier = "wpCurve", style = "slidefade"  })
hl.animation({  leaf = "workspacesOut", enabled = true, speed = 4.5, bezier = "wpCurve", style = "slidefade"  })

-- Special workspace presets, applied by special-workplaces.lua at toggle time.
local M = {}

M.special = {
    open       = { enabled = true,  speed = 8, bezier = "easeOutExpo", style = "slidefadevert top" },
    close      = { enabled = true,  speed = 6, bezier = "easeInExpo",  style  = "slidefadevert bottom" },
    switch_in  = { enabled = true,  speed = 12, bezier = "default", style = "fade" },
    switch_out = { enabled = true,  speed = 12, bezier = "default", style = "fade" },
}

function M.apply(leaf, p)
    hl.animation({ leaf = leaf, enabled = p.enabled, speed = p.speed,
                   bezier = p.bezier, style = p.style })
end

return M