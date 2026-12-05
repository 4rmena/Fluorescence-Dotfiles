#!/bin/sh
on=$(cat /sys/class/power_supply/ADP0/online 2>/dev/null)
[ "$on" = 1 ] && hz=144.00 || hz=60.00
hyprctl eval 'hl.monitor({ output = "eDP-1", mode = "1920x1080@'"$hz"'", position = "0x0", scale = 1, cm = "srgb" })' >/dev/null