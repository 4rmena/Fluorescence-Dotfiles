#!/bin/sh
# usage: gate.sh ac|battery command [args...]
want="$1"; shift
if [ "$(cat /sys/class/power_supply/ADP0/online 2>/dev/null)" = "1" ]; then now=ac; else now=battery; fi
[ "$now" = "$want" ] && exec "$@"
exit 0