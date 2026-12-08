#!/bin/sh
# Compiles glass.frag to glass.frag.qsb.
#
# Qt 6 cannot compile shaders at runtime, so the .qsb is built here and
# committed next to the source. Run this after editing glass.frag; you do not
# need qsb to *use* the lock, only to change the shader.
#
# qsb ships with qt6-shadertools (/usr/lib64/qt6/bin/qsb here).

set -eu

cd "$(dirname "$0")"

qsb="${QSB:-}"
if [ -z "$qsb" ]; then
    for c in qsb /usr/lib64/qt6/bin/qsb /usr/lib/qt6/bin/qsb; do
        if command -v "$c" >/dev/null 2>&1; then qsb="$c"; break; fi
    done
fi
[ -n "$qsb" ] || { echo "qsb not found; install qt6-shadertools" >&2; exit 1; }

# --qt6 is the GLSL set Qt Quick expects for ShaderEffect on desktop GL.
"$qsb" --qt6 glass.frag -o glass.frag.qsb
echo "built $(pwd)/glass.frag.qsb"
