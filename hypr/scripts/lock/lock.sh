#!/bin/sh
# Session lock.
#
# samaritan's flow, with three changes: the new lock runs as a child so a
# failure can be caught, any nonzero exit falls back to the old lock, and a
# preflight refuses to launch a config that cannot load.
#
# There is deliberately NO ipc call, NO engagement poll and NO LockedHint read
# here. The new lock is declarative (`locked: true`), the same pattern samaritan
# has used for months, so "did it engage" is answered by the compositor, not by
# asking the client to grade its own homework.

set -u

NEW_LOCK="$HOME/.config/quickshell/lock/shell.qml"
OLD_LOCK="$HOME/.config/quickshell/legacy/samaritan/shell.qml"

# Warn, never fail: a missing fallback must not stop the new lock from running.
# stderr is where every other warning in this script goes, though both the
# keybind and hypridle start it with stderr on /dev/null (measured).
if [ ! -r "$OLD_LOCK" ]; then
    echo "lock.sh: WARNING - fallback $OLD_LOCK missing; no safety net" >&2
fi

# Saved at install time: the pre-switchover lock.sh, byte for byte.
OLD_LOCK_SH="$HOME/.config/hypr/scripts/lock/lock.sh.old"

# Same file name samaritan's lock.sh used, resolved rather than hardcoded to
# /run/user/1000. Keeping the name means anything that flocked the old path
# still excludes this one.
LOCKFILE="${XDG_RUNTIME_DIR:-/run/user/$(id -u)}/samaritan.lock"

# One spelling of the launch environment, so a fallback cannot silently differ
# from the primary. Only ever CALLED, never passed to exec or flock: those take
# an executable, not a shell function (measured: `exec launch` -> "not found",
# rc 127; `flock ... launch` -> rc 69). The one place that must exec is spelled
# out in full below.
launch() {
    env -u QT_QPA_PLATFORMTHEME QT_QPA_PLATFORM=wayland qs -p "$1"
}

# ---- 0. kill switch --------------------------------------------------------
# `touch ~/.config/quickshell/lock/.use-old` reverts with no edit and no
# reinstall. It runs the saved copy rather than reimplementing the old
# behaviour, so reversion cannot drift; the inline launch is only the case
# where that copy is missing.
#
# First thing after the paths, before the flock: a kill switch its own guards
# can block is not a kill switch.
if [ -e "$HOME/.config/quickshell/lock/.use-old" ]; then
    echo "lock.sh: .use-old present - running the old lock" >&2
    if [ -f "$OLD_LOCK_SH" ]; then
        exec sh "$OLD_LOCK_SH"
    fi
    exec flock -n "$LOCKFILE" \
        env -u QT_QPA_PLATFORMTHEME QT_QPA_PLATFORM=wayland \
        qs -p "$OLD_LOCK"
fi

# ---- 1. one lock at a time -------------------------------------------------
# fd 9 rather than `exec flock`: the shell has to survive to inspect the child's
# exit code. Same file as the old script, so these two cannot both run.
#
# The directory check comes first because a failed redirection on a special
# builtin (exec) kills /bin/sh outright and cannot be caught with `if !`
# (measured: rc 1, nothing after it runs). Without it, a missing runtime dir
# would mean dying before starting any lock, with the screen uncovered.
#
# Acquiring the flock BEFORE the preflight is deliberate: it fences every
# fallback launch below, so two copies that both fail preflight cannot each
# start a lockscreen.
LOCKDIR=${LOCKFILE%/*}
if [ ! -d "$LOCKDIR" ] || [ ! -w "$LOCKDIR" ] || [ ! -x "$LOCKDIR" ]; then
    echo "lock.sh: no writable $LOCKDIR - using the old lock" >&2
    launch "$OLD_LOCK"
    exit $?
fi

exec 9>"$LOCKFILE"
if ! flock -n 9; then
    echo "lock.sh: another lock is in progress, exiting" >&2
    exit 0
fi

# ---- 2. preflight ----------------------------------------------------------
# A missing config is not a hypothetical: `qs -p ""` silently falls back to
# ~/.config/quickshell/shell.qml, which is `Bar {}` - a second bar, exit 0, no
# error (observed). A dangling StatusCluster symlink breaks the bar too, and
# makes this config fail to load: a broken local import exits 255 with "Failed
# to load configuration" and nothing on screen (measured). Both are cheap to
# check.
#
# NOTE: this check must be updated if StatusCluster stops being a symlink.
for f in "$HOME/.config/quickshell/components/StatusCluster.qml" \
         "$HOME/.config/quickshell/lock/StatusCluster.qml" \
         "$NEW_LOCK"; do
    if [ ! -r "$f" ] || [ ! -f "$f" ]; then
        echo "lock.sh: preflight failed ($f) - using the old lock" >&2
        launch "$OLD_LOCK"
        exit $?
    fi
done

# ---- 3. the new lock, falling back on any nonzero exit ---------------------
launch "$NEW_LOCK"
rc=$?

# 0 is the normal path: password accepted, Qt.quit(), or a duplicate launch the
# compositor refused. Anything else - a load failure (255), a crash, a kill -
# means the screen may not be covered, so put the old lock up rather than exit.
if [ "$rc" -eq 0 ]; then
    exit 0
fi

echo "lock.sh: new lock exited $rc - falling back" >&2
launch "$OLD_LOCK"
exit $?
