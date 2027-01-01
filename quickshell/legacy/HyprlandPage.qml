import QtQuick
import Quickshell
import Quickshell.Io
import "../"
import "../hud"

// Hyprland page: compositor settings.
//
// The page writes one small state file and applies the same values live. It never
// edits the hand-written config.
//
// Live apply is `hyprctl eval 'hl.config({...})'` — NOT `dispatch`, which is for
// keybind dispatchers only (verified against 0.57.2).
//
//   01 GENERAL      gaps in, gaps out (4 edges + uniform), border size
//   02 DECORATION   rounding, blur, shadow, dim, opacity
//   03 INPUT        repeat rate/delay, numlock, touchpad
//   04 KEYBINDS     read-only, searchable
//   05 RULES        read-only note + open file
//   06 SPECIALS     read-only, parsed from special-workplaces.lua
HudPage {
    id: page

    title: "Hyprland"
    tag: "SYS.CNSL"
    tagSub: "ZNL"
    sub: "compositor settings   ·   " + HyprSettings.hyprVersion
    configPath: Quickshell.env("HOME") + "/.config/hypr"

    statuses: [
        { text: "SETTINGS FILE " + (HyprSettings.stateFileExists ? "OK" : "MISSING"),
          ok: HyprSettings.stateFileExists },
        { text: "LIVE " + (HyprSettings.liveOk ? "OK" : "ERR"),
          error: !HyprSettings.liveOk }
    ]

    onVisibleChanged: if (visible) { HyprSettings.refresh(); loadBinds(); loadSpecials() }
    Component.onCompleted: { loadBinds(); loadSpecials() }

    // ═══ binds ═══════════════════════════════════════════════════════════
    // hyprctl supplies modmask/key/dispatcher but no description (0 of 82 on this
    // machine) and the dispatcher arrives as "HL.Dispatcher(exec_cmd)" or
    // "function: 0x...". Rows therefore show key + a tidied dispatcher name.
    property var binds: []
    property string bindQuery: ""

    readonly property var shownBinds: {
        const q = page.bindQuery.trim().toLowerCase()
        if (q === "") return page.binds
        return page.binds.filter(b => b.keys.toLowerCase().indexOf(q) >= 0
                                   || b.action.toLowerCase().indexOf(q) >= 0)
    }

    function loadBinds() { bindsProc.running = true }

    Process {
        id: bindsProc
        command: ["hyprctl", "binds", "-j"]
        stdout: StdioCollector { onStreamFinished: page.parseBinds(text) }
    }

    function modName(mask) {
        const names = []
        if (mask & 64) names.push("SUPER")
        if (mask & 8) names.push("ALT")
        if (mask & 4) names.push("CTRL")
        if (mask & 1) names.push("SHIFT")
        return names.join(" + ")
    }

    function actionName(d) {
        if (typeof d !== "string") return "lua"
        const m = d.match(/Dispatcher\(([a-z_]+)\)/)
        if (m) return m[1].replace(/_/g, " ")
        if (d.indexOf("function:") === 0) return "lua"
        return d
    }

    function parseBinds(txt) {
        let arr
        try { arr = JSON.parse(txt) } catch (e) { page.binds = []; return }
        const out = []
        for (let i = 0; i < arr.length; i++) {
            const b = arr[i]
            const mods = page.modName(b.modmask || 0)
            const key = b.key === "" ? "mouse " + (b.keycode || "?") : b.key
            out.push({
                keys: (mods !== "" ? mods + " + " : "") + key,
                action: page.actionName(b.dispatcher),
                repeat: !!b.repeat
            })
        }
        page.binds = out
    }

    // ═══ special workspaces ══════════════════════════════════════════════
    // special-workplaces.lua returns its table, but `require("special-workplaces")`
    // is called without a name, so the table is discarded. Parse the file instead.
    property var specials: []
    property bool specialsParsed: false

    function loadSpecials() { specialsProc.running = true }

    Process {
        id: specialsProc
        command: ["sh", "-c", "cat \"$1\" 2>/dev/null || true", "sh",
            Quickshell.env("HOME") + "/.config/hypr/special-workplaces.lua"]
        stdout: StdioCollector { onStreamFinished: page.parseSpecials(text) }
    }

    function parseSpecials(txt) {
        const out = []
        // one block per `name = { key = ..., apps = { app = { ... command = { ... } } } }`
        const re = /(\w+)\s*=\s*\{\s*key\s*=\s*([^\n]+?),\s*apps\s*=\s*\{([\s\S]*?)\n\s{4}\},/g
        let m
        while ((m = re.exec(txt)) !== null) {
            const name = m[1]
            const key = page.resolveKey(m[2].trim())
            const commandMatch = m[3].match(/command\s*=\s*\{\s*([^\n}]+)\}/)
            const appMatch = m[3].match(/(\w+)\s*=\s*\{\s*match/)
            out.push({
                name: name,
                key: key,
                app: appMatch ? appMatch[1] : "",
                command: commandMatch
                    ? page.resolveCommand(commandMatch[1])
                    : ""
            })
        }
        page.specials = out
        page.specialsParsed = true
    }

    // The command column is a copy of the file's argument list, so variables in
    // it (`browser`, defined in hyprland.lua) are shown as-is rather than
    // silently wrong. Commas separate args; the display uses spaces.
    function resolveCommand(raw) {
        let s = raw.replace(/["']/g, "").replace(/,\s*$/, "")
        s = s.split(",").map(p => p.trim()).filter(p => p !== "").join(" ")
        return s
    }

    // Keys in that file are built by concatenation, e.g.
    //   mainMod .. " + M"        -> SUPER + M
    //   "CTRL + SHIFT + Escape"  -> CTRL + SHIFT + ESCAPE
    // Resolve just the variables we know; anything else is left readable.
    function resolveKey(raw) {
        let s = raw
        s = s.replace(/\bmainMod\b/g, "SUPER")
        s = s.replace(/\bbrowser\b/g, "")
        // drop the Lua concatenation operator and stray quotes
        s = s.replace(/\.\./g, " ")
        s = s.replace(/["']/g, "")
        s = s.replace(/\s+/g, " ").trim()
        if (s === "") return "—"
        return s.toUpperCase()
    }

    // ═══ body ════════════════════════════════════════════════════════════
    Column {
        width: parent.width
        spacing: 26

        // ─── 01 GENERAL ───
        HudSection {
            num: "01"
            label: "GENERAL"
            hint: "live values"

            Column {
                width: parent.width
                spacing: 6

                HudStepper {
                    width: parent.width
                    label: "Gaps in"
                    value: HyprSettings.gapsIn
                    from: 0; to: 30
                    onStepped: v => HyprSettings.set("general", "gapsIn", v)
                }

                HudToggle {
                    width: parent.width
                    label: "Uniform outer gaps"
                    value: HyprSettings.gapsUniform
                    onToggled: v => HyprSettings.set("general", "gapsUniform", v)
                }

                // asymmetric only when uniform is off, so the 10/30/15/30 shape survives
                Column {
                    width: parent.width
                    spacing: 2
                    visible: !HyprSettings.gapsUniform

                    HudStepper {
                        width: parent.width
                        label: "Gap top"
                        value: HyprSettings.gapsTop
                        from: 0; to: 60
                        onStepped: v => HyprSettings.set("general", "gapsTop", v)
                    }
                    HudStepper {
                        width: parent.width
                        label: "Gap right"
                        value: HyprSettings.gapsRight
                        from: 0; to: 60
                        onStepped: v => HyprSettings.set("general", "gapsRight", v)
                    }
                    HudStepper {
                        width: parent.width
                        label: "Gap bottom"
                        value: HyprSettings.gapsBottom
                        from: 0; to: 60
                        onStepped: v => HyprSettings.set("general", "gapsBottom", v)
                    }
                    HudStepper {
                        width: parent.width
                        label: "Gap left"
                        value: HyprSettings.gapsLeft
                        from: 0; to: 60
                        onStepped: v => HyprSettings.set("general", "gapsLeft", v)
                    }
                }

                HudStepper {
                    width: parent.width
                    label: "Outer gap (all edges)"
                    visible: HyprSettings.gapsUniform
                    value: HyprSettings.gapsTop
                    from: 0; to: 60
                    onStepped: v => HyprSettings.set("general", "gapsTop", v)
                }

                HudStepper {
                    width: parent.width
                    label: "Border size"
                    value: HyprSettings.borderSize
                    from: 0; to: 6
                    onStepped: v => HyprSettings.set("general", "borderSize", v)
                }
            }
        }

        // ─── 02 DECORATION ───
        HudSection {
            num: "02"
            label: "DECORATION"
            hint: "blur + opacity cost the most on the iGPU"

            Column {
                width: parent.width
                spacing: 6

                HudStepper {
                    width: parent.width
                    label: "Rounding"
                    value: HyprSettings.rounding
                    from: 0; to: 30
                    onStepped: v => HyprSettings.set("decoration", "rounding", v)
                }

                HudToggle {
                    width: parent.width
                    label: "Blur"
                    value: HyprSettings.blurEnabled
                    onToggled: v => HyprSettings.set("decoration", "blurEnabled", v)
                }

                HudStepper {
                    width: parent.width
                    label: "Blur size"
                    enabled: HyprSettings.blurEnabled
                    value: HyprSettings.blurSize
                    from: 1; to: 12
                    onStepped: v => HyprSettings.set("decoration", "blurSize", v)
                }

                HudStepper {
                    width: parent.width
                    label: "Blur passes"
                    enabled: HyprSettings.blurEnabled
                    value: HyprSettings.blurPasses
                    from: 1; to: 4
                    onStepped: v => HyprSettings.set("decoration", "blurPasses", v)
                }

                HudToggle {
                    width: parent.width
                    label: "Shadow"
                    value: HyprSettings.shadowEnabled
                    onToggled: v => HyprSettings.set("decoration", "shadowEnabled", v)
                }

                HudToggle {
                    width: parent.width
                    label: "Dim inactive"
                    value: HyprSettings.dimInactive
                    onToggled: v => HyprSettings.set("decoration", "dimInactive", v)
                }

                HudStepper {
                    width: parent.width
                    label: "Dim strength"
                    enabled: HyprSettings.dimInactive
                    value: Math.round(HyprSettings.dimStrength * 100)
                    from: 0; to: 80
                    suffix: "%"
                    onStepped: v => HyprSettings.set("decoration", "dimStrength", v / 100)
                }

                HudStepper {
                    width: parent.width
                    label: "Inactive opacity"
                    value: Math.round(HyprSettings.inactiveOpacity * 100)
                    from: 30; to: 100
                    suffix: "%"
                    onStepped: v => HyprSettings.set("decoration", "inactiveOpacity", v / 100)
                }
            }
        }

        // ─── 03 INPUT ───
        HudSection {
            num: "03"
            label: "INPUT"

            Column {
                width: parent.width
                spacing: 6

                HudStepper {
                    width: parent.width
                    label: "Repeat rate"
                    value: HyprSettings.repeatRate
                    from: 10; to: 60
                    suffix: "/s"
                    onStepped: v => HyprSettings.set("input", "repeatRate", v)
                }
                HudStepper {
                    width: parent.width
                    label: "Repeat delay"
                    value: HyprSettings.repeatDelay
                    from: 150; to: 600
                    step: 10
                    suffix: "ms"
                    onStepped: v => HyprSettings.set("input", "repeatDelay", v)
                }
                HudToggle {
                    width: parent.width
                    label: "Numlock by default"
                    value: HyprSettings.numlockByDefault
                    onToggled: v => HyprSettings.set("input", "numlockByDefault", v)
                }
                HudToggle {
                    width: parent.width
                    label: "Touchpad tap-to-click"
                    value: HyprSettings.tapToClick
                    onToggled: v => HyprSettings.set("input", "tapToClick", v)
                }
                HudToggle {
                    width: parent.width
                    label: "Touchpad natural scroll"
                    value: HyprSettings.naturalScroll
                    onToggled: v => HyprSettings.set("input", "naturalScroll", v)
                }
            }
        }

        // ─── 04 KEYBINDS ───
        HudSection {
            num: "04"
            label: "KEYBINDS"
            hint: page.shownBinds.length + " / " + page.binds.length

            Column {
                width: parent.width
                spacing: 8

                HudField {
                    width: page.width - 28
                    label: "Filter"
                    text: page.bindQuery
                    placeholder: "super, ctrl, move, exec…"
                    onEdited: t => page.bindQuery = t
                    onAccepted: t => page.bindQuery = t
                }

                Column {
                    width: parent.width
                    spacing: 0

                    Repeater {
                        model: page.shownBinds.slice(0, 40)
                        delegate: Item {
                            required property var modelData
                            width: page.width - 28
                            height: 20

                            Text {
                                anchors { left: parent.left; verticalCenter: parent.verticalCenter }
                                width: parent.width * 0.62
                                elide: Text.ElideRight
                                text: modelData.keys
                                color: Hud.fg
                                font.family: Hud.font
                                font.pixelSize: Hud.sizeSmall
                                font.letterSpacing: Hud.trackTight
                            }
                            Text {
                                anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                                text: modelData.action.toUpperCase()
                                color: Hud.dim
                                font.family: Hud.font
                                font.pixelSize: Hud.sizeSmall
                                font.letterSpacing: Hud.trackTight
                            }
                        }
                    }
                }

                HudNote {
                    width: page.width - 28
                    visible: page.binds.length === 0
                    text: "NO BINDS READ // hyprctl returned nothing"
                    action: "RETRY"
                    onTriggered: page.loadBinds()
                }
            }
        }

        // ─── 05 RULES ───
        HudSection {
            num: "05"
            label: "RULES"
            hint: "not edited by this page"

            Column {
                width: parent.width
                spacing: 8

                HudNote {
                    width: page.width - 28
                    text: "WINDOW RULES LIVE IN rules.lua // OPEN THE FILE TO EDIT"
                    action: "OPEN"
                    onTriggered: Quickshell.execDetached(["sh", "-c",
                        "ed=\"$2\"; \"$ed\" \"$1\" 2>/dev/null || xdg-open \"$1\"", "sh",
                        Quickshell.env("HOME") + "/.config/hypr/rules.lua", ShellSettings.editor])
                }
            }
        }

        // ─── 06 SPECIALS ───
        HudSection {
            num: "06"
            label: "SPECIAL WORKSPACES"
            hint: page.specials.length + " entries"

            Column {
                width: parent.width
                spacing: 0

                Repeater {
                    model: page.specials
                    delegate: Item {
                        required property var modelData
                        width: page.width - 28
                        height: 22

                        Text {
                            id: nm
                            anchors { left: parent.left; verticalCenter: parent.verticalCenter }
                            width: 96
                            elide: Text.ElideRight
                            text: modelData.name.toUpperCase()
                            color: Hud.fg
                            font.family: Hud.font
                            font.pixelSize: Hud.sizeSmall
                            font.letterSpacing: Hud.trackTight
                        }
                        Text {
                            anchors { left: nm.right; leftMargin: 10; verticalCenter: parent.verticalCenter }
                            width: 140
                            elide: Text.ElideRight
                            text: modelData.key
                            color: Hud.accent
                            font.family: Hud.font
                            font.pixelSize: Hud.sizeSmall
                            font.letterSpacing: Hud.trackTight
                        }
                        Text {
                            anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                            width: parent.width - 260
                            horizontalAlignment: Text.AlignRight
                            elide: Text.ElideRight
                            text: modelData.command
                            color: Hud.faint
                            font.family: Hud.font
                            font.pixelSize: Hud.sizeSmall
                            font.letterSpacing: 0
                        }
                    }
                }

                HudNote {
                    width: page.width - 28
                    visible: page.specials.length === 0
                    text: page.specialsParsed ? "NO SPECIALS PARSED // OPEN THE FILE TO CHECK"
                                              : "READING special-workplaces.lua…"
                    action: page.specialsParsed ? "OPEN" : ""
                    onTriggered: Quickshell.execDetached(["sh", "-c",
                        "ed=\"$2\"; \"$ed\" \"$1\" 2>/dev/null || xdg-open \"$1\"", "sh",
                        Quickshell.env("HOME") + "/.config/hypr/special-workplaces.lua", ShellSettings.editor])
                }
            }
        }

        // ─── reset ───
        Item {
            width: parent.width
            height: 70

            Column {
                width: parent.width
                spacing: 8

                Text {
                    text: "RESET TO DEFAULTS // deletes the state file; values revert at next login"
                    color: Hud.faint
                    font.family: Hud.font
                    font.pixelSize: Hud.sizeSmall
                    font.letterSpacing: Hud.trackTight
                }

                HudSlideConfirm {
                    width: page.width - 28 < 320 ? page.width - 28 : 320
                    label: "Slide to reset"
                    error: true
                    onConfirmed: HyprSettings.deleteStateFile()
                }

                Text {
                    visible: HyprSettings.applyResult !== ""
                    text: HyprSettings.applyResult
                    color: HyprSettings.applyOk ? Hud.accent : Hud.error
                    font.family: Hud.font
                    font.pixelSize: Hud.sizeSmall
                    font.letterSpacing: Hud.trackTight
                }
            }
        }
    }
}
