#!/bin/sh
# ============================================================================
# CANDIDATE — regenerates the lock's wallpaper cache. NOT INSTALLED.
# Lives in quickshell.trash with the rest of the proposal.
#
#   usage: make-lock-wallpaper.sh <source-image> [width] [height]
#
# Design notes, each one a trap I hit while writing this:
#
#   * The temp file MUST keep .jpg as its final extension. Naming it
#     "out.jpg.tmp.$$" makes ImageMagick infer PNG from the extension and
#     silently write a 911 KB PNG instead of a 111 KB JPEG — same pixels,
#     8x the size and ~250 ms slower. Verified both ways.
#
#   * Hash the source PATH, not its bytes. Hashing 9.6 MB is wasted work when
#     the path already identifies the wallpaper, and the hash is what keeps two
#     different wallpapers from overwriting each other's cache.
#
#   * Width and height are part of the filename. A cache made for a 1080p panel
#     must never be served to a 4K one; if the size in the name does not match
#     what is being asked for, the caller simply finds nothing and falls back.
#
#   * Write to a temp file then rename. A half-written JPEG must never be
#     visible under the real name — the lock reads that path directly.
# ============================================================================

set -u

src="${1:?source image required}"
w="${2:-1920}"
h="${3:-1080}"

[ -r "$src" ] || exit 0

cache_dir="${XDG_CACHE_HOME:-$HOME/.cache}/quickshell/lock"
mkdir -p "$cache_dir" || exit 0

key=$(printf '%s' "$src" | sha1sum | cut -c1-12)
out="$cache_dir/wallpaper-${key}-${w}x${h}.jpg"

# $out is .../wallpaper-<hash>-1920x1080.jpg, so "$out.tmp.$$" is
# ...jpg.tmp.<pid> — WRONG. Put the pid before the extension instead.
tmp="$cache_dir/.wallpaper-${key}-${w}x${h}.$$.jpg"

if magick "$src" \
        -resize "${w}x${h}^" \
        -gravity center \
        -extent "${w}x${h}" \
        -quality 92 \
        "$tmp" 2>/dev/null; then
    mv -f "$tmp" "$out"     # atomic within one filesystem
else
    rm -f "$tmp"
    exit 1
fi

printf '%s\n' "$out"
