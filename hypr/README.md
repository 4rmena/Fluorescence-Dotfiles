# Hyprland config (Lua)

Hyprland's Lua config, split into one entry point plus small single-purpose modules.
`hyprland.lua` is the only file Hyprland loads; everything else is pulled in with
`require(...)`.

- Settings reference: <https://wiki.hypr.land/Configuring/>
- Lua config API: `hl.config`, `hl.env`, `hl.curve`, `hl.animation`, `hl.window_rule`,
  `hl.layer_rule`, `hl.bind`, `hl.monitor`, `hl.dispatch`, `hl.dsp.*`, `hl.on(...)`

---

## File tree

```
~/.config/hypr/
├── hyprland.lua              entry point: only require() calls, no settings of its own
├── README.md                 this file
│
├── modules/                  every setting lives here, one concern per file
│   ├── programs.lua
│   ├── environment.lua
│   ├── startup.lua
│   ├── decorations.lua
│   ├── misc.lua
│   ├── animations.lua
│   ├── monitors.lua
│   ├── rules.lua
│   ├── keybinds.lua
│   └── specialworkspaces.lua
│
├── scripts/                  shell helpers called from binds, startup and hypridle
│   ├── idle/                 gate.sh (AC/battery guard) + dim.sh (dim/restore)
│   ├── lock/                 lock.sh, relock.sh, numlock-fix.sh (lock/suspend cycle);
│   │                         lock.sh.old / relock.sh.old are backups of the previous
│   │                         scripts (lock.sh.old is what the kill switch runs)
│   ├── opacity.sh                             
│   ├── screenshot-area.sh    
│   └── refresh-rate.sh       AC vs battery refresh-rate switching
│
├── shaders/
│   └── oled.frag             screen shader: fades near-black to pure black
│
├── hypridle.conf
├── xdph.conf
└── .vscode/
    └── settings.json         the only Lua language-server config: stubs library +
                              hl global + lowercase-global disabled
```

## Adding a new module

### 1. Create the file

```lua
-- modules/workspaces.lua
-- One concern: named workspace niceties and their keybinds' helper data.

hl.config({
    workspace = {
        -- ...settings
    },
})
```

A module usually returns nothing: it is loaded for its side effects (its `hl.*`
calls). Return a table only when another module needs to read data from it.

### 2. Register it in `hyprland.lua`

Add one line in the right position, with a comment if the position matters:

```lua
require("modules.workspaces")
```

Put it before `keybinds` if binds depend on it, before `startup` if `hl.env`-like,
and after `programs` if it reads `mainMod` or `terminal`.

### 3. Check it loaded

```bash
hyprctl configerrors          # must print nothing
hyprctl -j binds | python3 -c 'import json,sys; print(len(json.load(sys.stdin)))'
```

The second command prints how many binds are loaded; compare it with the number
before your change and check it moved by exactly the binds you added or removed.

`hyprctl configerrors` only reports load-time failures — a module that loads but
sets nothing is silent. Confirm the actual effect with `hyprctl getoption`:

```bash
hyprctl getoption general:gaps_in
hyprctl getoption decoration:rounding
```

> Gotcha: `hyprctl dispatch '...'` test output can be echoed back by
> `hyprctl configerrors`. If an error mentions `hl.dispatch`, it is your own probe,
> not the config. Filter with `hyprctl configerrors | grep hyprland.lua`.

### 4. Track the path

`~/.config` is the git repo and there are no symlinks: the files under
`~/.config/hypr/` are the live files, so an edit is live on the next start with no
copy or link step. If the file is new, `git add` it — `git status` will show it as
untracked.

---

## Anatomy of a module

Four shapes cover everything in this config:

**1. Plain settings** — `input.lua`, `misc.lua`

```lua
hl.config({
    input = { kb_layout = "us" },
})
```

**2. Side-effecting API calls** — `environment.lua`, `animations.lua`, `rules.lua`

```lua
hl.env("MOZ_ENABLE_WAYLAND", "1")
hl.curve("easeOut", { type = "bezier", points = { {0.0, 0.0}, {0.58, 1.0} } })
hl.window_rule({ match = { class = ".*" }, opacity = "0.7 override" })
```

**3. Hook registration** — `startup.lua`

```lua
hl.on("hyprland.start", function()
    hl.exec_cmd("hypridle")
end)
```

**4. Exported table + helpers** — `animations.lua`, `specialworkspaces.lua`, `monitors.lua`

```lua
local M = { special = { open = { ... } } }

function M.apply(leaf, p)
    hl.animation({ leaf = leaf, enabled = p.enabled, speed = p.speed,
                   bezier = p.bezier, style = p.style })
end

return M
```

The consumer does the importing:

```lua
-- in keybinds.lua
local specials = require("modules.specialworkspaces").specials
for name, spec in pairs(specials) do
    bind(spec.key, run("hyprctl dispatch 'require(\"modules.specialworkspaces\").toggle(\"" .. name .. "\")'"))
end
```

Note the dispatch string repeats the module path. If you rename an exported module,
grep for the old name — `require` calls, dispatch strings and
`scripts/refresh-rate.sh` all embed it.

---

## Where does a setting go?

| You want to change… | Edit |
|---|---|
| terminal, browser, IDE, `mainMod` | `programs.lua` |
| an environment variable | `environment.lua` |
| an app started with Hyprland | `startup.lua` |
| keyboard layout, mouse speed, touchpad, cursor | `input.lua` |
| gaps, borders, blur, shadow, rounding, dim, shader | `decorations.lua` (**only** here) |
| `general.layout`, dwindle split behaviour | `decorations.lua` |
| logo, splash rendering, session-lock restore/xray | `misc.lua` (**only** here) |
| animation curves and speeds | `animations.lua` |
| monitor modes, positions, scale | `monitors.lua` |
| float/placement rules | `rules.lua` |
| window opacity | the `SUPER + O` picker (`opacity.sh`); it edits the **first** `opacity = "... override"` line in `rules.lua`, so keep the base rule first |
| a keybind | `keybinds.lua` |
| a scratchpad app or its toggle key | `specialworkspaces.lua`, plus a matching `special_float(...)` in `rules.lua` |
| a shell helper | `scripts/` (lock/suspend scripts in `scripts/lock/`) |

`decorations.lua` is the single owner of `general.*`, `decoration.*`, `render.*` and
`dwindle.*`; `misc.lua` is the single owner of `misc.*`. Setting those in another
module does not error — the later file just wins, and the result depends on load
order. Keep them in one place.

---

## Keybinds

`mainMod` is `SUPER` (set in `programs.lua`). Everything below lives in
`keybinds.lua` unless noted. Tunable values (resize step, float sizes, zoom limits,
script paths) sit in the `CONFIG` table at the top of that file.

**Apps and shell**

| Keys | Action |
|---|---|
| `SUPER + Space` | rofi launcher (`menu`) |
| `SUPER + Return` | terminal (kitty) |
| `SUPER + B` | browser (brave) |
| `SUPER + /` | IDE (code) |
| `SUPER + E` | yazi in kitty |
| `SUPER + V` | clipboard history (cliphist via rofi); press again to close |
| `SUPER + O` | opacity picker |
| `SUPER + SHIFT + C` | `/usr/bin/freecode` |
| `SUPER + ALT + L` | lock screen |
| `SUPER + TAB` | workspace overview (Quickshell) |
| `SUPER + W` | wallpaper picker (Quickshell) |

**Windows**

| Keys | Action |
|---|---|
| `SUPER + Q` | close window |
| `SUPER + F` | fullscreen |
| `SUPER + ,` | toggle float, centred at 80% x 80% of the monitor |
| `SUPER + .` | toggle float, centred at 42.5% x 39% of the monitor |
| `SUPER + H/J/K/L` | focus left/down/up/right |
| `SUPER + SHIFT + H/J/K/L` | move window |
| `SUPER + CTRL + H/J/K/L` | resize by 80px per press (repeats) |
| `SUPER + left-drag` / `right-drag` | move / resize with the mouse |

**Workspaces**

| Keys | Action |
|---|---|
| `SUPER + 1…9, 0` | go to workspace 1…10 |
| `SUPER + SHIFT + 1…9, 0` | move window to workspace 1…10 |

While the overview is open, the plain number keys move the overview's selection
instead of switching workspace (the bind checks for the `quickshell:workspace-overview`
layer).

**Special workspaces** (table in `specialworkspaces.lua`)

| Keys | Workspace |
|---|---|
| `SUPER + M` | `music` — Spotify |
| `SUPER + C` | `communication` — Discord |
| `CTRL + SHIFT + Escape` | `sysmon` — btop |

**Screenshots and recording**

| Keys | Action |
|---|---|
| `Print` | full screen → `~/Pictures/Screenshots/<epoch>.png` + clipboard |
| `SHIFT + Print` | region → `~/Pictures/Screenshots/<date>.png` + clipboard + notification |
| `SUPER + SHIFT + S` | region → clipboard only |
| `SUPER + CTRL + S` | full screen → clipboard only |
| `SUPER + R` | start/stop screen recording (gpu-screen-recorder, 60fps, saved in Videos) |

**System and zoom**

| Keys | Action |
|---|---|
| `SUPER + SHIFT + E` | exit Hyprland |
| `SUPER + scroll down/up` | cursor zoom out/in, 0.5 per notch (clamped 1.0–1.5) |
| `SUPER + keypad -/+` | cursor zoom out/in, 0.3 per press (clamped 1.0–1.5) |

**Hardware keys** (also work while locked): brightness up/down (5%), volume up/down
(5%), mute, and play/pause, next, previous via playerctl.

---

## Adding a special workspace

They are data, not code. Add an entry to the `specials` table in
`specialworkspaces.lua`:

```lua
local specials = {
    music = {
        key  = mainMod .. " + M",
        apps = {
            spotify = { match = { { class = "Spotify" } }, command = { "spotify" } },
        },
    },
}
```

The module generates the window rules from this table, and `keybinds.lua` turns each
`key` into a bind automatically — no second edit needed. Get the class name with
`hyprctl clients` while the app is open.

Add a matching `special_float("name", "Class")` call in `rules.lua` if you want the
window floated, centred and sized to 1536x864 instead of tiled. The two lists are
independent — a `specials` entry without a `special_float` works, it just tiles.
Removing an entry from `specials` does **not** remove its `special_float` rule; check
both when deleting a workspace.

The reverse also exists today: `code-oss` has a `special_float` rule but no special
workspace, so every VS Code window floats and centres.

---

## Adding a keybind

All binds go in `keybinds.lua`, which wraps `hl.bind` in `pcall` so one bad key string
does not kill the rest of the config. Static binds plus the workspace and
special-workspace loops make up the full set, so after a change use the bind-count
command from "Check it loaded" to confirm the total moved as expected.

```lua
bind(sup("Return"), run(terminal))
bind(sup("ALT + L"), run("~/.config/hypr/scripts/lock/lock.sh"))
```

`sup(x)` prepends `mainMod` (`SUPER`), and `run(cmd)` wraps a shell command in
`hl.dsp.exec_cmd`. Bind scripts by absolute or `~` path — the working directory of a
dispatched command is not the config directory.

If a bind silently does nothing, check the reload output: the `pcall` prints
`keybinds.lua: skipped bind '...'` with the parser's reason. Keep the cheat sheet
above in sync when you add or change a bind.

---

## Idle behaviour

`hypridle.conf` holds the timers; the scripts under `scripts/idle/` decide whether
each one acts. Every listener is wrapped in `gate.sh`, which reads
`/sys/class/power_supply/ADP0/online` and only runs the command if the power state
matches its first argument (`ac` or `battery`). That is how one config expresses two
different schedules.

| Timeout | AC | Battery |
|---|---|---|
| 120s | — | dim to 10% |
| 300s | dim to 10% | lock |
| 330s | — | screen off |
| 600s | — | suspend |
| 900s | lock | — |
| 930s | screen off | — |

`dim.sh dim` saves the current brightness (`brightnessctl -s`) and drops to 10% only
if it is currently above 10%; `dim.sh restore` restores the save and clears the flag.
That guard is what keeps the two dim listeners (battery at 120s, AC at 300s) from
overwriting each other's saved value: after the first dim the screen sits at exactly
10%, so a second `dim` does nothing. Both `on-resume` handlers call `restore`; the
first removes the flag, so the second is a no-op. This relies on `brightnessctl set 10%`
landing on exactly 10% on this panel (checked with `brightnessctl -m`); recheck it if
the panel changes.

Lock and sleep go through `loginctl lock-session`, which hypridle turns into
`lock_cmd` (`scripts/lock/lock.sh`). On battery the 300s timer locks, and suspend at
600s locks again through `before_sleep_cmd`; the second lock is harmless because
`lock.sh` holds a flock and a duplicate launch exits immediately. After resume,
`after_sleep_cmd` turns the display back on and runs `relock.sh`.

To add another power-dependent timer, copy a listener and pass `ac` or `battery` as
`gate.sh`'s first argument. `gate.sh` is `exec`-based, so there is no wrapper process
left behind.

---

## Lock flow

Locking is done by a Quickshell lock screen, started by `scripts/lock/lock.sh`.
Entry points: `SUPER + ALT + L`, hypridle's `lock_cmd`, and `relock.sh` after resume.

`lock.sh` runs these steps in order:

1. **Kill switch.** If `~/.config/quickshell/lock/.use-old` exists, it runs the saved
   previous script (`lock.sh.old`) instead, or launches the legacy lock directly if
   that copy is missing. Create the file to revert with no edit; delete it to return
   to the new lock. This check comes before everything else on purpose, so no guard
   below can block it.
2. **One lock at a time.** It takes a flock on `$XDG_RUNTIME_DIR/samaritan.lock`
   (the same file name the legacy lock used). If another lock holds it, the script
   exits 0. If the runtime dir is unusable it goes straight to the legacy lock.
3. **Preflight.** It checks that `lock/shell.qml` and both `StatusCluster.qml` paths
   (`components/` and `lock/`) are readable files; if any is missing it uses the
   legacy lock. `qs -p ""` would silently start a second bar and a broken import
   would show nothing at all, so a missing file must never reach the launch.
   Update this list if `StatusCluster` stops being a symlink.
4. **Launch.** It runs `qs -p ~/.config/quickshell/lock/shell.qml` as a **child**
   (with `QT_QPA_PLATFORMTHEME` unset and `QT_QPA_PLATFORM=wayland`) so it can read
   the exit code. Exit 0 is the normal path. Any other exit (load failure 255, a
   crash, a kill) falls back to the legacy lock at
   `~/.config/quickshell/legacy/samaritan/shell.qml`, because the screen may be
   uncovered.

The lock itself is declarative (`locked: true` in the session-lock surface), so the
compositor, not the client, decides whether it is engaged. `misc.session_lock_xray`
keeps the desktop rendering underneath so the lock can fade over it.

`relock.sh` (run after resume) waits 1.5s, starts `numlock-fix.sh` in the background,
then `exec`s `lock.sh`. It never kills a running lock: `lock.sh` is idempotent (flock
held means the new instance exits at once; no lock running means a new one starts),
and killing the child would make `lock.sh` fall back to the legacy lock and hold the
flock.

`numlock-fix.sh` sleeps 3s, then presses NumLock with `wtype` if the main keyboard
reports it as off, so NumLock lands a few seconds after resume.

---

## Refresh rate

Refresh rate is decided in two places, both driven by
`/sys/class/power_supply/ADP0/online`:

| When | Where | How |
|---|---|---|
| Login / config load | `modules/monitors.lua` | calls its own `M.apply()` once at load; `apply()` reads the AC state and sets the eDP-1 rule |
| Plug / unplug | `/etc/udev/rules.d/99-refresh-rate.rules` → `/usr/local/bin/refresh-rate-udev.sh` → `scripts/refresh-rate.sh` | udev fires on the power_supply change; the wrapper finds the session and runs the script as the user; the script calls the same `apply()` |

`refresh-rate.sh` is a **one-shot** script — no loop, no resident process. It makes a
single `hyprctl eval` call that runs `require("modules.monitors").apply()`, the same
function `monitors.lua` runs at load. The script holds no monitor settings of its own,
so the mode, position, scale and `cm` are defined in exactly one place. The old
5-second poll was removed because it woke the system constantly for no benefit.

`startup.lua` deliberately does **not** call it: `monitors.lua` already applies the
right rate at login, so an exec-once would be redundant.

Two constraints worth remembering:

- The wrapper picks the **newest** `$XDG_RUNTIME_DIR/hypr` signature, so it assumes a
  single Hyprland session. With two simultaneous sessions it can target the wrong one.
- `refresh-rate.sh` depends on `monitors.lua` returning its table with an `apply()`
  function. Renaming either, or deleting `return M`, silently breaks plug/unplug
  switching: the script discards its output, so nothing reports the failure. After
  changing the module, test with `hyprctl eval 'require("modules.monitors").apply()'`.

---

## Dependencies

Programs this config calls. Package names vary by distro; these are the commands or
binaries the config uses.

**Core**

| Needed | Used for |
|---|---|
| `hyprland` (Lua config support) | the compositor and `hyprctl` |
| `hypridle` | idle timers (`hypridle.conf`) |
| `xdg-desktop-portal-hyprland` | screen sharing, configured by `xdph.conf` |
| `hyprpolkitagent` | GUI privilege prompts (`/usr/lib/hyprpolkitagent/`) |
| `quickshell` (`qs`) | bar, workspace overview, wallpaper picker, lock screen |
| `awww` (`awww-daemon`) | wallpaper daemon |
| `systemd` (`loginctl`, `systemctl`), `udev` | lock/suspend, refresh-rate switching |
| `util-linux` (`flock`) | single-instance guard in `lock.sh` |

**Used by startup and binds**

| Needed | Used for |
|---|---|
| `kitty`, `brave`, `code`, `yazi` | terminal, browser, IDE, file manager |
| `rofi` | launcher, clipboard picker, opacity picker |
| `wl-clipboard` (`wl-copy`, `wl-paste`), `cliphist` | clipboard and its history |
| `grim`, `slurp`, `libnotify` (`notify-send`) | screenshots |
| `gpu-screen-recorder`, `xdg-user-dirs` | screen recording and finding the Videos folder |
| `brightnessctl` | brightness keys, idle dimming |
| `wireplumber` (`wpctl`), `playerctl` | volume and media keys |
| `jq`, `wtype` | `opacity.sh` state file, `numlock-fix.sh` |
| `nm-applet`, `gnome-keyring` | network tray icon, secrets service |
| `Papirus` icon theme | Quickshell icons (`QS_ICON_THEME`) |
| `freecode` (`/usr/bin/freecode`) | `SUPER + SHIFT + C` |

**Apps the rules and special workspaces expect (optional)**: `spotify`, `discord`,
`btop`, `pavucontrol`, `nm-connection-editor`, `blueman-manager`.

---

## Open items

Known inconsistencies left in place deliberately. Do not "fix" these while
working on something else.

None at the moment.
