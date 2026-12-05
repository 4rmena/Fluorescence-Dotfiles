#!/bin/sh
flag="${XDG_RUNTIME_DIR:-/tmp}/idle-dimmed"
case "$1" in
  dim)
    cur=$(brightnessctl -m | cut -d, -f4 | tr -d '%')
    [ "$cur" -gt 10 ] && brightnessctl -s set 10% && touch "$flag" ;;
  restore)
    [ -f "$flag" ] && brightnessctl -r && rm -f "$flag" ;;
esac