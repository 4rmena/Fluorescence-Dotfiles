-- ~/.config/hypr/modules/keybinds.lua
local home = os.getenv("HOME")

-- A bad key string must not take the rest of the config down with it.
local function bind(keys, ...)
    local ok, err = pcall(hl.bind, keys, ...)
    if not ok then
        print("keybinds.lua: skipped bind '" .. tostring(keys) .. "': " .. tostring(err))
    end
end

local function sup(key) return mainMod .. " + " .. key end
local function run(cmd) return hl.dsp.exec_cmd(cmd) end

-- Apps and shell
bind(sup("Space"),     run("pgrep -x rofi && pkill -x rofi || rofi -show drun"))

bind(sup("slash"),     run(ide))
bind(sup("Return"),    run(terminal))
bind(sup("B"),         run(browser))
bind(sup("E"),         run("kitty -e yazi"))

bind(sup("ALT + L"),   run("~/.config/hypr/scripts/lock/lock.sh"))

bind(sup("O"),         run(home .. "/.config/hypr/scripts/opacity.sh"))

bind(sup("V"),         run("pgrep -x rofi >/dev/null && pkill -x rofi || cliphist list | rofi -dmenu -p '' | cliphist decode | wl-copy"))

bind(sup("SHIFT + C"), run("/usr/bin/freecode"))

-- Windows
bind(sup("Q"), hl.dsp.window.close())
bind(sup("F"), hl.dsp.window.fullscreen({ mode = 0 }))
bind(sup("mouse:272"), hl.dsp.window.drag(),   { mouse = true })
bind(sup("mouse:273"), hl.dsp.window.resize(), { mouse = true })

bind(sup("H"), hl.dsp.focus({ direction = "left" }))
bind(sup("J"), hl.dsp.focus({ direction = "down" }))
bind(sup("K"), hl.dsp.focus({ direction = "up" }))
bind(sup("L"), hl.dsp.focus({ direction = "right" }))

bind(sup("SHIFT + H"), hl.dsp.window.move({ direction = "left" }))
bind(sup("SHIFT + J"), hl.dsp.window.move({ direction = "down" }))
bind(sup("SHIFT + K"), hl.dsp.window.move({ direction = "up" }))
bind(sup("SHIFT + L"), hl.dsp.window.move({ direction = "right" }))

bind(sup("CTRL + H"), hl.dsp.window.resize({ x = -40, y = 0 }), { repeating = true })
bind(sup("CTRL + L"), hl.dsp.window.resize({ x = 40, y = 0 }),  { repeating = true })
bind(sup("CTRL + K"), hl.dsp.window.resize({ x = 0, y = -40 }), { repeating = true })
bind(sup("CTRL + J"), hl.dsp.window.resize({ x = 0, y = 40 }),  { repeating = true })

-- Float toggle, then center at 80% of the monitor when it becomes floating
bind(sup("comma"), function()
    hl.dispatch(hl.dsp.window.float({ action = "toggle" }))
    local w = hl.get_active_window()
    if w ~= nil and w.floating then
        local mon = hl.get_active_monitor()
        if mon ~= nil then
            local target_w = math.floor(mon.width * 0.8)
            local target_h = math.floor(mon.height * 0.8)
            hl.dispatch(hl.dsp.window.resize({ x = target_w, y = target_h, relative = false }))
            local target_x = (mon.x or 0) + math.floor((mon.width - target_w) / 2)
            local target_y = (mon.y or 0) + math.floor((mon.height - target_h) / 2)
            hl.dispatch(hl.dsp.window.move({ x = target_x, y = target_y, relative = false }))
        end
    end
end)

bind(sup("period"), function()
    hl.dispatch(hl.dsp.window.float({ action = "toggle" }))
    local w = hl.get_active_window()
    if w ~= nil and w.floating then
        local mon = hl.get_active_monitor()
        if mon ~= nil then
            local target_w = math.floor(mon.width * 0.415)
            local target_h = math.floor(mon.height * 0.39)
            hl.dispatch(hl.dsp.window.resize({ x = target_w, y = target_h, relative = false }))
            local target_x = (mon.x or 0) + math.floor((mon.width - target_w) / 2)
            local target_y = (mon.y or 0) + math.floor((mon.height - target_h) / 2)
            hl.dispatch(hl.dsp.window.move({ x = target_x, y = target_y, relative = false }))
        end
    end
end)

-- Workspaces
for i = 1, 10 do
    local key = i % 10
    bind(sup(key),               hl.dsp.focus({ workspace = i }))
    bind(sup("SHIFT + " .. key), hl.dsp.window.move({ workspace = i }))
end

-- Screenshots (the special key on my keyboard, as before)
bind("0x1008127a",        run("sh -c 'file=" .. home .. "/Pictures/$(date +%s).png; grim \"$file\"; wl-copy < \"$file\"'"))
bind("SHIFT + 0x1008127a", run(home .. "/.config/hypr/scripts/screenshot-area.sh"))

-- Screenshot to clipboard only (nothing saved to disk)
bind(sup("SHIFT + S"), run("sh -c 'region=$(slurp) || exit 0; grim -g \"$region\" - | wl-copy'"))
bind(sup("CTRL + S"),  run("sh -c 'grim - | wl-copy'"))

-- System
bind(sup("SHIFT + E"), hl.dsp.exit())

bind(sup("R"), run([==[bash -c '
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
']==]))

-- Zoom
local function zoomfunction(value)
    local zoomvalue = hl.get_config("cursor:zoom_factor")
    if (zoomvalue + value) > 1.5 then
        hl.config({ cursor = { zoom_factor = 1.5 } })
    elseif (zoomvalue + value) < 1.0 then
        hl.config({ cursor = { zoom_factor = 1.0 } })
    else
        hl.config({ cursor = { zoom_factor = zoomvalue + value } })
    end
end
bind(sup("mouse_down"), function() zoomfunction(-0.5) end, { repeating = true })
bind(sup("mouse_up"),   function() zoomfunction(0.5) end,  { repeating = true })
bind(sup("code:82"),    function() zoomfunction(-0.3) end, { repeating = true })
bind(sup("code:86"),    function() zoomfunction(0.3) end,  { repeating = true })

-- Hardware keys
bind("XF86MonBrightnessUp",   run("brightnessctl set 5%+"), { locked = true, repeating = true })
bind("XF86MonBrightnessDown", run("brightnessctl set 5%-"), { locked = true, repeating = true })
bind("XF86AudioRaiseVolume",  run("wpctl set-volume @DEFAULT_AUDIO_SINK@ 5%+"), { locked = true, repeating = true })
bind("XF86AudioLowerVolume",  run("wpctl set-volume @DEFAULT_AUDIO_SINK@ 5%-"), { locked = true, repeating = true })
bind("XF86AudioMute", run("wpctl set-mute @DEFAULT_AUDIO_SINK@ toggle"), { locked = true })
bind("XF86AudioPlay", run("playerctl play-pause"), { locked = true })
bind("XF86AudioNext", run("playerctl next"),       { locked = true })
bind("XF86AudioPrev", run("playerctl previous"),   { locked = true })

-- Special workspaces: the table lives in specialworkspaces.lua, the keys here.
-- Dispatch goes through hyprctl so the bind itself stays declarative.
local specials = require("modules.specialworkspaces").specials
for name, spec in pairs(specials) do
    bind(spec.key, run("hyprctl dispatch 'require(\"modules.specialworkspaces\").toggle(\"" .. name .. "\")'"))
end
