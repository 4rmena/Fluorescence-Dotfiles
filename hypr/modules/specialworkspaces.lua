-- ~/.config/hypr/modules/specialworkspaces.lua
-- Special workspaces (scratchpad-style). One table drives the keybinds.
-- Press the key: the workspace opens and the app launches (or an already-running
-- one is pulled in). Press it again: the workspace hides, the app keeps running.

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
    notion = {
        key  = mainMod .. " + N",
        apps = {
            notion = {
                match   = { { class = "brave-app.notion.com__-Default" } },
                command = { browser, "--app=https://app.notion.com" },
            },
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

-- Windows that open anywhere (terminal, launcher, ...) go to their special workspace.
-- Set silent = true to send them there without showing the workspace.
local silent = true

local function regex_escape(s)
    return (s:gsub("[%.%^%$%*%+%?%(%)%[%]%{%}|\\]", "\\%0"))
end

for name, spec in pairs(specials) do
    local ws = "special:" .. name .. (silent and " silent" or "")
    for _, app in pairs(spec.apps) do
        for _, rule in ipairs(app.match) do
            local m = {}
            for field, text in pairs(rule) do
                m[field] = "^(" .. regex_escape(text) .. ")$"
            end
            local ok, err = pcall(hl.window_rule, { match = m, workspace = ws })
            if not ok then
                print("special-workplaces: window rule failed: " .. tostring(err))
            end
        end
    end
end

-- Quote each argument so the command survives the shell.
local function shell_join(argv)
    local quoted = {}
    for i, arg in ipairs(argv) do
        quoted[i] = "'" .. tostring(arg):gsub("'", [['"'"']]) .. "'"
    end
    return table.concat(quoted, " ")
end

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

local function windows_for(app)
    local found = {}
    for _, window in ipairs(hl.get_windows() or {}) do
        for _, rule in ipairs(app.match) do
            if matches(window, rule) then
                found[#found + 1] = window
                break
            end
        end
    end
    return found
end



-- Launch missing apps onto the workspace; pull running ones in (set move = false to skip).
local function place_apps(apps, target)
    for _, app in pairs(apps) do
        local found = windows_for(app)
        if #found == 0 then
            if app.command then
                hl.dispatch(hl.dsp.exec_cmd(shell_join(app.command), { workspace = target }))
            end
        elseif app.move ~= false then
            for _, window in ipairs(found) do
                local ws = window.workspace and window.workspace.name
                if ws ~= target then
                    hl.dispatch(hl.dsp.window.move({ window = window, workspace = target, follow = false }))
                end
            end
        end
    end
end

local function toggle(name)
    return function()
        local anima  = require("modules.animations")   -- loaded here, so load order doesn't matter
        local target = "special:" .. name
        local active = hl.get_active_special_workspace()

        if active and active.name == target then
            -- closing the open workspace
            anima.apply("specialWorkspaceOut", anima.special.close)
            hl.dispatch(hl.dsp.workspace.toggle_special(name))
        else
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
end

return { specials = specials, toggle = toggle }