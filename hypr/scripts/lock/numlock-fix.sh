#!/bin/sh
# After resume: turn NumLock back on if the compositor has it off
sleep 3
off=$(hyprctl devices -j | jq -r '[.keyboards[] | select(.main)] | any(.numLock == false)')
[ "$off" = "true" ] && wtype -k Num_Lock