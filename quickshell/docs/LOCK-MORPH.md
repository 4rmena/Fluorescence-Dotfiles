# Lockscreen morph — spec

Status: design settled 2026-12-08. Nothing implemented. Timings below are
starting values to tune in the preview harness, not measured results.

## Decisions

| Axis | Decision |
|---|---|
| Silhouette | S1: full-bleed, top strip kept |
| Backdrop | Wallpaper (the image `awww query` reports), **no dim**, no snapshot |
| Motion | Staged: wallpaper alone first, then strip, date + clock, password |
| Wrong password | Text swap only (`INCORRECT PASSWORD`), no shake |
| Content | Unchanged: logo/bluetooth/wifi/battery strip, date, 180 px clock, password |

Out of scope (decided against): frozen `grim` snapshot, live `ScreencopyView`,
the Caelestia-style centred card, the glyph-to-panel morph, bar-to-lock
hand-off, `Motion.qml` singleton.

## Why this works without a capture

The lock already renders the same wallpaper the desktop shows. With the dim
removed, unlock only has to fade the content; the release then reads as a
cut between two identical backgrounds. The remaining visible change at
release is windows reappearing, which cannot be hidden without a snapshot.

## Entrance (starting values)

Begins when the lock surface is up (`lock.secure` true; verify this is the
right trigger on this build).

| Step | Element | Delay | Duration | Motion |
|---|---|---|---|---|
| 0 | Wallpaper | 0 ms | none | present from first frame |
| 1 | Top strip | 250 ms | 450 ms | opacity 0→1, rise 8 px |
| 2 | Date + clock | 400 ms | 450 ms | opacity 0→1, rise 8 px |
| 3 | Password field | 550 ms | 450 ms | opacity 0→1, rise 8 px |

Easing: `OutCubic`. Total about 1 s. Inputs should work as soon as the
password field is visible; do not block typing on the animation.

## Exit

Triggered by `LockContext.unlocked()` (fires at `LockContext.qml:48`).

1. All content fades together, about 250 ms (shorter than the entrance).
2. When the fade ends, release the session (`locked = false` / `Qt.quit()`
   as `shell.qml:121-124` does today, but only now, not instantly).
3. **Watchdog:** a `Timer` started at `unlocked()` (about 1200 ms) releases
   unconditionally if the animation has not finished. An authenticated
   unlock always wins over animation state.

`WlSessionLock.unlock` is a **method** in this build, not a signal. Do not
copy Caelestia's `onUnlock` handler pattern.

## State machine

```
mapped -> entering -> ready -> unlocking -> released
                        |  ^
                        v  |   wrong password: swap text, stay in ready
```

- `entering`: staged entrance running, input accepted.
- `ready`: idle, waiting for the password.
- `unlocking`: exit fade running, watchdog armed.
- `released`: session released, process exits.

## Files touched

| File | Change |
|---|---|
| `lock/LockSurface.qml` | remove the 0.55 dim (`:47`), add staged entrance, inline timing block at top |
| `lock/shell.qml` | exit fade then release, watchdog (`:121-124`) |
| `lock/preview.qml` | exercise entrance and exit without a `WlSessionLock` |
| `docs/LOCK-MORPH.md` | this file |

Throwaway work (bright-wallpaper test, contact sheet) goes in
`quickshell.trash/lock-design/`.

## Open checks before implementing

1. `components/StatusCluster.qml` and `lock/StatusCluster.qml` are both 221
   lines. Diff them and confirm which copy the lock loads.
2. Read `lock/make-lock-wallpaper.sh`. If it bakes a dim or blur into the
   wallpaper, removing the overlay alone will not give "no dim".
3. Bright-wallpaper legibility test in the preview harness. If the clock or
   strip washes out: a soft text shadow first, then a very light dim
   (0.1 to 0.15) as a fallback.
4. PAM latency vs entrance length. If verification can finish before the
   entrance does, the exit must be able to start mid-entrance.
5. Whether `locked = false` and `unlock()` differ in letting the exit fade
   paint. Only a real lock test answers this.

## Guardrails

- Never engage a real lock automatically. The only real test is the user
  locking and unlocking by hand.
- `lock.sh` stays warning-only around the `legacy/samaritan` fallback.
- Never `pkill -x qs`; kill by exact pid.
- `WlSessionLock.secure` is read-only; it reports, it cannot be forced.
- The watchdog must exist before the first real lock test.

## Research notes (short)

- Caelestia runs its lock inside the main shell process with a transparent
  surface; its card morph and screenshot backdrop are not needed here.
- The load-bearing idea from every reference was ordering: finish the exit
  animation, then release the session.
- Rices that used `ScreencopyView` for a desktop snapshot hit a first-lock
  empty-capture bug (Noctalia) and a screencopy crash (yuki); this design
  avoids both by not capturing at all.
- A muglock bug left the lock pinned after a watchdog unlock skipped the
  animation; the fix was to arm overlays at lock time and let an
  authenticated unlock always win.
