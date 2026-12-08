#!/bin/sh
# After resume: restore NumLock, then make sure a lock is up.
#
# Minimal version for the new lock. Two differences from samaritan's:
#
# 1. No pkill. samaritan's relock kills the old lock and relaunches it because
#    that is how samaritan recovers. The new lock is started by lock.sh as a
#    CHILD, and lock.sh falls back to samaritan if that child dies nonzero.
#    Killing the child would therefore do the opposite of recovering: lock.sh
#    sees a nonzero exit, puts samaritan up in the foreground, and holds the
#    flock. The relaunch below would then be refused in ~10 ms as "another
#    lock is in progress" (measured), leaving the old lock up until you unlock.
#
# 2. No pgrep gate on a lock path. `exec lock.sh` is already idempotent:
#    - lock still running  -> flock is held, new instance exits 0 in ~10 ms
#    - lock gone           -> a new lock starts
#    Either way exactly one lock ends up on screen, which is what the gate was
#    for, without depending on a cmdline pattern that would have to be kept in
#    sync with the wrapper's.
#
# numlock-fix.sh is unchanged and still sleeps 3s, then types. It does not wait
# for the lock to clear, so Num_Lock lands ~4.5s after resume on a session this
# script has just locked. That is exactly samaritan's behaviour today, not a
# regression introduced here. Noted so it is not mistaken for a new problem.
sleep 1.5
"$HOME/.config/hypr/scripts/lock/numlock-fix.sh" &
exec "$HOME/.config/hypr/scripts/lock/lock.sh"
