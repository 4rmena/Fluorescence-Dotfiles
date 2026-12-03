#!/bin/sh
exec flock -n /run/user/1000/samaritan.lock \
    env -u QT_QPA_PLATFORMTHEME QT_QPA_PLATFORM=wayland \
    qs -p "$HOME/.config/quickshell/samaritan/shell.qml"