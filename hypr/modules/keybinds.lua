-- ~/.config/hypr/modules/keybinds.lua
local home = os.getenv("HOME")

---------------------------------------------------------------------------
-- CONFIG: tweak values here
---------------------------------------------------------------------------
local CONFIG = {
    resize_step = 80,                       -- px per CTRL+H/J/K/L press

    -- Floating presets: fraction of the monitor, window is centered
    float_large = { w = 0.80,  h = 0.80 },  -- SUPER + ,
    float_small = { w = 0.425, h = 0.39 },  -- SUPER + .

    zoom = {
        min         = 1.0,
        max         = 1.5,
        wheel_step  = 0.5,                  -- mouse wheel
        key_step    = 0.3,                  -- keypad +/-
    },

    paths = {
        lock       = "~/.config/hypr/scripts/lock/lock.sh",
        opacity    = home .. "/.config/hypr/scripts/opacity.sh",
        screenshot = home .. "/.config/hypr/scripts/screenshot-area.sh",
        pictures   = home .. "/Pictures/Screenshots",
        wallpaper_picker = home .. "/.config/quickshell/modules/WallpaperPicker.qml",
    },
}

---------------------------------------------------------------------------
-- HELPERS
---------------------------------------------------------------------------

-- A bad key string must not take the rest of the config down with it.
local function bind(keys, ...)
    local ok, err = pcall(hl.bind, keys, ...)
    if not ok then
        print("keybinds.lua: skipped bind '" .. tostring(keys) .. "': " .. tostring(err))
    end
end

local function sup(key) return mainMod .. " + " .. key end
local function run(cmd) return hl.dsp.exec_cmd(cmd) end

local REPEAT = { repeating = true }
local LOCKED = { locked = true }
local LOCKED_REPEAT = { locked = true, repeating = true }

-- Toggle floating; when it becomes floating, resize to a fraction of the
-- monitor and center it.
local function float_centered(size)
    return function()
        hl.dispatch(hl.dsp.window.float({ action = "toggle" }))

        local win = hl.get_active_window()
        local mon = hl.get_active_monitor()
        if win == nil or not win.floating or mon == nil then return end

        local w = math.floor(mon.width  * size.w)
        local h = math.floor(mon.height * size.h)
        local x = (mon.x or 0) + math.floor((mon.width  - w) / 2)
        local y = (mon.y or 0) + math.floor((mon.height - h) / 2)

        hl.dispatch(hl.dsp.window.resize({ x = w, y = h, relative = false }))
        hl.dispatch(hl.dsp.window.move({ x = x, y = y, relative = false }))
    end
end

-- Change cursor zoom by `delta`, clamped to [min, max].
local function zoom(delta)
    return function()
        local z = CONFIG.zoom
        local value = hl.get_config("cursor:zoom_factor") + delta
        value = math.max(z.min, math.min(z.max, value))
        hl.config({ cursor = { zoom_factor = value } })
    end
end

---------------------------------------------------------------------------
-- APPS AND SHELL
---------------------------------------------------------------------------
local apps = {
    { "Space",     run(menu) },
    { "slash",     run(ide) },
    { "Return",    run(terminal) },
    { "B",         run(browser) },
    { "E",         run("kitty -e yazi") },
    { "ALT + L",   run(CONFIG.paths.lock) },
    { "O",         run(CONFIG.paths.opacity) },
    { "SHIFT + C", run("/usr/bin/freecode") },
    { "V",         run("pgrep -x rofi >/dev/null && pkill -x rofi"
                    .. " || cliphist list | rofi -dmenu -p '' | cliphist decode | wl-copy") },
}
for _, b in ipairs(apps) do bind(sup(b[1]), b[2]) end

---------------------------------------------------------------------------
-- WINDOWS
---------------------------------------------------------------------------
bind(sup("Q"), hl.dsp.window.close())
bind(sup("F"), hl.dsp.window.fullscreen({ mode = 0 }))
bind(sup("mouse:272"), hl.dsp.window.drag(),   { mouse = true })
bind(sup("mouse:273"), hl.dsp.window.resize(), { mouse = true })

bind(sup("comma"),  float_centered(CONFIG.float_large))
bind(sup("period"), float_centered(CONFIG.float_small))

-- Vim-style directions: focus / move / resize
local directions = {
    { key = "H", name = "left",  dx = -1, dy =  0 },
    { key = "J", name = "down",  dx =  0, dy =  1 },
    { key = "K", name = "up",    dx =  0, dy = -1 },
    { key = "L", name = "right", dx =  1, dy =  0 },
}
local step = CONFIG.resize_step
for _, d in ipairs(directions) do
    bind(sup(d.key),               hl.dsp.focus({ direction = d.name }))
    bind(sup("SHIFT + " .. d.key), hl.dsp.window.move({ direction = d.name }))
    bind(sup("CTRL + " .. d.key), hl.dsp.window.resize({ x = d.dx * step, y = d.dy * step, relative = true }), REPEAT)
end

---------------------------------------------------------------------------
-- WORKSPACES (SUPER+1..9,0 -> 1..10)
---------------------------------------------------------------------------
-- While the overview is up, a workspace key should move its selection rather
-- than switch a workspace behind it. It cannot be left to the overview: Hyprland
-- runs binds before the key is offered to any surface, so a bound chord never
-- reaches it. The bind has to decide.
--
-- The check is a query on Hyprland's own layer list: no process per keypress,
-- and when the overview is closed the bind is the plain focus dispatch it has
-- always been. The namespace is the one Overview.qml sets.
local OVERVIEW_NAMESPACE = "quickshell:workspace-overview"

local function overview_open()
    if not hl.get_layers then return false end
    local ok, layers = pcall(hl.get_layers, { namespace = OVERVIEW_NAMESPACE })
    if not ok or not layers then return false end
    for _, layer in ipairs(layers) do
        if layer.mapped then return true end
    end
    return false
end

local function focus_workspace(i)
    return function()
        if overview_open() then
            -- Selects there and switches on Enter, once the surface has closed.
            hl.dispatch(run("qs ipc call overview workspace " .. i))
        else
            hl.dispatch(hl.dsp.focus({ workspace = i }))
        end
    end
end

for i = 1, 10 do
    local key = i % 10
    bind(sup(key),               focus_workspace(i))
    bind(sup("SHIFT + " .. key), hl.dsp.window.move({ workspace = i }))
end

---------------------------------------------------------------------------
-- SCREENSHOTS
---------------------------------------------------------------------------
-- The special key on my keyboard: full screen, saved + copied
local PRTSC_KEYS = { "Print" }

for _, key in ipairs(PRTSC_KEYS) do
    bind(key, run(
        "sh -c 'file=" .. CONFIG.paths.pictures .. "/$(date +%s).png;"
        .. " grim \"$file\"; wl-copy < \"$file\"'"))
    bind("SHIFT + " .. key, run(CONFIG.paths.screenshot))
end

-- Clipboard only (nothing saved to disk)
bind(sup("SHIFT + S"), run("sh -c 'region=$(slurp) || exit 0; grim -g \"$region\" - | wl-copy'"))
bind(sup("CTRL + S"),  run("sh -c 'grim - | wl-copy'"))

---------------------------------------------------------------------------
-- SCREEN RECORDING (toggle with SUPER + R)
---------------------------------------------------------------------------
local record_toggle = [==[bash -c '
PIDFILE="${XDG_RUNTIME_DIR:-/tmp}/gsr.pid"
if [ -f "$PIDFILE" ] && kill -0 "$(cat "$PIDFILE")" 2>/dev/null; then
    kill -INT "$(cat "$PIDFILE")"
    rm -f "$PIDFILE"
else
    DIR="$(xdg-user-dir VIDEOS 2>/dev/null || echo "$HOME/Videos")"
    mkdir -p "$DIR"
    MON="$(hyprctl monitors | awk "/^Monitor/{n=\$2} /focused: yes/{print n}")"
    gpu-screen-recorder -w "${MON:-screen}" -f 60 -a default_output -o "$DIR/$(date +%Y-%m-%d_%H-%M-%S).mp4" &
    echo $! > "$PIDFILE"
fi
']==]
bind(sup("R"), run(record_toggle))

---------------------------------------------------------------------------
-- SYSTEM
---------------------------------------------------------------------------
bind(sup("SHIFT + E"), hl.dsp.exit())

-- Cursor zoom
bind(sup("mouse_down"), zoom(-CONFIG.zoom.wheel_step), REPEAT)
bind(sup("mouse_up"),   zoom( CONFIG.zoom.wheel_step), REPEAT)
bind(sup("code:82"),    zoom(-CONFIG.zoom.key_step),   REPEAT)
bind(sup("code:86"),    zoom( CONFIG.zoom.key_step),   REPEAT)

---------------------------------------------------------------------------
-- HARDWARE KEYS
---------------------------------------------------------------------------
local hardware = {
    { "XF86MonBrightnessUp",   "brightnessctl set 5%+",                         LOCKED_REPEAT },
    { "XF86MonBrightnessDown", "brightnessctl set 5%-",                         LOCKED_REPEAT },
    { "XF86AudioRaiseVolume",  "wpctl set-volume @DEFAULT_AUDIO_SINK@ 5%+",     LOCKED_REPEAT },
    { "XF86AudioLowerVolume",  "wpctl set-volume @DEFAULT_AUDIO_SINK@ 5%-",     LOCKED_REPEAT },
    { "XF86AudioMute",         "wpctl set-mute @DEFAULT_AUDIO_SINK@ toggle",    LOCKED },
    { "XF86AudioPlay",         "playerctl play-pause",                          LOCKED },
    { "XF86AudioNext",         "playerctl next",                                LOCKED },
    { "XF86AudioPrev",         "playerctl previous",                            LOCKED },
}
for _, b in ipairs(hardware) do bind(b[1], run(b[2]), b[3]) end

---------------------------------------------------------------------------
-- SPECIAL WORKSPACES
-- The table lives in specialworkspaces.lua, the keys are bound here.
-- Dispatch goes through hyprctl so the bind itself stays declarative.
---------------------------------------------------------------------------
local specials = require("modules.specialworkspaces").specials
for name, spec in pairs(specials) do
    bind(spec.key, run("hyprctl dispatch 'require(\"modules.specialworkspaces\").toggle(\"" .. name .. "\")'"))
end

---------------------------------------------------------------------------
-- WORKSPACE OVERVIEW
---------------------------------------------------------------------------
-- bind(sup("TAB"), run("qs ipc call overview toggle"))

bind(sup("W"),   run("qs ipc call wallpaperPicker toggle"))

bind(sup("I"),   run("qs ipc call dashboard toggle"))

bind(sup("TAB"), function()
    if not (hl.plugin and hl.plugin.scrolloverview) then return end
    hl.config({ plugin = { scrolloverview = {
        scale = 0.7,
        workspace_gap = 70,
        layout = "horizontal",
        wallpaper = 0,  -- one static wallpaper
        blur = false,
    } } })
    hl.plugin.scrolloverview.overview("toggle")
end)