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
│   ├── programs.lua          shared globals: mainMod, terminal, browser, ide, menu
│   ├── environment.lua       hl.env(...) variables, applied before anything launches
│   ├── startup.lua           hl.on("hyprland.start", ...) — long-running daemons/helpers
│   ├── input.lua             keyboard layout, mouse/touchpad feel, cursor behaviour
│   ├── decorations.lua       SOLE OWNER of general.*, decoration.*, render.* and
│   │                         dwindle.* — gaps, border, blur, shadow, rounding, dim,
│   │                         screen_shader, layout + split behaviour
│   ├── misc.lua              misc.* only — logo/splash off, session-lock restore
│   ├── animations.lua        bezier curves and per-leaf animation presets (returns `M`)
│   ├── monitors.lua          eDP-1/HDMI-A-1 declarations; picks 144/60Hz from AC state
│   ├── rules.lua             all window_rule / layer_rule (float, opacity, placement)
│   ├── keybinds.lua          all keybinds, including the special-workspace keys
│   └── specialworkspaces.lua scratchpad workspaces: app table, window rules, toggle()
│
├── scripts/                  shell helpers called from binds, startup and hypridle
│   ├── idle/                 gate.sh (AC/battery guard) + dim.sh (dim/restore)
│   ├── lock/                 lock.sh, relock.sh, numlock-fix.sh (lock/suspend cycle)
│   ├── opacity.sh            window opacity adjustments
│   ├── screenshot-area.sh    region screenshot to clipboard/file
│   ├── refresh-rate.sh       AC vs battery refresh-rate switching
│   └── wallpaper-restore.sh  re-apply the last wallpaper set by the theme tool
│
├── shaders/
│   └── oled.frag             screen shader: fades near-black to pure black
│
├── hypridle.conf             idle/suspend daemon config — stays at root, hypridle's
│                             default path. Every listener gates on AC/battery via
│                             scripts/idle/gate.sh; lock_cmd points into scripts/lock/
├── xdph.conf                 xdg-desktop-portal-hyprland config — stays at root,
│                             the portal hardcodes this location
└── .vscode/
    └── settings.json         the only Lua language-server config: stubs library +
                              hl global + lowercase-global disabled
```

Only three files are loaded by Hyprland by name: `hyprland.lua` (the config),
`hypridle.conf` (by hypridle), and `xdph.conf` (by the portal). Everything under
`modules/` is reached through `require`, so it can be renamed or reorganised freely
as long as the requires are updated.

`.claude/worktrees/` holds agent worktrees. It is gitignored and is a **separate
copy** of the config — edits made there never reach the live files.

---

## How `require` finds modules

Hyprland adds the config directory to `package.path` before running the config, so
`require("modules.foo")` resolves to `~/.config/hypr/modules/foo.lua`. Conceptually:

```
package.path  ⊃  ~/.config/hypr/?.lua        → require("modules.foo") → modules/foo.lua
                  ~/.config/hypr/?/init.lua   → require("somepkg")    → somepkg/init.lua
```

Consequences worth knowing:

| Rule | Why |
|---|---|
| Use dots, not slashes: `require("modules.foo")` | Lua maps `.` to `/`; a literal `/` fails |
| **The require string must match the filename exactly** | A `require("...workspaces")` against a file named `...workplaces.lua` fails with `module '…' not found`, and the error lists the path it *looked for* — not the file that exists. That looks like a path problem but is a typo. Underscores, hyphens and dots in the filename are all fine |
| Name it after what it owns | The filename becomes the require string in one more place |
| `require` caches | A module is executed once per reload; calling it twice does not re-run it |

When `require` reports "not found" for a file you can see on disk, read the path in
the error message character by character against the real filename before assuming
the loader is at fault. The error echoes the path it constructed from the require
string, so a mismatch prints the wrong (nonexistent) name and never mentions the
file you actually have.

Hyphens are **not** a problem — verified with a standalone Lua probe:

```
pkg.has-hyphen         ok=true  hyphen-ok
pkg.has_underscore     ok=true  underscore-ok
pkg.has-hyphen-typo    ok=false module 'pkg.has-hyphen-typo' not found
```

---

## Load order

Order is meaningful in `hyprland.lua`. Current order and the reason for it:

| # | Module | Why it loads here |
|---|---|---|
| 1 | `programs` | Defines the globals (`mainMod`, `terminal`, …) every later file reads |
| 2 | `environment` | `hl.env` must be set before anything is launched |
| 3 | `input` | plain settings |
| 4 | `decorations` | owns `general.*` / `decoration.*` / `render.*` / `dwindle.*`; load before anything that might touch them |
| 5 | `misc` | owns `misc.*`; kept separate so logo/splash settings have one owner |
| 6 | `monitors` | plain settings, plus reads AC state at load time |
| 7 | `animations` | defines the curves the special workspaces use |
| 8 | `rules` | plain settings |
| 9 | `startup` | registers the start hook |
| 10 | `specialworkspaces` | registers its window rules and **exports** `.specials` |
| 11 | `keybinds` | **last**: reads globals and `require("modules.specialworkspaces").specials` |

The requires are the whole config code path — there are no runtime `dofile`s left.
`monitors.lua` reads `/sys/class/power_supply/ADP0/online` directly instead of
loading generated state, so the mode it picks is fixed at config-load time. That
covers login. Later AC/battery changes are handled outside the config by a udev rule
(see "Refresh rate" below), which re-applies the mode with `hyprctl eval` — no
resident process and no reload.

Rules of thumb:

- Globals before consumers. Anything that defines a variable another file reads goes
  earlier in the list.
- `keybinds` stays last. It is the one file that assumes every other module has run.
- Environment variable setup stays before `startup`.
- If two files could set the same option, the later `require` wins silently — so
  keep one owner per option group (see `decorations.lua`).
- A module that calls `require` itself is fine regardless of position, because Lua
  runs it on first use. `specialworkspaces.lua` pulls in `animations` inside
  `toggle()`, so it works even though `animations` loads earlier anyway.

---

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

Prefer logging out and back in over `hyprctl reload` — a reload has broken a
keybind here before. If a reload is unavoidable, re-test the binds you rely on
straight after it, not just `configerrors`.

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

**4. Exported table + helpers** — `animations.lua`, `specialworkspaces.lua`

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
grep for the old name — `require` calls and dispatch strings both embed it.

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
| logo, splash rendering, session-lock restore | `misc.lua` (**only** here) |
| animation curves and speeds | `animations.lua` |
| monitor modes, positions, scale | `monitors.lua` |
| float/opacity/placement rules | `rules.lua` |
| a keybind | `keybinds.lua` |
| a scratchpad app or its toggle key | `specialworkspaces.lua`, plus a matching `special_float(...)` in `rules.lua` |
| a shell helper | `scripts/` (lock/suspend scripts in `scripts/lock/`) |

`decorations.lua` is the single owner of `general.*`, `decoration.*`, `render.*` and
`dwindle.*`; `misc.lua` is the single owner of `misc.*`. Setting those in another
module does not error — the later file just wins, and the result depends on load
order. Keep them in one place.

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

---

## Adding a keybind

All binds go in `keybinds.lua`, which wraps `hl.bind` in `pcall` so one bad key string
does not kill the rest of the config. Static binds plus the workspace and
special-workspace loops produce **68** binds in total — that number is the fastest
sanity check after a change.

```lua
bind(sup("Return"), run(terminal))
bind(sup("ALT + L"), run("~/.config/hypr/scripts/lock/lock.sh"))
```

`sup(x)` prepends `mainMod` (`SUPER`), and `run(cmd)` wraps a shell command in
`hl.dsp.exec_cmd`. Bind scripts by absolute or `~` path — the working directory of a
dispatched command is not the config directory.

If a bind silently does nothing, check the reload output: the `pcall` prints
`keybinds.lua: skipped bind '...'` with the parser's reason.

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
On battery, suspend happens before the 900s lock would, so the lock in that case
comes from `before_sleep_cmd` rather than the timer.

To add another power-dependent timer, copy a listener and pass `ac` or `battery` as
`gate.sh`'s first argument. `gate.sh` is `exec`-based, so there is no wrapper process
left behind.

---

## Refresh rate

Refresh rate is decided in two places, both driven by
`/sys/class/power_supply/ADP0/online`:

| When | Where | How |
|---|---|---|
| Login / config load | `modules/monitors.lua` | reads the AC state and builds the mode string directly |
| Plug / unplug | `/etc/udev/rules.d/99-refresh-rate.rules` → `/usr/local/bin/refresh-rate-udev.sh` → `scripts/refresh-rate.sh` | udev fires on the power_supply change; the wrapper finds the session and runs the script as the user |

`refresh-rate.sh` is a **one-shot** script — no loop, no resident process. It reads the
AC state, picks 144.00 or 60.00, and calls `hyprctl eval` once with an
`hl.monitor(...)` line. The old 5-second poll was removed because it woke the system
constantly for no benefit.

`startup.lua` deliberately does **not** call it: `monitors.lua` already applies the
right rate at login, so an exec-once would be redundant.

Two constraints worth remembering:

- The wrapper picks the **newest** `$XDG_RUNTIME_DIR/hypr` signature, so it assumes a
  single Hyprland session. With two simultaneous sessions it can target the wrong one.
- The mode string (`position`, `scale`, `cm`) is duplicated between `monitors.lua` and
  `refresh-rate.sh`. Changing one will not update the other — see Open items.

---

## Open items

Known inconsistencies left in place deliberately. Do not "fix" these while
working on something else.

1. **The eDP-1 mode string lives in two places.** `monitors.lua` builds it from the AC
   state at load, and `refresh-rate.sh` builds the same string for `hyprctl eval` on
   plug/unplug. They agree today, but `position`, `scale` and `cm` are duplicated —
   change one and the other silently disagrees. A single source of truth is wanted;
   the cleanest option is for the script to read the non-rate fields back from
   `hyprctl monitors -j` and only override the rate.
2. **Both dim listeners share one flag file.** `dim.sh` writes
   `$XDG_RUNTIME_DIR/idle-dimmed` and `brightnessctl -s` overwrites the saved value on
   every call. Dim on battery, then plug in, and the AC listener saves the already
   dimmed 10% as the restore point, so `on-resume` restores to 10% instead of the
   original. Both `on-resume` handlers also call `restore` unconditionally; the first
   one removes the flag, so the second is a no-op.
