# Lockscreen morph — amendment A: crossfade from the desktop

Status: **draft, proposed 2026-12-13.** Not applied. Amends
`docs/LOCK-MORPH.md`; nothing here replaces the state machine, the staged
entrance or the watchdog.

## Why

The original spec accepted one visible seam as unavoidable: windows are
replaced by the lock surface, so the change reads as a cut. With
`misc:session_lock_xray` the compositor keeps drawing the desktop under the
lock surface, which makes the windows something that can be blended away
instead of replaced. That is a better entrance than the cut, and it costs no
extra time to cover.

The spec's own conclusion in "Why this works without a capture" — that the
remaining visible change at release "cannot be hidden without a snapshot" — is
therefore no longer true, and the amendment retires it.

## Decisions (replaces two rows of the table in the spec)

| Axis | Decision |
|---|---|
| Backdrop | Wallpaper still, **no dim** — but reached by a 240 ms crossfade from the live desktop (requires `session_lock_xray`), not by an instant swap |
| Motion | Unchanged staged entrance, with the crossfade as step 0 |

Everything else in that table stands.

## Replaces "Why this works without a capture"

The lock still renders the same wallpaper the desktop shows, so the crossfade
is between two nearly identical images — what actually changes on screen is the
windows, and they now fade out with the wallpaper rather than disappearing at
the moment the surface maps. Unlock reverses the same fade, so windows return
instead of appearing.

No snapshot, no `ScreencopyView`, no capture of any kind: the desktop is read
from the compositor live. The costs are that the desktop keeps being rendered
while locked, and that this depends on one compositor option.

## Entrance step 0 — crossfade

| Step | Element | Delay | Duration | Motion |
|---|---|---|---|---|
| 0 | Wallpaper | 0 ms | 240 ms | opacity 0 → 1 over the live desktop, `OutCubic` |

- Starts when the compositor reports the lock **secure** — it sends that only
  after every output has rendered a lock frame — not when the QML object is
  created. Measured: an animation started while the surface's window was still
  hidden ran to completion anyway, so a 1200 ms fade already read opacity 1.00
  before the window was shown. Production creates the surface before the lock is
  requested and shown, so starting at creation hands the compositor an
  already-opaque wallpaper and there is no crossfade at all.
- The start is always an event, never a binding. Reading the lock surface's
  `visible` inside a property binding re-enters while the window is being shown:
  measured as a stack overflow (SIGSEGV with `QWindow::isVisible` at the top of
  the trace), which killed `qs` and made `lock.sh` fall back to samaritan.
- Backstops: the caller also starts it from the surface's visibility signal and,
  failing both, 600 ms after engaging. The surface itself snaps to opaque after
  2 s if it was never told, so a lock can never sit showing the live desktop.
- Opacity 0 means *the live desktop, unchanged* — so the first frame of the
  lock is indistinguishable from the frame before it. This is the point of the
  amendment: there is no seam to hide, rather than a seam that is hidden.
- The strip still begins at 250 ms, i.e. as the crossfade lands. Steps 1–3 are
  unchanged.
- `OutCubic` measured on the production path: opacity 0.6 at 117 ms, 0.95 at
  about 206 ms, 1.0 at 240 ms.

Wallpaper and bottom scrim fade as one group. Fading them separately darkens
the bottom of the screen first, because the scrim would reach full strength
while the image was still translucent.

Measured on the startup path, before and after the presentation trigger:

| | Opacity when the window was shown | What the lock showed |
|---|---|---|
| Started at creation | 1.00 (fade already over) | wallpaper, instantly — no crossfade |
| Started at presentation | 0.00, then 0.70 → 0.94 → 1.00 | desktop, then a crossfade |

If the surface is never reported visible, a 700 ms fallback snaps it to opaque
without animating. That path loses the transition but keeps the right final
image; the alternative would leave a lock showing a live desktop.

## Exit (amends step 1 of the spec's Exit)

The backdrop fades out over the same 250 ms as the content, in reverse, and the
session is released when both have finished. Release therefore lands on the
live desktop with the windows already faded back in, instead of cutting from
wallpaper to windows.

The watchdog is unchanged and still releases unconditionally at 1200 ms.

## Fallback

The crossfade is only used when **both** hold:

1. `misc:session_lock_xray` is true (read once, before engaging), and
2. the wallpaper decoded successfully.

Otherwise the lock renders exactly as it does today: opaque black backing, the
wallpaper from the first frame. That covers a different compositor, a missing
`hyprctl`, and a wallpaper that fails to load — the case where a translucent
surface would have shown the desktop through a lock with nothing on it.

The option is read with a 400 ms backstop, and engagement never depends on the
answer: if `hyprctl` does not respond, the lock engages on the opaque path.

## Open checks (adds to the spec's list)

6. **Does the session-lock surface get an alpha buffer?** Qt requests one when a
   window's clear colour is translucent, and `WlSessionLockSurface` applies its
   `color` before the window is shown, so the surface should be created
   translucent. Quickshell's own documentation warns that transparent lock
   surfaces misbehave on some systems. Only a real lock answers this; if the
   fade shows black instead of the desktop, the fix is to drop the translucency
   and keep the opaque path.
7. **Does anything else draw above the lock while xray is on?** The option is
   meant to restore the workspace *below* the lock surface. Lock, then trigger
   a notification, and confirm nothing appears over the lock.

## Files touched by this amendment

| File | Change |
|---|---|
| `~/.config/hypr/modules/misc.lua` | `misc:session_lock_xray = true` |
| `lock/LockSurface.qml` | `liveBackdrop` input, 240 ms backdrop crossfade, root colour conditional |
| `lock/shell.qml` | xray read, `wallReady` vs `wallDecoded`, translucent window colour, engage decision |
| `lock/preview.qml` | transparent layer colour, `liveBackdrop: true` for tuning |
