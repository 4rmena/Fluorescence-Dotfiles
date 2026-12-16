#!/usr/bin/bash
set -euo pipefail

wallpaper_dir="$HOME/Pictures/Wallpapers"
thumb_dir="${XDG_CACHE_HOME:-$HOME/.cache}/wallpaper-picker"

mkdir -p "$thumb_dir"

shopt -s nullglob

for image in "$wallpaper_dir"/*.{jpg,jpeg,png,webp}; do
    [[ -f "$image" ]] || continue

    thumbnail="$thumb_dir/${image##*/}.jpg"

    if [[ ! -f "$thumbnail" || "$image" -nt "$thumbnail" ]]; then
        magick "$image" \
            -thumbnail '440x300^' \
            -gravity center \
            -extent 440x300 \
            "$thumbnail"
        printf 'Updated thumbnail: %s\n' "${image##*/}"
    fi
done

for thumbnail in "$thumb_dir"/*.jpg; do
    [[ -f "$thumbnail" ]] || continue

    # Thumbnails are named after the original file, with ".jpg" appended.
    source="$wallpaper_dir/${thumbnail##*/}"
    source="${source%.jpg}"

    if [[ ! -f "$source" ]]; then
        rm -- "$thumbnail"
        printf 'Removed stale thumbnail: %s\n' "${thumbnail##*/}"
    fi
done