-- Programs started with the compositor.
-- Anything that manages its own lifecycle belongs here, not in a keybind.

hl.on("hyprland.start", function()
    hl.exec_cmd("nm-applet")

    -- Clipboard history
    hl.exec_cmd("wl-paste --type text --watch cliphist store")
    hl.exec_cmd("wl-paste --type image --watch cliphist store")

    -- Authentication agent for GUI privilege prompts
    hl.exec_cmd("/usr/lib/hyprpolkitagent/hyprpolkitagent")

    -- Wallpaper daemon, then restore whatever theme.py last set
    hl.exec_cmd("awww-daemon")
    hl.exec_cmd("~/.config/hypr/scripts/wallpaper-restore.sh")

    -- Quickshell bar
    hl.exec_cmd("sleep 2 && QSG_RENDER_LOOP=basic QS_ICON_THEME=Papirus qs")

    hl.exec_cmd("gnome-keyring-daemon --start --components=secrets")

    -- Adaptive refresh rate (AC vs battery)
    hl.exec_cmd("~/.config/hypr/scripts/refresh-rate.sh")

    hl.exec_cmd("hypridle")
end)
