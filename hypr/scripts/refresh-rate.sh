#!/bin/sh
last=$(cat /sys/class/power_supply/ADP0/online 2>/dev/null)
while true; do
    on=$(cat /sys/class/power_supply/ADP0/online 2>/dev/null)
    if [ "$on" != "$last" ]; then
        [ "$on" = 1 ] && hz=144.00 || hz=60.00
        hyprctl eval 'hl.monitor({ output = "eDP-1", mode = "1920x1080@'"$hz"'", position = "0x0", scale = 1, cm = "srgb" })' >/dev/null
        last=$on
    fi
    sleep 5
done
