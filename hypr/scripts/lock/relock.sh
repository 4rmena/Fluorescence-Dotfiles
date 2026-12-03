#!/bin/sh
sleep 1.5
pgrep -f 'samaritan/shell.qml' >/dev/null || exit 0
pkill -f 'samaritan/shell.qml'
for i in 1 2 3 4 5 6 7 8 9 10; do
    pgrep -f 'samaritan/shell.qml' >/dev/null || break
    sleep 0.3
done
"$HOME/.config/hypr/scripts/lock/numlock-fix.sh" &
exec "$HOME/.config/hypr/scripts/lock/lock.sh"