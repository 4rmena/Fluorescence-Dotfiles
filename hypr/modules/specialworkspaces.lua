-- ~/.config/hypr/modules/specialworkspaces.lua
-- Special workspaces (scratchpad-style). One table drives the keybinds.
-- Press the key: the workspace opens and the app launches (or an already-running
-- one is pulled in). Press it again: the workspace hides, the app keeps running.

---------------------------------------------------------------------------
-- CONFIG
---------------------------------------------------------------------------
local CONFIG = {
    -- Windows that open anywhere (terminal, launcher, ...) get sent to their
    -- special workspace. true = send them there without showing the workspace.
    silent = true,
}

-- Each special workspace:
--   key  = keybind that toggles it
--   apps = { <label> = {
--       match   = list of rules; a window belongs to the app if ANY rule matches,
--                 and a rule matches if ALL its fields match (e.g. { class = "btop" })
--       command = argv table used to launch the app when none is running
--       move    = false to NOT pull already-running windows into the workspace
--   } }
local specials = {
    music = {
        key  = mainMod .. " + M",
        apps = {
            spotify = { match = { { class = "Spotify" } }, command = { "spotify" } },
        },
    },
    communication = {
        key  = mainMod .. " + C",
        apps = {
            discord = { match = { { class = "discord" } }, command = { "discord" } },
        },
    },
    sysmon = {
        key  = "CTRL + SHIFT + Escape",
        apps = {
            btop = {
                match   = { { class = "btop" } },
                command = { "kitty", "--class", "btop", "--title", "btop", "btop" },
            },
        },
    },
}

---------------------------------------------------------------------------
-- WINDOW RULES: route matching windows to their special workspace
---------------------------------------------------------------------------
local function regex_escape(s)
    return (s:gsub("[%.%^%$%*%+%?%(%)%[%]%{%}|\\]", "\\%0"))
end

-- { class = "btop" } -> { class = "^(btop)$" }
local function exact_match(rule)
    local m = {}
    for field, text in pairs(rule) do
        m[field] = "^(" .. regex_escape(text) .. ")$"
    end
    return m
end

local function register_window_rules()
    for name, spec in pairs(specials) do
        local workspace = "special:" .. name .. (CONFIG.silent and " silent" or "")
        for _, app in pairs(spec.apps) do
            for _, rule in ipairs(app.match) do
                local ok, err = pcall(hl.window_rule, { match = exact_match(rule), workspace = workspace })
                if not ok then
                    print("specialworkspaces: window rule failed: " .. tostring(err))
                end
            end
        end
    end
end

register_window_rules()

---------------------------------------------------------------------------
-- FINDING WINDOWS
---------------------------------------------------------------------------

-- True if every field in the rule is found (as plain text) in the window.
local function matches(window, rule)
    for field, expected in pairs(rule) do
        local actual = window[field]
        if actual == nil or not string.find(tostring(actual), expected, 1, true) then
            return false
        end
    end
    return true
end

local function matches_any(window, rules)
    for _, rule in ipairs(rules) do
        if matches(window, rule) then return true end
    end
    return false
end

local function windows_for(app)
    local found = {}
    for _, window in ipairs(hl.get_windows() or {}) do
        if matches_any(window, app.match) then
            found[#found + 1] = window
        end
    end
    return found
end

---------------------------------------------------------------------------
-- LAUNCHING / MOVING APPS
---------------------------------------------------------------------------

-- Quote each argument so the command survives the shell.
local function shell_join(argv)
    local quoted = {}
    for i, arg in ipairs(argv) do
        quoted[i] = "'" .. tostring(arg):gsub("'", [['"'"']]) .. "'"
    end
    return table.concat(quoted, " ")
end

local function launch(app, target)
    if app.command then
        hl.dispatch(hl.dsp.exec_cmd(shell_join(app.command), { workspace = target }))
    end
end

local function pull_in(windows, target)
    for _, window in ipairs(windows) do
        local current = window.workspace and window.workspace.name
        if current ~= target then
            hl.dispatch(hl.dsp.window.move({ window = window, workspace = target, follow = false }))
        end
    end
end

-- Launch missing apps onto the workspace; pull running ones in (unless move = false).
local function place_apps(apps, target)
    for _, app in pairs(apps) do
        local found = windows_for(app)
        if #found == 0 then
            launch(app, target)
        elseif app.move ~= false then
            pull_in(found, target)
        end
    end
end

---------------------------------------------------------------------------
-- TOGGLE
---------------------------------------------------------------------------
local function toggle(name)
    return function()
        local anima  = require("modules.animations")   -- loaded here, so load order doesn't matter
        local target = "special:" .. name
        local active = hl.get_active_special_workspace()

        if active and active.name == target then
            -- closing the open workspace
            anima.apply("specialWorkspaceOut", anima.special.close)
            hl.dispatch(hl.dsp.workspace.toggle_special(name))
            return
        end

        if active then
            -- switching straight from another special workspace
            anima.apply("specialWorkspaceOut", anima.special.switch_out)
            anima.apply("specialWorkspaceIn",  anima.special.switch_in)
        else
            -- opening from a normal workspace
            anima.apply("specialWorkspaceIn", anima.special.open)
        end

        hl.dispatch(hl.dsp.focus({ workspace = target }))
        place_apps(specials[name].apps, target)
    end
end

return { specials = specials, toggle = toggle }