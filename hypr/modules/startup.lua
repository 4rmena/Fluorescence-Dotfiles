-- Programs started with the compositor.
-- Anything that manages its own lifecycle belongs here, not in a keybind.

hl.on("hyprland.start", function()
    hl.exec_cmd("nm-applet")

    hl.exec_cmd("hyprpm reload")

    -- Clipboard history
    hl.exec_cmd("wl-paste --type text --watch cliphist store")
    hl.exec_cmd("wl-paste --type image --watch cliphist store")

    -- Authentication agent for GUI privilege prompts
    hl.exec_cmd("/usr/lib/hyprpolkitagent/hyprpolkitagent")

    hl.exec_cmd("awww-daemon")

    -- Quickshell bar
    hl.exec_cmd("sleep 2 && QSG_RENDER_LOOP=threaded QS_ICON_THEME=Papirus qs")

    hl.exec_cmd("gnome-keyring-daemon --start --components=secrets")

    hl.exec_cmd("hypridle")
end)
