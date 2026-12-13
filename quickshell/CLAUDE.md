# CLAUDE.md — Quickshell bar handoff

Owner: zenlytic — Hyprland 0.57.2 (Lua config), CachyOS/Arch, single 1920×1080 `eDP-1`.
Written: 2026-12-07. Read this before touching `modules/bar/Bar.qml`.

Everything below was measured on this machine. Where the docs or intuition disagree with
this file, this file won.

---

## 1. What this is

`~/.config/quickshell/` holds a live desktop shell. `shell.qml` is the entry point and is
just:

```qml
import "modules/bar"
import "modules/overview"

ShellRoot {
    Bar {}
    Overview {}
}
```

`modules/bar/Bar.qml` is the bar's entry point and layout (221 lines): config knobs,
the three state objects, and the `RowLayout` that places the clusters. There is **no**
`OpBar.qml` — the earlier "optimised replacement" plan was never created; the
optimisation was folded into `modules/bar/Bar.qml` directly.

Adjacent files:

| File | Role |
|---|---|
| `modules/bar/Bar.qml` | the bar's entry point: config, the three state objects, and the layout (221 lines). |
| `modules/bar/LeftCluster.qml` | logo, enabled special-workspace labels, focused-window tile. |
| `modules/bar/RightCluster.qml` | charge-limit shield, caffeine cup, `StatusCluster`, clock. |
| `modules/bar/WorkspaceNumerals.qml` | the centre numerals and their reveal/fade. |
| `modules/bar/WorkspaceState.qml` | workspace occupancy, focus, `startId`, and the numeral reveal timer (a `Scope`). |
| `modules/bar/WindowTileState.qml` | the focused-window tile model, reading shared records from `services/WindowState.qml`. |
| `modules/overview/Overview.qml` | full-screen occupied-workspace overview, opened through Quickshell IPC. |
| `modules/overview/qmldir` | registers the local `Overview` type imported by `shell.qml`. |
| `modules/bar/ChargeLimit.qml` | conservation-mode sysfs read and the toggle command (a `Scope`). |
| `components/` | holds `StatusCluster.qml`, the battery / wifi / bluetooth cluster, shared with the lock. |
| `services/` | holds `ShellSettings.qml`, `AppState.qml`, `Look.qml`, `Colors.qml`, and shared `WindowState.qml` singletons. |
| `services/qmldir` | declares the service singletons. Required: a `pragma Singleton` reached by a directory import needs a qmldir, and Quickshell honours a hand-written one and disables its own synthesis for that directory (verified in the log). |
| `services/ShellSettings.qml` | singleton holding `barItemGap`, `barSpecials`, and `dashboardKeepAliveMs`. Persists to `state/shell-settings.json`. |
| `state/shell-settings.json` | runtime values; written temp+rename. |
| `docs/BAR-CHANGES.md` | detailed change log, ground-truth table, traps. **Read it too.** |
| `services/AppState.qml` | owns caffeine so the System settings page stays in sync. |

---

## 2. Workspace overview

`modules/overview/Overview.qml` is toggled by `Super+Tab` through
`qs ipc call overview toggle`. The main row includes occupied normal workspaces and always
includes the focused normal workspace. Occupied Music, System, and Communication special
workspaces appear in a smaller row below. Workspace records are shared with the bar through
`services/WindowState.qml`; this singleton owns the raw Hyprland events and one startup
`hyprctl clients -j` seed.

The previews are monochrome placeholders labeled with window classes, not live screenshots.
Use arrows or HJKL to move selection, Up/Down to switch rows, Enter or click to switch, and
Escape or a click outside to close.

---

## 3. Bar layout

```
logo   Music  System  Communication   <window tile>   …gap…   IV V VI   ♥ ⌭ ᛒ ᯤ 80% ▮   Dec 07 12:32
└──────────── left cluster (left-anchored) ────────┘         └ numerals ┘   └── right cluster (right-anchored) ──┘
                                                                (centred)
```

- One `RowLayout` fills the bar; a `Layout.fillWidth` spacer pushes the two clusters apart.
  Nothing is positioned by chaining off a neighbour's edge.
- The **numeral row is not in that layout**. It is a sibling `Item` (`wsCentre`) anchored
  `centerIn: parent` with `z: 1`, so it cannot shift anything when it appears.
- Left order: `logo → special labels → window tile`.
- Right order: `shield (charge limit) → caffeine cup → bluetooth → wifi → battery% + cell → clock`.

Current ground truth:

| Thing | Value |
|---|---|
| Bar height | 38px |
| Body font | `Archivo`, 15px at the current `Look.barScale` |
| Special-label / tile font | shared with the bar body text |
| Numeral font | `"Noto Sans"`, 15px at the current scale |
| Logo font | `"Noto Sans Mono"`, 23px at the current scale |
| Logo glyph | `\uf385` (CachyOS) |
| `fg` / `fgMid` / `fgDim` | `#ffffff` / `#b5b5b5` / `#707070` |
| `wsSlotW` / `wsSlotH` / `specialGap` | 36 / 22 / 20 |
| `maxWorkspaces` / `wsCount` | 10 / 3 |
| `winTileW` | 260 |
| Volume | **removed entirely** — do not re-add |

---

## 4. Features and how they actually work

### 3.1 Centre numerals, revealed on switch

- `wsCount` slots of `wsSlotW` px, sliding window around `focusedId`, clamped to
  `1..maxWorkspaces`.
- Hidden by default: `opacity: 0`, `visible: opacity > 0`.
- Fade **in** `wsRevealMs` (150), fade **out** `wsFadeMs` (150) after `wsHoldMs` (1500) of
  no change, driven by one restartable `wsHideTimer` (`workspace.wsVisible`).
- Reveal is triggered by `poke()` in `WorkspaceState.qml` from **raw events**, not from
  `onFocusedIdChanged`, so startup does not flash the row.
- Slot `x` animates (`240ms OutCubic`), which is what makes the window slide.
- Active = `fg` + weight `fontWeight+100`; busy = `fgMid`; empty = `fgDim`.

### 3.2 Window tile (left)

Fixed width `winTileW` (260), `elide: Text.ElideRight`, so a long class can never move the
special labels. Shows the focused window's **class** (`winTileShowTitle: false`).

| State | Shows | Colour |
|---|---|---|
| Workspace has windows | focused class | `fgMid` |
| Workspace has no windows | `Desktop` | `fgDim` |
| Windows but focus unresolved | `""`, slot width kept | `fgDim` |

Special workspace open → the tile describes `special:<name>`, not the normal workspace
behind it.

**This is event-driven and that is not an accident.** See §4 — the obvious implementation
does not work on this build.

### 3.3 Right cluster

- Battery: percentage `Glyph` then a hand-drawn cell (`Item` with outline `Rectangle`, fill
  `Rectangle`, nub `Rectangle`). Low battery (<15%, not charging) = red fill + blink.
  Charging bolt 14px inside a 12px cell by design.
  - `charging` is **state === Charging only** — `PendingCharge` deliberately does not count
    (UPower reports it when held at the limit; counting it hid the hold glyph).
  - `suspended` = charge limit on **and** plugged in **and** not charging → shows the hold
    glyph. It used to test a guessed 80–85% window, which missed the real hold point (79%).
- Wifi glyph picked from `wifiGlyphs` by signal strength; data from `Quickshell.Networking`
  (no `nmcli` polling).
- Caffeine cup owned by `AppState`.
- Clock: three `Glyph`s — full month name, `dd`, `HH:mm`, from `SystemClock`.

---

## 5. The traps that will cost you a day

These are measured, not guessed. Do not "simplify" past them.

**Hyprland is driven by a Lua config.** `hyprctl dispatch` fails. Use:

```sh
hyprctl eval 'hl.dispatch(hl.dsp.focus({ workspace = 3 }))'
hyprctl eval 'hl.dispatch(hl.dsp.workspace.toggle_special("music"))'
hyprctl eval 'hl.dispatch(hl.dsp.window.close({ window = "address:0x..." }))'
hyprctl eval 'hl.dispatch(hl.dsp.exec_cmd("kitty --title X"))'
```

**`Hyprland.activeToplevel` is always `null`** on this build, even with obvious focus.
`toplevel.activated` and `lastIpcObject.focusHistoryID` are stale. All three are unusable.

**`lastIpcObject` is unreliable in both directions.** A window opened while the bar is
running frequently **never** gets it populated (measured: zero keys for minutes while the
window is on screen). A closed window can leave a **ghost toplevel** in the workspace list
with the same empty payload. Consequences:

- You cannot read the class from `lastIpcObject.class`.
- You cannot filter ghosts with `Object.keys(lastIpcObject).length > 0` — that also hides
  real, newly opened windows. (This mistake was made once already.)

**`services/WindowState.qml` uses raw events.** The bar tile and overview share the same
records rather than maintaining separate copies:

| Event | Payload | Use |
|---|---|---|
| `openwindow` | `<addr>,<workspace>,<class>,<title>` | **only** reliable class source |
| `closewindow` | `<addr>` | drop record |
| `movewindow` / `movewindowv2` | `…,<name>` (name is **last** field) | re-key by workspace |
| `windowtitlev2` | `<addr>,<title>` | title updates |
| `activewindowv2` | `<addr>` | focused address |
| `workspacev2` / `activespecial` | `<id>,<id>` / `special:<name>,<monitor>` | which workspace |

Records live in `WindowState.records` (`address -> {cls, title, ws}`), keyed by **workspace
name** (equals the bare id for normal workspaces). Windows open before Quickshell starts
never emit `openwindow`, so **one** `hyprctl clients -j` runs at startup and merges into the
records. That is a single shot, not a poll.

**`focusedWorkspace` does not change when a special workspace opens.** `activespecial` is
the only live signal. The monitor's `lastIpcObject.specialWorkspace` carries the name but
does **not** re-notify on toggle (measured), so it only seeds the initial value.

**QML gotchas hit here:**
- `Connections` handlers calling helpers need the target object to have an `id`.
- Only **one** `onFocusedIdChanged` and one `Component.onCompleted` per object; a second
  fails with `Property value set multiple times`.
- Hot-reload stalls after edits. Restart the process instead of trusting the watcher.

---

## 6. How to run and verify

```sh
# restart (kill, then relaunch detached)
for p in $(ps -eo pid,args | grep -E '^\s*[0-9]+ qs$' | awk '{print $1}'); do kill $p; done
sleep 4
env -u XDG_CONFIG_HOME XDG_CONFIG_HOME=/home/zenlytic/.config \
    QSG_RENDER_LOOP=basic QS_ICON_THEME=Papirus \
    setsid nohup qs > /tmp/opencode/bar.log 2>&1 < /dev/null &
sleep 10
sed 's/\x1b\[[0-9;]*m//g' /tmp/opencode/bar.log | tr -d '\000' \
  | grep -aoE '(Configuration Loaded|caused by[^\x02\x0c]{0,140}|WARN scene[^\x02\x0c]{0,130})'
```

Success is **`Configuration Loaded`** with no `caused by` and no `WARN scene`.

```sh
# visual check — full screen, then crop with PIL
grim /tmp/opencode/bar.png
python3 -c "from PIL import Image; Image.open('/tmp/opencode/bar.png').crop((0,0,1920,46)).save('/tmp/opencode/bar_v.png')"
```

**Do not use `qmllint` as a pass/fail.** It cannot resolve the singletons and emits ~35
pre-existing warnings, many about properties that definitely exist.

**`grim -g` region capture is unreliable here.** Always full-screen + PIL crop.

**Quickshell must be restarted, not hot-reloaded,** after most edits. Also kill any probe
`qs -p /tmp/opencode/...` instances before capturing — they stack at y=42, 84, … and bleed
into the bar band.

**The bar is transparent.** Text brightness in a capture follows whatever is behind it.
Measure on a dark backdrop or you will "discover" a colour bug that does not exist.

**`XDG_DATA_HOME` is overridden** in the agent shell, hiding `~/.local/share/fonts`. Run
font checks as `env -u XDG_DATA_HOME fc-match …`.

**Test windows must survive the agent shell.** A plain backgrounded `kitty` dies with the
shell. Use:

```sh
systemd-run --user --collect --unit=x1 --setenv=DISPLAY=:0 kitty --title probe
```

and close with `hl.dsp.window.close({ window = "address:0x…" })`.

---

## 7. Testing checklist

Run these after changes to `WindowState.qml` or `WindowTileState.qml`:

1. Focus an **empty** normal workspace → tile reads `Desktop`.
2. Open an app there → class appears **immediately**.
3. Close it → `Desktop` returns.
4. Two windows, different classes → focusing each swaps the tile.
5. Move a window to another workspace → class follows it.
6. Open a special workspace → tile shows `Desktop` if empty, else its window.
7. Put a window in the special, close it → `Desktop` again.
8. **Restart the bar** with windows already open → seeded class still shown.
9. Open the overview → only occupied normal/special workspaces appear, plus the active normal workspace.
10. Move a window between normal and special workspaces → its preview follows the move.
11. Escape closes without switching; Enter and click switch to the selected workspace.

Steps 1–3 and 8 are the ones that regressed before; they are the important ones.

---

## 8. Known open items

1. Hold glyph is a leaf `\uF06C`; it should be `\uF04C`.
2. Battery percentage is 14px while surrounding text is 16 — owner's choice, leave it.
3. Charging bolt overflows the 12px cell by design.
4. `activespecial` is the only special-workspace signal. A missed event leaves the tile
   describing the wrong workspace.
5. Tile shows raw lowercase classes (`brave-browser`, `code-oss`) — as reported, not prettified.
6. Fullscreen/layer-shell games that never appear in `hyprctl clients` are invisible to the tile.
7. Closing the focused window of several can blank the tile for one event until
   `activewindowv2` names the successor. Not observed as a visible flash.

Recently resolved: centred numerals, tile font unified with the labels via `WsLabel`,
newly-opened-app detection (event-driven tile), and removal of `lowIcon` / `fadeMs` /
`barDateFormat` dead code.

---

## 9. Style expectations from the owner

- Match the surrounding hand-written style; no new frameworks or helper files for small
  things.
- One timer only (`wsHideTimer`, in `WorkspaceState.qml`). Do not add polling timers.
- No `Canvas` for things a `Rectangle` can do.
- Fixed widths beat shifting layout: a long string must never move the left cluster.
- Comments explain *why* a non-obvious choice exists — several exist because the obvious
  version was measured and failed.
- Verify visually with `grim`, not with lint.
