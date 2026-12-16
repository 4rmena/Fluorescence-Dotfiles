# modules/bar/Bar.qml — change log since commit `fc6f713`

Everything below landed in commit `c349132` (Bar: extract StatusCluster, drop the
date-format setting).

**If you are picking this up: read the "Ground truth" section first — the original
task brief describes a bar that no longer exists.**

---

## Ground truth (current state)

| Thing | Current value |
|---|---|
| Font | `Archivo`, `fontSize: 16`, `fontWeight: 500` |
| Numeral font | `"Noto Sans"` (hardcoded in the delegate) |
| Logo font | `"Noto Sans Mono"`, `fontSize: 24` |
| Logo glyph | `\uf385` (CachyOS), was `\uf303` (Arch) |
| `fg` / `fgMid` / `fgDim` | `#ffffff` / `#b5b5b5` / `#707070` |
| `yDefault` / `yLogo` / `yWorkspaces` | `-1` / `-3` / `-1` (were `2` / `3` / `5`) |
| `maxWorkspaces` | 10 (was 6) |
| Volume | **removed entirely** |
| OpBar.qml | **does not exist** — only `Bar.qml` |
| Active-window tile | implemented, fixed width 260, after the special labels |
| Bar center | numeral workspaces; hidden unless a switch happened recently |

The task brief's "Right side: volume, battery, status icons..." is stale — volume was
deleted on request. The left side is now `logo → special labels → window tile`; the
numerals are no longer on the left at all, they are centred on the bar.

---

## Abandoned OpBar plan

`Bar.qml` was going to be replaced by a separate `OpBar.qml`, an "optimised
replacement" built alongside it. That file was never created: the optimisation was
folded into `Bar.qml` directly, so `OpBar.qml` does not exist and no import or
`shell.qml` change should look for it.

The optimisation pass is what produced these behaviours, and the reasons still hold:

- Network state comes from `Quickshell.Networking` instead of forking `nmcli` every
  5 s — two `Process` objects and a timer, gone.
- Workspace occupancy is computed once per change, not once per slot.
- The `rawEvent -> refreshMonitors()` hack is gone.
- Special labels dispatch `modules.specialworkspaces`, not the phantom
  `utils.functions`.
- `perfCap` (written, never read) removed.

The layout came from the same pass (it follows `MyBar.qml`'s shape): one `RowLayout`
fills the bar, margins live on the layout, and a `Layout.fillWidth` spacer pushes the
two clusters apart, so a group can be reordered by moving one block rather than by
chaining off a neighbour's edge.

The old file header described all of this, and ended with
`Dropping in: change shell.qml to \`OpBar {}\`` — an instruction that could never
work. It was replaced with a three-line header pointing here.

---

## 1. Volume removed

Deleted, not hidden:

- `import Quickshell.Services.Pipewire`
- `volumeStep` property, `volumeGlyphs` map
- `sink` / `volume` / `muted` properties + `PwObjectTracker`
- `volumeGlyph()` function
- the whole right-cluster volume `Item` (icon, %, click-to-mute, scroll-to-change)

Verified `grep` for `volume|sink|muted|Pipewire` returns nothing.

**Consequence:** no volume indicator and no scroll-to-adjust on the bar.

---

## 2. Battery rework

- **Percentage moved before the icon** (left-to-right order now `84% ▮`).
- **Natural width, not fixed.** A fixed `"100%"` box was tried and reverted: it pinned the
  icon but reserved dead space to the left of shorter values, making the gap before the
  group 42px instead of `itemGap` (25). Measured: with natural width the icon stays at a
  constant x for `7%` / `84%` / `100%` because the cluster is right-anchored; the cost is
  that icons *left* of the group shift 8px on a digit-count rollover (`9→10`, `99→100`).
- **Size knobs** on `batteryIcon` (user has been iterating on these):

```qml
readonly property int bodyW: 22   // cell width
readonly property int bodyH: 12   // cell height
readonly property int nubW:   3   // terminal nub width
readonly property int nubH:   7   // terminal nub height
readonly property int nubGap: -1  // cell -> nub gap
width: bodyW + nubGap + nubW
```

- **Offsets are split** — the `Row` itself carries no offset:
  - percentage `Glyph`: `anchors.verticalCenterOffset: 1`
  - `batteryIcon` `Item`: `anchors.verticalCenterOffset: 1`
  - both match the clock's baseline rather than the `-1` icon offset, because the clock
    Row beside them uses `+2`.
- `fill.inner` is `parent.width - 4` where `parent` is `batteryBody`, so it scales with
  `bodyW` automatically.
- Added: low-battery blink (fill opacity 0.2↔1.0, 450ms) when `<15%` and not charging.
- Added: a `lowIcon` warning triangle block, **`visible: false`** and left disabled.

### True charge state

- `suspended` = `limitOn && pluggedIn && state !== Charging` — no more guessed 80–85%
  window (the firmware parks at 79%).
- `charging` = `state === Charging` **only**. `PendingCharge` is deliberately excluded
  (UPower reports it when held at a limit, sysfs `Not charging`).
- `limitOn` re-read via `onFocusedIdChanged` because sysfs has no change notification.
- Removed the `limitMin` / `limitMax` properties.

---

## 3. Workspaces tree

The numerals are **no longer part of the left cluster**. They live in a sibling `Item`
anchored `centerIn: parent`, laid over the bar's centre, so their width can never affect
the left or right clusters.

- **Shown only briefly.** `opacity: root.wsVisible ? 1 : 0`, `visible: opacity > 0`, so
  the row is absent at rest. A `Behavior on opacity` fades in over `wsRevealMs` (150) and
  out over `wsFadeMs` (150).
- **One restartable timer.** `wsHideTimer` (`wsHoldMs: 1500`, `repeat: false`) is the only
  timer in the bar; `poke()` (now in `WorkspaceState.qml`) shows the row and restarts it.
  Every reveal goes through that one function.
- **What triggers it:** raw `workspace` / `workspacev2` events and raw `activespecial`.
  Deliberately *not* `onFocusedIdChanged`, because that also fires once during startup and
  would flash the numerals in on login.
- **Sliding window unchanged:** `startId` clamps `focusedId` to 1..`maxWorkspaces`, slots
  are placed at `pos * wsSlotW` with `Behavior on x` (240ms OutCubic), off-window slots
  fade out with `Behavior on opacity` (180ms).
- Numerals still use `font.family: "Noto Sans"`, weight `Math.min(900, fontWeight + 100)`
  when active, and `Translate { y: -1 }`.

**Removed:** all the left-side compensation from the previous layout — `leadSlotPad`,
`firstNumeralMetrics`, `firstWsId`, `firstNumeralActive`, `trailPadNominal`, and the
`Translate` that used them. The special labels now follow the logo directly at the normal
`itemGap`, and there is no `specialGap - trailPadNominal` correction left.

## 4. Special-workspace labels (`Music` / `System` / `Communication`)

- `font.pixelSize: 17` (was 16), `Transform y` removed.
- **Added `height: root.wsSlotH` + `verticalAlignment: Text.AlignVCenter`.** This is a
  font-independence fix: as plain top-aligned `Text`, their vertical position depended on
  the font's line height, so switching font family moved them ~4px off the numerals.
  Measured cap-centre 17.0 → 19.0, now matching the numerals at 18.5.
- Labels now sit immediately after the logo at `itemGap`, because the numerals moved to the
  bar centre. Their x is therefore determined by the logo only, not by the workspace window.

---

## 5. Right cluster order

Current order: `shield → cup → bluetooth → wifi → battery → clock`.

Reordered on request (was `shield → wifi → bluetooth → cup`). Blocks were moved verbatim —
widths, colours, hover, and click handlers unchanged.

Separators measured 26–28px, i.e. effectively `itemGap` (25) + side bearing.

---

## 6. Removed from the right side (not requested, part of the optimization pass)

- Power-profile glyph + `profileGlyphs` + `profile` + `profileGlyph()`
- `color` `Behavior` (`StateGlyph` component) — `fadeMs` is now defined but unused.

---

## 7. Clock

- `spacing: 22` (was 6), `anchors.verticalCenterOffset: 2` (was `yDefault`).
- Split into three `Glyph`s: `"MMMM"` (wordSpacing -3), `"dd"` (wordSpacing -3), `"HH:mm"`.
- **`ShellSettings.barDateFormat` is no longer used** — the format is hardcoded in those
  three items. Worth flagging if that setting should still do something.

---

## 8. Glyphs

- Logo `\uf303` → `\uf385`.
- Charging bolt `\uf0e7`, shield `\uf132` unchanged.
- Pause/hold glyph in the battery is currently **`\uF06C`, which renders as a leaf**
  (Nerd Font `fa-leaf`), not a pause. The intended pause was `\uF04C` (`fa-pause`).
  **Still unfixed.**

---

## 9. Active-window tile (left)

A `WsLabel` after the special labels, `width: root.winTileW` (260) and
`elide: Text.ElideRight`, so a long title can never move anything. Verified: the text's
left edge stays at x = 375 for every class/title seen.

`WsLabel` is one shared component (`Glyph` + `wsLabelSize` + slot height + vertical
centring) used by **both** the special labels and the tile, so family, weight and size
cannot drift apart. This includes `Desktop`. Measured on the bar: label and tile cap
heights and baselines are identical (both `top 14, bottom 25`).

| State | Shows | Colour |
|---|---|---|
| Workspace has windows | focused window's class (or `class — title` if `winTileShowTitle`) | `fgMid` |
| Workspace has no windows | `Desktop` | `fgDim` |
| Has windows, focus unresolved | empty string, slot still reserved | `fgDim` |

- **Empty check** is `tileWindowCount === 0`, never `activeToplevel === null` (that
  property is always null on this build).
- **Special workspaces:** when one is open, the tile describes `special:<name>` instead of
  the normal workspace behind it.
- **The tile is driven by raw events, not by the object graph.** `services/WindowState.qml`
  owns the event records, shared by the tile and workspace overview. This is the fix for
  "newly opened apps are not detected". Measured on this build:
  - A window opened while the bar is running frequently **never** gets a populated
    `lastIpcObject` — it stays at zero keys indefinitely while the window is plainly on
    screen. Reading `lastIpcObject.class` therefore yields nothing for exactly the windows
    that matter.
  - A closed window can leave a **ghost toplevel** in the workspace list with that same
    empty payload, so `Object.keys(lastIpcObject).length` cannot distinguish live from
    dead either. Filtering on it hid real, newly opened windows.
  - `openwindow` carries `<address>,<workspace>,<class>,<title>` and is the only reliable
    source for the class. `closewindow` and `movewindow`/`movewindowv2` keep the record
    set honest, `windowtitlev2` updates titles, and `workspacev2` / `activespecial` say
    which workspace is being described.
  - Records live in `WindowState.records` (`address -> {cls, title, ws}`). `activewindowv2` supplies
    the focused address, with a single-window fallback before the first event.
- **Startup seed:** windows open before the bar starts never emit `openwindow` and may also
  have an empty `lastIpcObject`, so one `hyprctl clients -j` runs at startup and merges
  into the shared records. It is a single shot, not a poll; the only timer in the bar remains
  `wsHideTimer`.
- `Hyprland.activeToplevel` measured **null even with an obvious focus** on this build, and
  `activated` / `focusHistoryID` are stale, so neither is used at all now.

## 10. Dead code removed

- `lowIcon` — a disabled `Glyph` inside the battery cell (`visible: false` with the real
  condition commented out). Its blink `SequentialAnimation` and `Scale` transform could
  never run, so the whole block went. The low-battery indication that *does* work is the
  fill colour + blink on the `fill` rectangle, which is untouched.
- `fadeMs` — defined on the root but never read; its consumer went with `StateGlyph`.
- `barDateFormat` — the setting, `defaultBarDateFormat`, the `dateFormats` allow-list and
  `clampFormat()`. The clock binds its format directly, so nothing read the property. The
  now-orphaned `"barDateFormat"` key was also deleted from `state/shell-settings.json`, and
  the save/load/reset paths no longer mention it.

Removal was verified with a full restart (`Configuration Loaded`, no scene warnings), a
full-screen capture of the bar, and the open/close cycle of the window tile. The settings
file is byte-identical after a load, so nothing rewrites it spuriously.

---

## Split into modules/bar files

`Bar.qml` was one 696-line file. It is now the layout plus config (221 lines), with
six siblings in the same directory:

| File | Holds |
|---|---|
| `WorkspaceState.qml` | occupancy, `focusedId`, `startId`, the shared `specialName`, `wsVisible`, workspace reveal connections and the single hide timer (`Scope`) |
| `WindowTileState.qml` | the tile's focused-window model, reading from `services/WindowState.qml` (`Scope`) |
| `ChargeLimit.qml` | the sysfs `FileView` and the toggle `Process` (`Scope`) |
| `LeftCluster.qml` | logo, special labels, window tile |
| `RightCluster.qml` | shield, caffeine cup, `StatusCluster`, clock |
| `WorkspaceNumerals.qml` | the centre numerals |
| `services/WindowState.qml` | shared raw-event window records, focus/special state, and one-shot startup client seed (`pragma Singleton`) |

## Workspace overview

`modules/overview/Overview.qml` uses the shared `WindowState.records` model. The workspace
you are on is one large tile in the middle of the screen. A strip along the top holds the
workspaces you are not on, then the occupied configured special workspaces at its right-hand
end. The panel is opened with `qs ipc call overview toggle` (bound to `Super+Tab`).

**Every size is written for 1920x1080 and scaled to the monitor.** `Overview.qml` has one
reference (`designWidth`/`designHeight`) and two factors, `widthScale` and `heightScale`,
with `across(px)` and `down(px)` helpers; `WorkspacePreview` takes the same factor as
`uiScale` and scales its own label, padding and type through `px()`. The reference is the
monitor (`screen.width`/`screen.height`), deliberately not this surface: the surface is 38 px
shorter than the screen because the bar reserves its strip, so scaling by `height` would shrink
every size by 3.5% on the very monitor the numbers were chosen on.

The scale is 1.0 here, so the layout is unchanged, and that was checked rather than assumed:
strip 58..167, centre 216..1011 at 1415 px before and after. The derivation was then exercised
by pointing the reference at 1280x720 (a 1.5x factor at this resolution) and measuring - strip
top 68 (20 -> 30), band 164 (110 -> 165), centre top 305, centre 1196 wide - every value
exactly 1.5x and matching the formulas.

Sizes that stay at 1 px, because scaling a hairline border or the 1 px inset around a capture
would show seams rather than improve anything.

The centred tile is sized from the space left over, not from a constant: it takes the
largest 16:9 frame that fits between the strip and the hint, still capped at
`previewAreaWidth`. It measured 1415 x 796 frame (+28 label) at 1920x1080, and the rule is what
makes the tile and the strip negotiate instead of collide:

- `centreArea` is anchored to `stripRow.bottom + centreGap` (20) and
  `parent.bottom - hintReserve` (40), with the hint at `bottomMargin: 14`. The tile is centred
  in that area, so if the strip grows the tile moves down and shrinks instead of overlapping
  it. Measured by parking a window on the music special: the strip grew taller, the tile's top
  moved down and its width dropped, with no overlap.
- The tile is height-bound, so the only real size knob is the strip band: 1 px of band gives
  up 16/9 px both of strip tile width (since the tiles are 16:9 themselves) and of centred tile
  width. `stripFrameHeight` is fixed at 110 rather than derived from the strip's width, and the
  band is cropped (`fit: "cover"`) rather than letterboxed, so the strip stays short instead of
  pushing the centre down.
- Measured progression at 1920x1080: 620 x 348 with a constant centre, 1142 x 642 with the
  first fit-to-space rule, 1249 x 702 after tightening the margins to 20/40, and 1415 x 796
  after shortening the band from 231 px to 138 px. The band at 110 also made the special tile
  match the normal tiles exactly; it used to be 203 px tall and hang 26 px below them.
- 1415 is near the ceiling for this arrangement: the 1500 width cap would need a 78 px band
  (a 50 px frame), which is too thin to read. Trimming the remaining margins buys single
  digits - the 20 px gap and 40 px hint reserve are all that is left.
- `currentWidth()` reads `centreArea.height` inside the binding, so the dependency is live.

**A strip preview's width comes from its height**, not from the space left over: the band is
110 tall, so a tile is 110 x 16/9 = 195 px. It used to divide `previewAreaWidth` between the
tiles, which gave 361 x 110 - a 3.3:1 bar, wider than any window it showed, and a size that fell
out of spare space rather than out of the design. Measured after the change: four tiles at 195 px
each (borders at 541, 736, 755, 950, 969, 1164, 1183, 1378), and the special tile following the
same rule so it still lined up with them - back when the strip had special tiles at all; see "The
strip is only normal workspaces" below.

Two consequences worth knowing. The strip no longer fills the screen width - it is 837 px wide
across four tiles and centred, which is what a 16:9 set of that height amounts to. And the rule
stays a fit: with enough workspaces open, `min(natural, available / count)` shrinks them together
instead of letting the row run off the edge.

The special tile used to keep its own fixed size and sit on the strip's top line, because the
"SPECIAL" caption above it was removed, which is what had pushed it 26 px lower. It is gone now.

Nothing is preselected on open: the centred tile already is the workspace you are on, so an
Enter on it would only re-focus it.

**The centred tile is frozen at the workspace the overview opened on.** `openedNormalName` is
captured in `openOverview()` and drives both the big tile and which workspaces the strip holds,
so selecting another workspace never moves the live capture: measured pixel-identical across a
selection change. That is what makes the division of labour work - the strip is the choice, the
centre is where you still are.

**A workspace key selects while the overview is up.** Hyprland runs its binds before the key is
offered to any surface (`InputManager.cpp`: `Keybinds::mgr()->onKeyEvent(...)` sets
`passEvent = false` on a match) and nothing in that path looks at layer-surface keyboard focus,
so `WlrKeyboardFocus.Exclusive` cannot suppress a bound chord: Super+N would switch the
workspace behind the overlay. The decision therefore lives in the bind itself, in
`hypr/modules/keybinds.lua`: `overview_open()` queries `hl.get_layers({ namespace =
"quickshell:workspace-overview" })` for a mapped surface (verified 1 while open, 0 while shut)
and either sends `qs ipc call overview workspace N` or the plain focus dispatch. Nothing is
spawned in the normal case; one `qs` process (~10 ms) is spawned only for a key pressed while
the overview is open.

`Overview.qml` exposes that as `IpcHandler.workspace(name: string)`. Parameter types are
required - an untyped parameter is dropped from the handler and the call fails with
"Function not found". It works in both states: open selects, closed dispatches immediately,
which covers the 120 ms window where the surface is still mapped but `overviewOpen` is false.
Selecting the number of the open-time workspace puts the selection on the centre tile (Enter
then closes without switching); a number with no tile, like an empty workspace, is ignored.
The physical chord cannot be exercised here: `wtype`'s virtual keyboard is flagged and
Hyprland skips binds for it, so the keybind path is verified by testing the predicate and the
callback body in Hyprland's own Lua (`hyprctl eval`) plus the IPC calls it makes.

**The switch is dispatched after the surface hides, and it has to be.** Sending the
`hyprctl` call from the key handler lost a race: closing drops the layer's keyboard grab, the
previous window takes focus back, and that restore dragged the workspace back with it. With a
620 px centre it usually won; with the 1142 px live capture teardown is slower and it failed
6 times out of 6. Parking the command in `pendingSwitch` and running it 100 ms after
`surfaceVisible` goes false (so ~220 ms after the key, the overlay is already gone) measured
6 out of 6. Escape parks nothing, so it still closes without switching, and reopening before
the timer fires flushes the pending switch rather than dropping it.

Previews are live window captures (`modules/overview/LivePreview.qml`), with the window
class label kept over the content. The centred tile is always capturing; in the strip only
the selected preview does, and every other preview takes one frame when the overview opens
and holds it (`live: false`, measured at 0% CPU). Their size on screen is much smaller than
the capture, and `constraintSize` does not shrink a toplevel capture, so each live view costs
a few percent of a core here.

Closed costs nothing, and that is worth stating precisely because `top` rounds it to 0% and a
snapshot taken just after a close still shows the open figure. Measured from
`/proc/<pid>/stat` over 12-20 s samples: **0 ticks closed** (~0.1-0.3 voluntary wakeups/s, the
Qt event loop asleep) and **about 10% of one core open**, rising to 13.4% while a strip tile is
selected and is capturing as well - the cost tracks the number of live views, not their area. The capture views are destroyed on close with
the surface, so nothing keeps a frame request alive afterwards.

Measurement notes, because each of these cost an hour to find:

- `captureSource` must be the Wayland toplevel (`Hyprland.toplevels[n].wayland`). Passing
  Hyprland's own toplevel object logs `Capture source set to non captureable object` and
  paints black forever.
- `Hyprland.toplevels` is the only source that carries both the address and that handle.
  `ToplevelManager` has the handle but no address, so it cannot be joined to a record.
  The address is the same string `WindowState.records` is keyed by (no `0x`), and the list
  is empty for about a second after start, which only leaves the placeholders showing.
- **A `ScreencopyView` that is alive when a layer surface unmaps segfaults this build.**
  Reproduced on every close (SIGSEGV in `QQuickWindow` teardown, same tick as the hide),
  with `live: true` and with `live: false`, and avoided by destroying the views first. A
  single 50 ms frame between destroying the views and hiding the surface was enough; the
  overview uses 120 ms. That is why `Overview.qml` keeps `surfaceVisible` and gates every
  preview model on `overviewOpen`: the surface outlives the open state so the captures
  can go first. Closing must not simply set `visible: false`. The centred tile is a
  one-item repeater for the same reason - an `Item` with `visible: false` would keep its
  capture view alive, and that tile is the one view that is always live.
- Flipping `live` from false to true on an existing view does restart capture, so
  selection can follow without rebuilding the delegates.

`ScreencopyView` stretches its texture to fill the item, so each preview is sized to the
source aspect inside its cell: "contain" for the normal row (nearly 16:9, so the bars are a
few pixels), "cover" for the short special row, which would otherwise letterbox into a
narrow strip.

Rules that came out of doing it:

- The three state objects are `Scope`, not `QtObject`: `Scope` has a `children`
  default property, so the `Timer`/`Connections`/`FileView` children work, and it
  is reload-aware.
- A file that sets `Layout.fillHeight` / `Layout.alignment` on its own root needs
  `import QtQuick.Layouts` **in that file**. Missing it fails at load with
  "Non-existent attached object", not at lint time (`qmllint` reported 0 errors).
- The clusters use the same property names as the old `root.*` (`fg`, `itemGap`,
  `yDefault`, …), so the moved QML body stayed almost verbatim.
- `Glyph` is duplicated per cluster on purpose, matching `StatusCluster.qml`:
  inline components cannot cross files, and a shared style object would be a
  different design change.
- Clicks are emitted as signals from `RightCluster` and handled in `Bar.qml`, so
  the cluster keeps no state.
- Verification was ink-cluster geometry (positions within ±1 px, widths within
  ±1 px) plus masked pixel diffs; exact pixels are useless because the
  right-anchored cluster takes a sub-pixel offset from the live battery width.

## The morph

The overview's windows fly into their true places in the centre tile on open and back out on close.
The technique is forced by the platform: a layer surface cannot move real windows, and no
Hyprland plugin is loaded here, so the flight is carried by **ghosts** - a copy of each window's
own `ScreencopyView` drawn at the window's real screen rect, animated in x/y/width/height to the
rect it occupies in the tile. Both ends are the window's own aspect - the tile scales the whole
workspace uniformly - so the linear interpolation never distorts the image and the ghost lands
exactly on the capture the tile draws.

Rejected along the way: one frozen `grim` screenshot scaled as a composite (not per-window, and
it captures gaps and wallpaper), a hyprexpo-style compositor plugin (C++ rebuild, and it cannot
target this tile), and moving the real windows into place (destructive, apps re-layout, has to
be restored).

**The ghosts, not the tile, are what animate.** `MorphGhost.qml` is one flying window;
`WorkspacePreview.windowRect(address)` returns where one window's capture lands inside the tile,
and the delegate positions itself from that same call, so the destination is the capture rather
than an approximation of it. The builder reads the tile's own `shownAddresses` rather than asking
Hyprland again, so the copies are exactly the windows that are drawn - same four-window cap, same
stacking order. Over four windows the rest keep the plain crossfade.

**A preview is a true miniature of the workspace, not a grid of cells.** Each window used to be
fitted into its own cell - a column for the strip, 2x2 for the centre - so every window filled its
box whatever its real size. That made a 700x500 floating window look exactly like a maximised one,
and it drew the tile's border around whichever box the windows were packed into. Now the tile is
the workspace: `Overview.workspaceArea` is the monitor minus what the bar reserves (`0,38
1920x1042` here), `WorkspacePreview` maps that area into its frame with **one uniform scale**, and
each window is a rect at `area origin + (window rect - area origin) * scale`. A tiled window fills
the frame the way it fills the screen; a floating one is small and wherever it actually floats;
the border is the workspace edge in both cases, so a single small window no longer drags the frame
down to its own size. `windowRect(address)` is the one place that decides the rect, and both the
delegate and the morph read it, so the copy flies to what the preview draws by construction.

The frame takes the workspace's aspect (1920:1042 = 1.843, not 16:9) for the centre tile and the
strip, so there is no letterboxing between the frame and the layout inside it - the frame edge is
the usable edge of the screen. `grid`, `cellColumns`, `cellRows`, `cellBounds()` and `cellRect()`
are gone; the packing arithmetic they held was the only thing that could disagree with the
compositor.

Measured with a tiled 1880x1012 window and a floating 700x500 one at `900,300`: the tile frame
is **1467x796 at 227,216** (aspect 1.8430, the workspace's 1920:1042), and the preview drew the two
windows at **1436x773 at 242,224** and **534x382 at 915,416**. Against the same transform applied
by hand - `frame origin + (window rect - area origin) * 0.76406` - every edge is within **0.8 px**,
the aspects are 1.8577 and 1.3979 against the windows' 1.8577 and 1.4, and the whole frame is
within **3.94 mean pixel difference** (90th percentile 8.0) of the desktop's usable area downscaled
to the same size. The flight's model reported the same rects: open ghosts
`from 20,10 1880x1012 -> 226,39 1469x791` and `from 900,262 700x500 -> 913,236 547x391` before the
final layout pass, `242,186 1436x773` / `915,378 535x382` after it, and the close reversed exactly.

Two consequences worth knowing. Stacking is now visible, so `stackOrder()` sorts by Hyprland's
`focusHistoryID` (0 is focused) and the delegate paints in that order - a floating window over a
tiled one looks the way it does on the desktop. And the four-window cap now keeps the four windows
focused most recently (`addresses.slice(-4)`), not the four furthest back, because the list arrives
back to front.

**A special workspace that is showing is part of the current tile.** Hyprland does not switch to
a special workspace when you toggle it - it draws it *above* the normal one and keeps reporting the
normal workspace as active (`hyprctl activeworkspace` says `4` while `monitors -j` says
`specialWorkspace: special:music`). The overview read only the active workspace name, so the centre
tile showed workspace 4 with the Spotify window that was covering most of the screen missing from
it - while the same window sat in the strip's Music tile. The miniature claimed to be the screen and
was not.

`Overview.centreAddresses` is now the frozen workspace's windows followed by the showing special's
(`showingSpecialName`, from `WindowState.activeSpecialName`). Appending is the whole rule: specials
are a layer above normal windows, and a preview paints back to front, so the special lands on top
exactly as it does on the desktop. The rects come from the same `hyprctl clients` query, so the
special is a true-size miniature too - measured with Spotify floating at `192,127 1536x864` on
screen, its preview edges landed at **373/1547 by 284/944**, against the transform's predicted
**373.7/1547.3 by 284.0/944.2**. The flight follows without knowing anything about specials: it
reads `shownAddresses`, so the copy opens `192,89 1536x864 -> 374,246 1173x660` (surface
coordinates) and closes on the exact reverse. Nothing is drawn for a special that is hidden, and
with none showing `centreAddresses` is just the workspace's windows, as before.

The name of the showing special was also seeded wrong. `WindowState` took it from
`Hyprland.focusedMonitor.lastIpcObject.specialWorkspace` in `Component.onCompleted`, and that object
is empty that early - the same staleness that once cost the flight 38 px. So a shell started while a
special was open believed none was showing, and only a toggle (which fires `activespecial`) fixed
it; the change above would have done nothing in exactly the case it exists for. It now comes from a
one-shot `hyprctl monitors -j`, with the event still covering every later toggle.

**The flying frame is the workspace frame.** On open it leaves from the workspace's own edge
(`workspaceBox()`, which is the whole surface on this setup) and shrinks into the tile; on close it
expands back out. It is no longer the union of the windows: that made the border snap to a small
floating window's size on the way out, which read as the frame belonging to the window instead of
to the workspace. `unionRect()` went with it.

**The flight is built from the tile's settled geometry, not its first frame.** Two things settle
after the surface maps: the surface's own width and the monitor query, which change the tile's
width (and so its height, and the content scale), and - this was the damaging one - the strip row's
laid-out height. The row used to be the tile's anchor, so before its delegates existed the tile sat
138 px higher than it finally drew. Measured on a cold open: the copies were built for a tile at
y=40 (`destination y=48`) while the tile settled at y=178 (`destination y=186`), so the copies and
the border landed on a layout the previews were not drawn in. That is now structural rather than
patched: `stripBandHeight` is reserved from the same lists that populate the row
(`otherNormalItems` / `specialItems`), `centreArea` anchors to `parent.top` with
`stripTopMargin + stripBandHeight + centreGap`, and the tile is in its final place on the first
layout pass. Measured after: the first build already has the settled y, and the last build before
the flight starts reports `tile=1467x796`, `destY=186` - the same numbers the close builds.

The size can still settle for a pass or two (a cold open measured `1415x796 -> 1467x768 ->
1467x796` as the surface width and the monitor's aspect arrived), so `buildOpenGhosts()` rebuilds
while the flight has not started and `sameFlight()` suppresses a rebuild whose rects did not move,
which keeps the captures from restarting for nothing. All of it happens before `playLead` expires,
so nothing moves on a stale rect.

**An empty workspace's flight waits for the window list, not for an empty tile.** With the copies
built from the tile's own addresses, a build that ran before `WindowState` had its startup client
list looked exactly like an empty workspace: no ghosts, so the frame-only flight began and the
overview crossfaded with no morphology at all. `WindowState.seeded` is now set when the startup
`hyprctl clients -j` has been applied, and `buildOpenGhosts()` only starts a ghostless flight when
the list is known and the workspace really has nothing on it. Otherwise it waits for the delegates
to re-ask, with `openFallback` still bounding the wait.

The strip's special tile follows the same aspect as the normal tiles (`stripFrameHeight *
workspaceAspect` instead of `* 16 / 9`), so a row that mixes them - which is the normal case - has
one tile shape rather than two that differ by 7 px.

**An empty workspace flies the frame, in both directions.** With no windows there are no copies,
and both paths used to stop there: `beginOpenFlight()` was called without ever calling
`beginFrame()`, and `closeWarmup` went straight to `finishClose()`. So the tile's border popped in
and popped off at its final rect while every populated workspace flew it in and out. The frame is
now built for the flight even when there is nothing inside it - in `beginOpenFlight()` and
`beginCloseFlight()` when no frame is up yet - and `morphFrameLanded()` ends the flight itself when
`morphGhosts` is empty (finishing the close, or stopping the landing cap on open) instead of
waiting for a copy that never lands. Measured on the running shell, empty ws2 produced the same
`FLIGHTSTART` lines as a populated one: open
`from 0,0 1920x1042 to 227,178 1467x796 instant=false tail=false`, landing on `226,177 1469x797`;
close `from 227,178 1467x796 to 0,0 1920x1042 instant=true tail=true`, landing on
`1,1 1917x1041`. A 1880x1012 tiled window (ws4), the 1536x864 floating code-oss (ws3) and the
Music special over ws4 all report those two lines in the same session, on the same 350 ms
`windowsMove`, so the four cases are one animation. A frame-only close also cannot be rebuilt
underneath: `buildCloseGhosts()` returns once `morphPlaying` is true, so a geometry query that
answers late cannot reset the flight.

**The flight's origin has to come from `hyprctl`, not the cached monitor object.** Hyprland
reports window rects in screen coordinates and the ghosts draw in surface coordinates, so every
window rect needs the surface's offset subtracted. That offset is the monitor's reserved top zone
(the bar), because the surface maps directly under it. `Hyprland.monitorFor(screen).lastIpcObject`
cannot supply it: it is a snapshot taken on a monitor event, and it was measured holding
`reserved: [0,0,0,0]` at the moment the overview opened while `hyprctl monitors -j` reported
`[0,38,0,0]`. The result was every copy drawn 38 px too low - starting below its window on open
and landing below it on close, with the title bar visibly doubled at the seam. `monitorQuery`
re-reads `hyprctl monitors -j` at each open and close, `applyMonitors()` computes
`surfaceOrigin = monitor.xy + reserved.xy`, and `monitorsFresh` makes the flight wait for that
query as well as the client list - the two are fetched together by `refreshWindowGeometry()`, so
neither is applied against a stale other. Measured after the fix: ghost model
`o=0,38`, window A `20,10` in surface space (48 on screen), and a landed close frame best-aligns
to the desktop at shift `0,0` for all three windows.

**Previews and copies draw at the window's own opacity.** Hyprland draws every window at
**70%** over the wallpaper - the rule is `opacity = "0.7 override"` in `hypr/modules/rules.lua`,
rewritten by `hypr/scripts/opacity.sh`. A preview is a capture of the window's *surface*, which is
always fully opaque, so the overview used to show a solid window where the desktop shows a
translucent one: measured, a flat `#808080` window read **128** in the tile and **93** on the
desktop. The flight made it worse - the copy is stacked on the window it is a copy of, and 70%
over 70% composites to 91%, so removing the copy on the landing frame stepped the window from
**117.9 to 93.0** in one frame.

`LivePreview` now takes `contentOpacity`, and the overview supplies it from that rule. Hyprland
exposes no query for a rule's opacity (`hyprctl clients -j` has no such field, and
`decoration:active_opacity` is the default the rule overrides), so `Overview.onRawEvent` re-reads
`rules.lua` on `configreloaded` - the event `opacity.sh`'s `hyprctl reload` ends with - and takes
the first `opacity = "x override"` in the file, the same occurrence that script's `sed` edits. A
failed read falls back to **1.0**, which is exactly the pre-change look, so a broken read cannot
make the overview darker. Measured after: tile **93.0**, desktop **93.0**.

The copy also hands back before it is removed: `MorphGhost.handOff` fades the closing copy out over
the last 15% of the trip, so the pixels are the window's again by the final frame. Measured on the
close, the copy/window region walks **93.5 -> 93.0** instead of stepping down from 117.9, and the
landing frame is identical to the desktop. Opening needs none of this: its copy lands on the tile,
which is the same 70%, and `ghostFade` already dissolves it there.

A tile sits on the frame's `#090909`, not on the wallpaper, so the match is exact for a dark
wallpaper (as here) and slightly darker than the desktop over a bright one.

**Previews downscale through a mipmapped layer.** `ScreencopyView` draws its capture with one
bilinear tap (`QSGTexture::Linear` in view.cpp) and a dmabuf texture cannot have mipmaps of its
own, so a capture drawn smaller than itself is point-sampled. With the true-size layout the centre
tile resamples very little - a maximised 1880x1012 window lands at 1436x773, 1.31x down - but the
strip draws the same capture in a 203x110 frame, ~9x down, and that is where a single bilinear tap
turns into aliasing. `LivePreview.qml` renders the capture into an offscreen `layer` sized
`fitWidth x fitHeight x detail` and scales that item down: `layer.mipmap: true` builds a mip chain
and `layer.smooth: true` (default false = nearest) enables linear filtering, so the minification is
a box average rather than a point sample. A custom shader was rejected - it duplicates what the
scene graph already does, and the layer costs one offscreen pass. `detail` is the capture's native
width over the width it is drawn at - so usually between 1 and 2 now - capped at 4, and live and
static share the cap: with four live previews on screen, 2x (4.5 MB a layer) and native (7.6 MB)
both measured 16-17% of a core, while the native cap looked crisper, so capping lower only loses
texels. `layer.live: root.live || !root.hasFrame`
lets a static preview cache while still waiting for its first frame - without it the layer caches
the empty state and the preview never appears.

**A static preview cached the frame before it was painted.** Only the selected strip tile (and
the centre tile) keeps capturing; the rest stop after their first frame, which is what makes them
free. Measured, every unselected strip tile was **completely blank** - mean interior brightness
4.9 and 9.4 against the same tiles' 22-40 when selected - while the windows behind them were alive
on hidden workspaces, so the capture itself was fine.

The cause was ordering, not capture: `ScreencopyView.hasContent` turns true on the frame the
buffer arrives, and `layer.live` was gated on `hasFrame`. So the offscreen layer was told to cache
on the very frame the first capture landed - one frame *before* that capture had been drawn into
the layer - and the cached texture was the empty one. Nothing repainted it afterwards, because a
cached layer is not re-rendered. Selecting the tile set `live: true`, which re-ran the layer and
made it paint, which is why the tile appeared only while selected.

`LivePreview.painted` now separates the two: `layer.live` stays true until 200 ms after
`hasFrame` (40 ms when `fadeIn` is off, for ghosts), so the frame is composited into the layer at
least once before it is cached. Measured after: both strip tiles 18.4 / 17.7 std dev on interior
luminance, identical across four open/close cycles, and the special row's Spotify tile paints too.
The cost did not move - the five previews in that test still read **15% of one core** while the
overview sat open and **0%** closed, and a cached layer is cached a fifth of a second later than
before, not never.

**The timing is Hyprland's, not this repo's.** `services/Motion.qml` queries
`hyprctl -j animations` at start and again whenever Hyprland emits `configreloaded`, and the
flight uses the `windowsMove` leaf - the animation for a window changing rect, which is exactly
what a ghost is doing. There is no `windowsMoveOut`, so opening and closing both use it; the
`Out` counterparts only exist for the In/Out pairs (`windowsIn`/`windowsOut`,
`layersIn`/`layersOut`). On this machine `windowsMove` is **350 ms** with the `new` curve
(0.2, 1.0, 0.5, 1.0). Hyprland's values are read rather than copied so that editing
`hypr/modules/animations.lua` and reloading changes the overview too, without a `qs` restart.

18 ms per window is kept so a stack lands as a sequence; it is not from Hyprland, which has no
per-window stagger. The scrim still leads the flight, but it is timed from the **toggle**, not
from the frame the ghosts are ready. That distinction was a bug worth 40 ms: the lead used to
start once every ghost had its first frame, so the setup time - the `hyprctl clients` query and
the first captures, 39 ms measured - was added to the lead instead of overlapping it, and motion
began 102 ms after the key. The scrim now ramps from the mapping frame and `beginOpenFlight`
only waits out whatever is left of the 60 ms (`playLead`), so motion starts at 51-67 ms.

The scrim is still 60 ms into its 110 ms ramp when the copy first moves, which is the same
margin as before, and it deliberately does not adopt a leaf: it would otherwise sit dark for the
length of a slow `windowsIn`.

Three properties of the source were measured, because each is easy to get wrong:

- **Speed is deciseconds.** 8.0 is 800 ms, not 8 ms. `hyprutils` computes
  `progress = (elapsed_ms / 100) / speed`, so duration is `speed * 100`.
- **Leaves inherit.** An unconfigured leaf reports `overridden: false`, speed 0 and an empty
  bezier; `Motion.resolve()` walks leaf -> parent -> global (`windowsMove` -> `windows` ->
  `global`) rather than trusting the single entry.
- **`bezierCurve` needs six numbers.** `easing.bezierCurve: [x0, y0, x1, y1]` loads, lints and
  runs **linear** without a word. `Easing.BezierSpline` wants control 1, control 2 and the
  endpoint: `[x0, y0, x1, y1, 1.0, 1.0]`. Verified by animating a property and comparing the
  sampled progress against an independent CSS cubic-bezier evaluation - identical to within
  0.001 after the first frame, where the difference is sampling offset.

The refresh policy was checked as well: with `windowsMove` changed live to speed 1.0 through
`hyprctl repl`, the flight kept flying 350 ms (no polling), and the reload that followed logged
a fresh read. An unreadable Hyprland falls back to the pre-existing 240 ms `OutCubic` rather
than to a guess.

Measured on this machine, one window on the current workspace:

| Moment | Open | Close |
|---|---|---|
| asked | - | 0 ms |
| tile added / geometry read | 0 ms | +5 ms |
| ghosts built | +28 ms | +6 ms |
| flight begins | +46 ms | +26 ms |
| first motion frame | +110 ms | - |
| landed / finished | - | +267 ms |

(Those were the figures before the timing came from Hyprland and before the scrim started on
the mapping frame; the open row "first motion frame" is now **+51 to +67 ms**, measured over
three runs as +51/+67/+67, and the closing flight starts at +26 ms as before.)

With the duration coming from Hyprland the flight itself is measured at **353 ms** (open) and
**352 ms** (close), from the play timestamp to the last landing. Four windows on one workspace
landed at +353, +384, +401 and +417 ms - the 18 ms stagger plus one frame of timer granularity,
each on its own true rect. `landingTimeout` is derived, not fixed: duration + three
staggers + 130 ms, so it cannot cut a flight short when Hyprland's speed changes.

Open waits for every ghost's first frame (`ghostFrameReady`), which is what makes the copies
appear already at their windows instead of popping in mid-air. Close builds the reverse flight
while the tile is still showing, then drops `overviewOpen` on the frame the flight begins - the
ghosts start on the rects the tile was drawing, so the swap is invisible - and hides the surface
after the last ghost lands. Both directions fall back to the plain crossfade: `openFallback`
(180 ms), `ghostTimeout` (160 ms) and `closeWarmup` (130 ms) all end the flight if a frame, the
geometry or the tile never arrives.

Three things this cost, worth keeping:

- **`toplevel.lastIpcObject` is `{}` on this build.** Quickshell's toplevel exposes it and it is
  empty, so the window rects come from `Process { command: ["hyprctl","clients","-j"] }`, read
  at open and again at close because windows can have moved or resized in between. The query is
  one frame; the flight waits for it.
- **`mapToItem` refuses the `PanelWindow` root.** `centrePreview.mapToItem(root, ...)` fails
  with `Could not convert argument 0 from Overview_QMLTYPE_0(...) to const QQuickItem*`. The
  mapping target has to be `morphLayer`, the plain `Item` the ghosts live in.
- **A ghost must not be gated on `visible: ready`.** An unrendered item never captures, so
  waiting for a frame to show the ghost deadlocks it and the overview just appears. The ghost
  stays renderable; the `LivePreview` inside hides itself until `hasFrame`, and `fadeIn: false`
  stops the first frame from fading in over the identical real window.
- **The flight layer must not be a child of `keyboardFocus`.** That item is
  `visible: overviewOpen`, and a close clears `overviewOpen` on the first frame of the flight.
  `morphLayer` used to sit inside it, so the reverse flight animated correctly and was drawn
  while invisible: the close read as an instant cut, while a probe showed four ghosts going from
  progress 0 to 1 in 350 ms. It is a sibling of `keyboardFocus` at the surface root now, `z: 40`.
- **`fadeIn` was declared in `LivePreview` and never read.** Every preview ramped its first
  frame in over 140 ms whatever the caller asked for, so a ghost starting exactly on top of the
  identical real window was translucent on the frames where it had to be indistinguishable. The
  `Behavior` on opacity now uses `duration: root.fadeIn ? 140 : 0`.

**The flight is frame-paced, not timer-paced.** Under `QSG_RENDER_LOOP=basic` every animation
advances on a ~16 ms timer, so on this 144 Hz panel the whole shell ran at 60 fps and the
front-loaded `new` curve covered half its travel in two or three visible steps - which read as
"the shrink does not match the frame rate". Measured on the same 350 ms linear animation:
`basic` 16 ms median step, `windows` 16 ms, `threaded` 7 ms. `threaded` also measured 6 ms
steps in the live overlay. The launch flag in `hypr/modules/startup.lua` is therefore
`threaded`; reverting it to `basic` brings the 60 fps quantization back. No crash under the new
loop: six open/close cycles, then three with four windows on the workspace, no `ScreencopyView`
teardown fault, closed still 0% of a core.

CPU is unchanged by the morph itself: the ghosts are the same capture views the tile already
runs, alive for a quarter of a second. Measured from `/proc/<pid>/stat` over 5 s samples under
the old 60 fps loop, **10.8% of one core** with three live windows open and **0.2% closed**,
against the ~10% baseline before it. At 144 fps the same measurement is **14.0% open and 0.0%
closed** - 2.4x the frames for 1.3x the CPU, because the capture views, not the repaint, are
what costs. Ghosts are destroyed with the previews before the surface unmaps, like every other
capture view - the close flight ends 120 ms before the hide, which keeps the unmap crash rule
intact.

**What a flight actually costs.** Measured as `/proc/<pid>/stat` ticks over the first 400 ms of
each flight, five runs each, on a workspace with four windows at 144 Hz: **open 90 ms of CPU
(median), close 80 ms**, against 0% while the overview sits idle. Both flights are therefore about
a tenth of a second of one core for a 350 ms animation, and the close is not the expensive half.
The cost is the captures, not the motion: a close on an empty workspace is 30 ms (tearing the
surface and chrome down), one window 50 ms, four windows 80 ms - roughly 17 ms per flying window,
paid once when the ghost is built, not per frame.

The close ghosts keep `live: true`, so the copy shows the window's content on the frame it lands
on. That is free here: freezing them measured 70-80 ms against 80-90 ms live, inside one 10 ms
tick. Captures arrive on damage, and a window does not change during a 350 ms flight, so live and
frozen cost the same. There is no cheaper variant worth taking, and `live: false` for the open
ghosts is only there because they start on a window that is moving into the tile.

## The tile border in flight

The tile's border used to have no animation at all. `WorkspacePreview` draws it as part of the
tile, so it appeared at full strength on the frame the tile was created and vanished on the frame
`beginCloseFlight` dropped the tile - a pop in and a blink out around windows that took the whole
350 ms flight. A frame burst showed the border fully drawn at +172 ms while the ghosts were still
travelling, and gone at close start while they were still expanding.

It is now a fourth flying element (`MorphFrame.qml`), with the ghosts' duration, curve and no
stagger, so the border and the copies are one interpolation and cannot drift apart. Its ends are
the **workspace frame** on both sides - `workspaceBox()`, the whole surface here - and the tile's
own frame rect (label excluded). Not the envelope of the flying windows: with true-size previews
that envelope is exactly the workspace for a maximised window, but for a single small floating one
it collapsed to the window's own box, which made the border look like it belonged to the window and
snap on the way out. Every ghost's from- and to-rect lies inside the workspace frame and both use
the same curve, so the frame encloses every window for the entire trip - measured over one open:
55 samples, 0 enclosure violations, both starting on the identical window rect.

The hand-offs are exact, which is why neither direction flickers:

- **Open** lands exactly on the tile's border rect, in the tile's own colour and width, so the
  tile takes its border back on that frame with no seam. The tile suppresses its own border while
  the frame owns it - from the mapping frame, not just from the flight - so the border never
  appears and then leaves to become the flying one. The frame materializes over 110 ms, because
  there is no border around a real window (`borderSize` is 0) for it to start as.
- **Close** is built while the tile is still up, at the tile's border rect, so it replaces that
  border one-for-one (same colour, same width, same rect); the tile is dropped on the first motion
  frame while the frame starts from the same place. It expands back to the workspace frame and
  dissolves over the last 35%, so it ends as a highlight rather than a line blinking off.
- The frame mirrors the tile's selected state (`fg`, 2 px when the centre is selected) as well as
  its idle state (`fgMid`, 1 px), so selecting the centre does not change the line under it.

**The first open after a launch was building from an unlaid-out tile.** Measured: the tile was 2 px
wide when the ghosts were first built, because the surface had no size yet; the ghosts were
measured against it and flew to a 1x1 rect at the surface origin. `buildOpenGhosts` refuses a tile
whose frame is not taller than its label, and the centre delegate re-asks on its own width, height
and y changes, so the build waits a layout pass instead of baking the wrong rects in. The strip
row's height was a second, separate source of a stale rect - covered above, where it is now
reserved from data rather than read back from the row. Both races are in the ghost build, not the
frame; the first went unnoticed because every early flight measurement was taken after the first
open.

### A workspace with no windows could not be reopened

With the overview centred on a workspace that has no windows there is nothing to fly, so a close
runs without `beginCloseFlight` - the only place that used to lower `overviewOpen`. `finishClose`
cleared the ghost state and hid the surface but left `overviewOpen` true, so the next toggle took
the **close** branch again: the surface was already gone, there was nothing to build, and the
overview never came back. From the outside the first open and close looked right and every key
after that did nothing, which reads as the whole overview breaking.

Reproduced by opening and closing once on an empty workspace and watching the state: after the
close it reported `open=true vis=false phase=` and the toggle went to `closeOverview` again.
`finishClose` now lowers `overviewOpen` and `scrimShown` itself, so the no-flight close path
leaves the same state as a flown one. Empty workspace and an occupied one both cycle 3/3 after
the fix.

## The strip is only normal workspaces

The specials were a column of tiles after the normal row: two cropped window cells over `#090909`,
each filling half the tile. That had three costs. The crop cannot be a true-size miniature, so a
special tile showed a zoomed fragment of its window rather than where and how big it is. It drew no
wallpaper, because a crop has no geometry to place one against. And the same special appeared twice
while it was on screen - once in the strip and again inside the centre tile, since the centre tile
had started including the showing special in `centreAddresses`.

Now the strip is `otherNormalItems` only. Everything that existed to serve the special tiles went
with them: `specialItems`, `specialWidth`, `specialGap`, `specialLabelHeight`, the `selectedSpecial`
selection kind, `selectFirst()` and the up/down arrow jumps that moved between the two kinds, and
the width reservation in `stripTileWidth()` (which is now just `min(natural, available / normals)`).
Selecting a workspace is the strip's only job: `selectableItems` is `otherNormalItems`, and
`commitSelection` has two branches, centre and normal.

What a special does now is what the request described: if it is **showing**, it is part of the
current desktop, so it appears in the centre tile above the workspace's own windows
(`centreAddresses`); if it is hidden, it appears nowhere. The centre tile's label is still the
workspace - the special is drawn on top of it, not instead of it - and the tiles in the strip are
the workspaces you are not on, unchanged otherwise.

Measured with ws2 empty and the Music special showing: the strip drew `I / III / IV` for the three
other occupied normals and no Music tile, while the centre tile (`II`) drew Spotify at
`192,127 1536x864` through the usual transform - left edge 376, top edge 279 against the predicted
373.7 / 284.0 within the capture's 1 px cells - over the wallpaper. Four open/close cycles put the
frame at exactly `216..1011 x 227..1693` every time, the strip identical across them to a mean of
0.08, no log errors and no new core.

## The preview's background is the wallpaper

A preview draws each window from its capture, and a capture is opaque. Hyprland draws the real
window at the opacity from the rule (`0.7`), so the tile has to composite it over what the desktop
composites it over - and a flat `#090909` is not that. Over a bright wallpaper every tile read a
shade too dark, which is the one part of "the tile should look like the screen" that no amount of
geometry work could fix.

`WorkspacePreview` now draws the wallpaper first, under the windows, through the same transform as
everything else: the monitor is a rect in the tile's coordinates (`monitorSize * contentScale`) and
the frame clips it, so the visible part is the workspace area and the crop stays one piece of maths
with the windows. The image is the one the compositor is displaying, so the mapping was measured
against the desktop rather than assumed: with a 5376x3072 (1.75) image on a 1920x1080 (1.778)
monitor, a centred crop to cover the **monitor** scored **0.36** mean per-channel difference, a
plain stretch 6.82, and a crop fitted to the workspace band instead of the monitor 4.74. So it is
`PreserveAspectCrop` over the monitor rect - which is also what awww does.

`sourceSize` is set to the monitor size, not left at the native size. It is a bounding box, and Qt
scales to fit inside it *preserving aspect* - measured through a throwaway Quickshell config:
`Qt.size(600, 400)` on a 5376x3072 image gives 600x343, while `Qt.size(600, -1)` gives the full
5376x3072, because `-1` disables the scaling entirely rather than meaning "auto". So both
dimensions are always given, and the texture is capped at the size the screen itself uses instead
of 16.5 megapixels. `mipmap: true` because the strip draws the same texture into a 203 px frame, a
9x step down, where a single bilinear tap aliases.

Measured with the overview on workspace 4 and the same frame captured with the layer forced off:
the tile's mean difference from the desktop it depicts fell from **7.79 to 2.29** (the previous
figure was 3.94), and the static right-hand panel from **5.24 to 0.85**. The bands the windows do
not cover at all - the 15 px margins - went from 21-38 off to 0.0-0.2, which is the wallpaper
being exact. Idle CPU with the previews open measured **12.2%** of one core, and **9.0%** once the
special tiles were gone (baseline before the wallpaper was 14.6%), and 0% closed; four open/close
cycles left the tile region identical (mean 0.00), with no new `qs` core.
`awww` is queried once per open, next to the two `hyprctl` queries the flight already makes, so a
wallpaper switched by a keybind is picked up by the next open; there is no watcher and nothing runs
while the overview is closed.

The mapping was then checked against the compositor itself, with the windows layer forced off for
one run so the tile was wallpaper and nothing else: it scored **0.75 mean** against the cover awww
draws from the same file, which is the resampling difference and no placement error at all (a best
alignment search found its minimum at `dx 0, dy 0`). On a normal open the error at the tile's edge
is the frame border itself - the preview draws one where the desktop has none - so the wallpaper
comparison has to exclude that row: doing so gives 0.5-0.8 over the bands no window covers.

The border had to move for this. `frame` used to carry the border itself, and a Rectangle paints its
own border before its children, so the wallpaper - drawn over the frame's whole rect - hid the line
completely (measured: the tile's edge pixels went from a 1 px `fgMid` border to 0). It is a
`frameBorder` overlay declared after the windows now, so it paints last; after the fix the frame's
four edges land on exactly `216..1011 x 227..1693` on every open.

One limit worth knowing. The wallpaper is the *only* thing behind the windows: Hyprland's shadows
and rounded corners are not drawn in the preview, and `dim_inactive` (0.5) still sits on top of the
0.7 rule, so an unfocused window reads ~0.727 rather than 0.7.

## Traps / environment notes

- **`XDG_DATA_HOME` is overridden** in the agent shell
  (`/home/zenlytic/.freecode/native/data`), which hides `~/.local/share/fonts`. Always run
  font checks as `env -u XDG_DATA_HOME fc-match ...` or results lie.
- Font gotchas found: `"Geist"` not installed (silently → Noto Sans);
  `"Jetbrains Mono"` does not exist (→ Noto Sans Mono); Jost's family is literally
  `"Jost*"`. Installed and usable: Lato, Montserrat, Cormorant Garamond, Public Sans,
  Inter, Archivo, JetBrainsMono Nerd Font.
- The bar hot-reloads on file save — no restart needed. Find the live instance with
  `hyprctl layers | grep quickshell`.
- Test copies stack at y=42, 84, … and **`grim -g` region captures are unreliable here** —
  capture full-screen with `grim` and crop with PIL instead. A notification or window can
  bleed into the band; confirm the band is clean before measuring.
- **`qmllint` is NOT a clean signal in this environment.** Standalone it cannot resolve the
  singletons/imports, so it reports ~37 warnings, ~25 of which are `[unqualified]` and
  several `[missing-property]` for properties that definitely exist (`ShellSettings.barItemGap`,
  `AppState.caffeine`, …). HEAD already had 35 of these. Treat only *new* categories as real.
  Do not read "0 warnings" as a pass.
- Braces balance matches after every edit; check with a quick
  `{`/`}` count on comment- and string-stripped source.

## Open / unverified

1. Hold glyph is a leaf (`\uF06C`) — should be `\uF04C`.
2. Percentage `font.pixelSize: 14` while surrounding text is 16 — user's choice, not ours.
3. Charging bolt is 14px inside a 12px cell, so it overflows the cell border by design.
4. Special-workspace state is driven by the `activespecial` raw event only. The monitor's
   `lastIpcObject.specialWorkspace` carries the name but does **not** re-notify on a
   toggle (measured), so it is used only to seed the initial value. A missed
   `activespecial` event would leave the tile describing the wrong workspace.
5. The window tile shows the class only (`winTileShowTitle: false`). Class names are
   lowercase (`brave-browser`, `code-oss`), which is what Hyprland reports; prettifying
   them was not requested.
6. `winRecords` is rebuilt from events, so a window that opens while the bar is *not*
   running is only known if the startup `hyprctl clients -j` still lists it. Fullscreen
   or layer-shell games that never appear in `clients` would be invisible to the tile.
7. Closing the focused window of several can blank the tile for one event until
    `activewindowv2` names the window that inherits focus. Not observed as a visible
    flash on this machine.
8. The morph is written for one monitor. `surfaceOrigin` is the focused monitor's
   reserved top and the ghosts live in this surface's coordinates; a second output has
   not been tested, and neither has a workspace whose windows span two outputs.
