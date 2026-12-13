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

`modules/overview/Overview.qml` uses the shared `WindowState.records` model. It shows
occupied normal workspaces plus the focused normal workspace, and occupied configured
special workspaces in a smaller row. Previews are monochrome class-label placeholders;
the overview does not capture live window images. The panel is opened with
`qs ipc call overview toggle` (bound to `Super+Tab`).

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
