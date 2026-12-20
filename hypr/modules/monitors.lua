-- https://wiki.hypr.land/Configuring/Monitors/
-- Find your monitor names with:
--   hyprctl monitors

local M = {}
function M.apply()
    local ac = true
    local af = io.open("/sys/class/power_supply/ADP0/online", "r")
    if af then ac = (af:read("*l") == "1"); af:close() end
    hl.monitor({ output = "eDP-1", mode = "1920x1080@" .. (ac and "144.00" or "60.00"), position = "0x0", scale = 1, cm = "srgb" })
end
M.apply()

hl.monitor({ output = "HDMI-A-1", disabled = false })

return M

-- 2. Second monitor
-- hl.monitor({ output = "eDP-1", disabled = true })
-- hl.monitor({ output = "HDMI-A-1", mode = "preferred", position = "0x0", scale = 1 })

-- 3. Extend / Auto
--hl.monitor({ output = "", mode = "preferred", position = "auto", scale = 1 }) 

-- 4. Duplicate
-- hl.monitor({ output = "eDP-1", mode = "preferred", position = "0x0", scale = 1 })
-- hl.monitor({ output = "HDMI-A-1", mode = "preferred", position = "auto", scale = 1 })

-- 5. Second vertical monitor
-- hl.monitor({ output = "HDMI-A-1", mode = "preferred", position = "0x0", scale = 1 })
-- hl.monitor({ output = "eDP-1", mode = "preferred", position = "1920x0", scale = 1, transform = 1 })