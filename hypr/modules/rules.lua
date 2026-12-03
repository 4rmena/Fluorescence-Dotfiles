-- Docs: https://wiki.hypr.land/Configuring/Basics/Window-Rules/
-- To check class name, open the app and run:
-- hyprctl clients

hl.layer_rule({
    match = { namespace = "rofi" },
    animation = "fade",
    ignore_alpha = 0.00,
    blur = true,
    dim_around = true
})

-- Opacity rules for all windows except fullscreen
hl.window_rule({
    match = { class = ".*" },
    opacity = "0.7 override",
})

hl.window_rule({
    match = { class = ".*", fullscreen = true },
    opacity = "1.0 override",
})

local special_size = "1536 864"

local function special_float(name, class)
    hl.window_rule({ name = name, match = { class = class }, float = true, center = true, size = special_size })
end

special_float("spotify",  "Spotify")
special_float("discord",  "discord")
special_float("code",     "code-oss")
special_float("notion", "brave-app.notion.com__-Default")


hl.window_rule({  match = { class = "kitty" }, suppress_event = "maximize",  })

hl.window_rule({
    name = "file-picker-float",
    match = { class = "^(xdg-desktop-portal-gtk)$" },
    float = true,
    center = true,
    size = "800 800",
})

hl.window_rule({
    name = "float-pavucontrol",
    match = { class = "^(pavucontrol)$" },
    float = true,
})

hl.window_rule({
    name = "float-nm-connection-editor",
    match = { class = "^(nm-connection-editor)$" },
    float = true,
})

hl.window_rule({
    name = "float-blueman-manager",
    match = { class = "^(blueman-manager)$" },
    float = true,
})

hl.window_rule({
    name = "float-open-file",
    match = { title = "^(Open File)$" },
    float = true,
})

hl.window_rule({
    name = "float-save-file",
    match = { title = "^(Save File)$" },
    float = true,
})

-- Close rofi on any Super + key combo.
-- Existing binds still run; multiple binds on one key fire top to bottom.
local close = hl.dsp.exec_cmd("pkill -x rofi")

local skip = { SPACE = true }   -- your launcher key, so it can still toggle rofi

local keys = {
    "Return", "Tab", "grave", "minus", "equal", "comma", "period", "slash",
    "semicolon", "apostrophe", "bracketleft", "bracketright", "backslash",
    "BackSpace", "left", "right", "up", "down", "mouse_down", "mouse_up",
}
for c = string.byte("a"), string.byte("z") do keys[#keys + 1] = string.char(c) end
for n = 0, 9 do keys[#keys + 1] = tostring(n) end
for n = 1, 12 do keys[#keys + 1] = "F" .. n end

local mods = {
    "SUPER",
    "SUPER + SHIFT",
    "SUPER + CTRL",
    "SUPER + ALT",
    "SUPER + SHIFT + CTRL",
}

for _, m in ipairs(mods) do
    for _, k in ipairs(keys) do
        if not (m == "SUPER" and skip[k]) then
            hl.bind(m .. " + " .. k, close)
        end
    end
end