import QtQuick
import Quickshell
import Quickshell.Io
import "../"
import "../hud"

// Quickshell page: the shell's own settings.
//
// Writes go to ShellSettings (which persists them); bar/notification actions go
// through the existing IPC handlers. Nothing here edits a file directly.
//
//                                     qs ipc call notifications dnd
//                                     qs ipc call notifications isDnd
//
// Contents:
//   01 BAR            item gap, date format, numeral count, special labels
//   02 NOTIFICATIONS  DND, sound, panel size, reset position
//   03 DASHBOARD      keep-alive seconds
//   04 TOOLS          reload shell, open config folder, version, log
HudPage {
    id: page

    title: "Quickshell"
    tag: "SYS.CNSL"
    tagSub: "ZNL"
    sub: "shell settings   ·   " + ShellSettings.editor
    configPath: Quickshell.env("HOME") + "/.config/quickshell"

    statuses: [
        { text: "QS " + page.qsVersion, ok: false },
        { text: page.dndKnown ? (page.dnd ? "DND ON" : "DND OFF") : "DND ?", ok: page.dndKnown }
    ]

    // ---- shell identity ----
    property string qsVersion: ""
    property string qsLogTail: ""
    property string toolsResult: ""
    property bool toolsOk: true

    Process {
        id: versionProc
        command: ["qs", "--version"]
        running: true
        stdout: StdioCollector {
            onStreamFinished: {
                const line = text.trim().split("\n")[0]
                const m = line.match(/(\d+\.\d+\.\d+)/)
                page.qsVersion = m ? m[1] : line
            }
        }
    }

    // ---- notification state (via IPC; the panel owns the truth) ----
    property bool dndKnown: false
    property bool dnd: false
    property bool soundKnown: false
    property bool soundEnabled: false
    property int menuSize: 100

    function refreshDnd() { dndProc.running = true }
    function refreshSound() { soundProc.running = true }
    function refreshSize() { sizeProc.running = true }

    Process {
        id: dndProc
        command: ["qs", "ipc", "call", "notifications", "isDnd"]
        stdout: StdioCollector {
            onStreamFinished: {
                const v = text.trim().toLowerCase()
                page.dnd = v.indexOf("true") >= 0
                page.dndKnown = v !== ""
            }
        }
    }
    Process {
        id: soundProc
        command: ["qs", "ipc", "call", "notifications", "isSound"]
        stdout: StdioCollector {
            onStreamFinished: {
                const v = text.trim().toLowerCase()
                page.soundEnabled = v.indexOf("true") >= 0
                page.soundKnown = v !== ""
            }
        }
    }
    Process {
        id: sizeProc
        command: ["qs", "ipc", "call", "notifications", "getSize"]
        stdout: StdioCollector {
            onStreamFinished: {
                const n = parseInt(text.trim(), 10)
                if (!isNaN(n)) page.menuSize = n
            }
        }
    }

    // DND/sound are toggles, so after sending we re-read rather than assume.
    function toggleDnd() { callThen("dnd", refreshDnd) }
    function toggleSound() { callThen("sound", refreshSound) }
    function resetPosition() { callThen("resetPosition", null) }

    function callThen(fn, after) {
        page.ipcAfter = after
        ipcProc.command = ["qs", "ipc", "call", "notifications", fn]
        ipcProc.running = true
    }
    property var ipcAfter: null

    Process {
        id: ipcProc
        onExited: {
            if (page.ipcAfter) page.ipcAfter()
            page.ipcAfter = null
        }
    }

    // ---- panel size: set on release of the stepper, not on every tick ----
    function setPanelSize(v) {
        page.menuSize = Math.max(60, Math.min(200, v))
        ipcProc.command = ["qs", "ipc", "call", "notifications", "setSize", String(page.menuSize)]
        ipcProc.running = true
    }

    // Poll only while visible: two cheap IPC calls when the page opens.
    Component.onCompleted: { refreshDnd(); refreshSound(); refreshSize() }
    onVisibleChanged: {
        if (visible) { refreshDnd(); refreshSound(); refreshSize() }
    }

    // ---- body ----
    Column {
        width: parent.width
        spacing: 26

        HudSection {
            num: "01"
            label: "BAR"
            hint: "defaults match the current look"

            Column {
                width: parent.width
                spacing: 6

                HudStepper {
                    width: parent.width
                    label: "Item gap"
                    value: ShellSettings.barItemGap
                    from: 10
                    to: 40
                    suffix: "px"
                    onStepped: v => { ShellSettings.barItemGap = v; ShellSettings.scheduleSave() }
                }

                HudSegment {
                    width: parent.width
                    label: "Date format"
                    value: ShellSettings.barDateFormat
                    options: [
                        { label: "WED 30 NOV", value: "ddd d MMM" },
                        { label: "30 NOV",     value: "d MMM" },
                        { label: "30/11",      value: "dd/MM" }
                    ]
                    onPicked: v => { ShellSettings.barDateFormat = ShellSettings.clampFormat(v); ShellSettings.scheduleSave() }
                }

                HudSegment {
                    width: parent.width
                    label: "Numerals shown"
                    value: ShellSettings.barWorkspaceCount
                    options: [
                        { label: "3", value: 3 },
                        { label: "5", value: 5 }
                    ]
                    onPicked: v => { ShellSettings.barWorkspaceCount = ShellSettings.clampWsCount(v); ShellSettings.scheduleSave() }
                }

                Item { width: 1; height: 4 }

                Grid {
                    width: parent.width
                    columns: 2
                    columnSpacing: 16
                    rowSpacing: 2

                    readonly property real cellW: Math.floor((width - columnSpacing) / 2)

                    Repeater {
                        model: ShellSettings.specialNames
                        delegate: HudToggle {
                            required property string modelData
                            width: parent.cellW
                            compact: true
                            label: modelData
                            value: ShellSettings.isSpecialOn(modelData)
                            onToggled: on => ShellSettings.setSpecial(modelData, on)
                        }
                    }
                }
            }
        }

        HudSection {
            num: "02"
            label: "NOTIFICATIONS"
            hint: "the panel owns this state"
            result: page.notifResult
            resultOk: page.notifOk

            Column {
                width: parent.width
                spacing: 6

                HudToggle {
                    width: parent.width
                    label: "Do not disturb"
                    value: page.dnd
                    interactive: page.dndKnown
                    onToggled: page.toggleDnd()
                }
                HudToggle {
                    width: parent.width
                    label: "Sound"
                    value: page.soundEnabled
                    interactive: page.soundKnown
                    onToggled: page.toggleSound()
                }
                HudStepper {
                    width: parent.width
                    label: "Panel size"
                    value: page.menuSize
                    from: 60
                    to: 200
                    step: 10
                    suffix: "%"
                    onStepped: v => page.setPanelSize(v)
                }
                Item {
                    width: parent.width
                    height: 22
                    HudButton {
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        label: "Reset position"
                        onClicked: page.resetPosition()
                    }
                }
            }
        }

        HudSection {
            num: "03"
            label: "DASHBOARD"
            hint: "window kept alive after closing"

            HudStepper {
                width: parent.width
                label: "Keep-alive"
                value: Math.round(ShellSettings.dashboardKeepAliveMs / 1000)
                from: 5
                to: 120
                step: 5
                suffix: "s"
                onStepped: v => { ShellSettings.dashboardKeepAliveMs = v * 1000; ShellSettings.scheduleSave() }
            }
        }

        HudSection {
            num: "04"
            label: "TOOLS"
            hint: page.qsVersion !== "" ? "qs " + page.qsVersion : ""
            result: page.toolsResult
            resultOk: page.toolsOk

            Column {
                width: parent.width
                spacing: 8

                Row {
                    spacing: 8
                    HudButton {
                        label: "Reload shell"
                        onClicked: {
                            if (typeof Quickshell.reload !== "function") {
                                page.toolsResult = "this build has no Quickshell.reload"
                                page.toolsOk = false
                                return
                            }
                            page.toolsResult = "reloading…"
                            page.toolsOk = true
                            Quickshell.reload(false)
                        }
                    }
                    HudButton {
                        label: "Open config folder"
                        onClicked: Quickshell.execDetached(["xdg-open", Quickshell.env("HOME") + "/.config/quickshell"])
                    }
                    HudButton {
                        label: "Copy version"
                        onClicked: Quickshell.execDetached(["sh", "-c",
                            "printf %s \"$1\" | wl-copy", "sh", page.qsVersion])
                    }
                }

                Item { width: 1; height: 6 }

                Text {
                    width: parent.width
                    text: page.qsLogTail !== "" ? page.qsLogTail : "log empty"
                    color: Hud.faint
                    font.family: Hud.font
                    font.pixelSize: Hud.sizeSmall
                    font.letterSpacing: 0
                    wrapMode: Text.WrapAnywhere
                    maximumLineCount: 10
                    elide: Text.ElideRight
                }

                HudButton {
                    label: "Read log"
                    onClicked: logProc.running = true
                }
            }
        }
    }

    property string notifResult: ""
    property bool notifOk: true

    Process {
        id: logProc
        command: ["sh", "-c", "qs log 2>&1 | tail -n 40"]
        stdout: StdioCollector {
            onStreamFinished: page.qsLogTail = text.trim()
        }
    }
}
