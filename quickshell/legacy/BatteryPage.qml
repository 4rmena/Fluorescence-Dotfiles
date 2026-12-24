import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.UPower
import "../"

// Battery page for the Dashboard. Lives in SettingsPages/ next to WifiPage.qml.
//   - percent, state, time left, power draw + sparkline  (UPower + sysfs power_now)
//   - health: capacity vs design, energy, cycles          (sysfs, read every 5 s)
//   - controls: charge limit, power profile, CPU cap      (helpers + PowerProfiles)
//
// Needs: /usr/local/bin/charge-limit and /usr/local/bin/cpu-cap with their
// sudoers rules (sudo -n, no password), power-profiles-daemon.
// Timers run only while the page is visible.
Item {
    id: page

    property string monoFont: "Noto Sans Mono"

    property real marginLeft: 0
    property real marginRight: 10
    property real marginTop: 0
    property real marginBottom: 0

    // ── Battery (UPower) ───────────────────────────────────────────
    readonly property var dev: UPower.displayDevice
    readonly property bool have: dev !== null && dev.ready
    // UPower reports a 0 to 1 fraction here, so scale it to 0 to 100
    readonly property real pct: have ? dev.percentage * 100 : 0
    readonly property bool charging: have && dev.state === UPowerDeviceState.Charging
    readonly property bool discharging: have && dev.state === UPowerDeviceState.Discharging

    readonly property string stateText: {
        if (!have) return "NO BATTERY"
        if (charging) return "CHARGING"
        if (discharging) return "DISCHARGING"
        if (dev.state === UPowerDeviceState.FullyCharged) return "FULL"
        if (!UPower.onBattery) return limitOn ? "HELD AT LIMIT" : "PLUGGED IN"
        return "IDLE"
    }

    readonly property real secs: !have ? 0 : (charging ? dev.timeToFull : (discharging ? dev.timeToEmpty : 0))
    readonly property string timeLabel: charging ? "TO FULL" : "REMAINING"

    function fmtDur(s) {
        if (!(s > 0)) return "—"
        const h = Math.floor(s / 3600)
        const m = Math.floor((s % 3600) / 60)
        return h > 0 ? h + "h " + m + "m" : m + "m"
    }

    // ── Power draw (sysfs, 2 s while visible) ──────────────────────
    property real watts: 0
    property var samples: []         // last 60 readings (about 2 minutes)

    FileView {
        id: powerFile
        path: "/sys/class/power_supply/BAT0/power_now"
        printErrors: false
        onLoaded: {
            const w = (parseFloat(text()) || 0) / 1000000
            page.watts = w
            const s = page.samples.slice(-59)
            s.push(w)
            page.samples = s
        }
    }

    Timer {
        interval: 2000
        running: page.visible
        repeat: true
        triggeredOnStart: true
        onTriggered: powerFile.reload()
    }

    // ── Everything else from sysfs (5 s while visible) ─────────────
    property bool limitKnown: false
    property bool limitOn: false
    property int cap: -1
    property real fullWh: 0
    property real designWh: 0
    property real nowWh: 0
    property int cycles: -1
    readonly property real healthPct: designWh > 0 ? fullWh / designWh * 100 : 0

    // glob, because the VPC2004:00 part can differ between machines
    readonly property string stateScript: [
        "b=/sys/class/power_supply/BAT0",
        "echo \"limit=$(cat /sys/bus/platform/drivers/ideapad_acpi/*/conservation_mode 2>/dev/null | head -n1)\"",
        "echo \"cap=$(cat /sys/devices/system/cpu/intel_pstate/max_perf_pct 2>/dev/null)\"",
        "echo \"full=$(cat $b/energy_full 2>/dev/null)\"",
        "echo \"design=$(cat $b/energy_full_design 2>/dev/null)\"",
        "echo \"now=$(cat $b/energy_now 2>/dev/null)\"",
        "echo \"cycles=$(cat $b/cycle_count 2>/dev/null)\""
    ].join("\n")

    property bool refreshAgain: false

    // re-reads right after every write; if a read is already running, run once more when it ends
    function refresh() {
        if (readProc.running) { refreshAgain = true; return }
        readProc.running = true
    }

    function parseState(txt) {
        const m = {}
        const lines = txt.split("\n")
        for (let i = 0; i < lines.length; i++) {
            const p = lines[i].indexOf("=")
            if (p < 0) continue
            m[lines[i].substring(0, p)] = lines[i].substring(p + 1).trim()
        }
        limitKnown = m.limit === "0" || m.limit === "1"
        limitOn = m.limit === "1"
        cap = (m.cap !== undefined && m.cap !== "") ? parseInt(m.cap) : -1
        fullWh = (parseFloat(m.full) || 0) / 1000000
        designWh = (parseFloat(m.design) || 0) / 1000000
        nowWh = (parseFloat(m.now) || 0) / 1000000
        cycles = (m.cycles !== undefined && m.cycles !== "") ? parseInt(m.cycles) : -1
    }

    Process {
        id: readProc
        command: ["sh", "-c", page.stateScript]
        stdout: StdioCollector { onStreamFinished: page.parseState(text) }
        onExited: {
            if (page.refreshAgain) {
                page.refreshAgain = false
                page.refresh()
            }
        }
    }

    Timer {
        interval: 5000
        running: page.visible
        repeat: true
        triggeredOnStart: true
        onTriggered: page.refresh()
    }

    // ── Writing (helpers run through sudo -n) ──────────────────────
    property string message: ""
    property bool messageErr: false

    function say(msg, err) {
        message = msg
        messageErr = err
        msgTimer.restart()
    }

    Timer { id: msgTimer; interval: 6000; onTriggered: page.message = "" }

    Process {
        id: writeProc
        property string what: ""
        stdout: StdioCollector {}
        stderr: StdioCollector { id: wErr }
        onExited: code => {
            Qt.callLater(function () {
                if (code !== 0) {
                    const e = wErr.text.trim()
                    page.say(writeProc.what + " failed" + (e !== "" ? ": " + e : ""), true)
                }
                page.refresh()
            })
        }
    }

    function write(what, cmd) {
        if (writeProc.running) return
        message = ""
        writeProc.what = what
        writeProc.command = cmd
        writeProc.running = true
    }

    function setLimit(on) {
        write("Charge limit", ["sudo", "-n", "/usr/local/bin/charge-limit", on ? "on" : "off"])
    }

    function setCap(v) {
        write("CPU cap", ["sudo", "-n", "/usr/local/bin/cpu-cap", String(v)])
    }

    function setProfile(p) {
        PowerProfiles.profile = p
    }

    // ── Reusable pieces ────────────────────────────────────────────
    // :: TITLE :: ──────────
    component Head: Item {
        id: hd
        property string title: ""
        width: parent ? parent.width : 0
        height: 26

        Text {
            id: hdText
            anchors { left: parent.left; verticalCenter: parent.verticalCenter }
            text: ":: " + hd.title + " ::"
            color: Theme.textDim
            font.family: page.monoFont
            font.pixelSize: Theme.textSizeSmall
            font.letterSpacing: 2
        }
        Rectangle {
            anchors { left: hdText.right; leftMargin: 10; right: parent.right; verticalCenter: parent.verticalCenter }
            height: 1
            color: Theme.border
        }
    }

    // label on the left, value on the right
    component KV: Item {
        id: kv
        property string k: ""
        property string v: ""
        width: parent ? parent.width : 0
        height: 18

        Text {
            anchors { left: parent.left; verticalCenter: parent.verticalCenter }
            text: kv.k
            color: Theme.textDim
            font.family: page.monoFont
            font.pixelSize: Theme.textSizeSmall
            font.letterSpacing: 1
        }
        Text {
            anchors { right: parent.right; verticalCenter: parent.verticalCenter }
            text: kv.v
            color: Theme.text
            font.family: page.monoFont
            font.pixelSize: Theme.textSizeGroup
        }
    }

    // one selectable option
    component Choice: Rectangle {
        id: ch
        property string label: ""
        property bool on: false
        signal clicked()

        height: 30
        radius: 0
        opacity: enabled ? 1.0 : 0.35
        color: on ? Theme.alpha(Theme.accent, 0.12)
             : chMa.containsMouse ? Theme.alpha(Theme.text, 0.06) : "#00000000"
        border.width: 1
        border.color: on ? Theme.accent : Theme.border

        Text {
            anchors.centerIn: parent
            text: ch.label
            color: ch.on ? Theme.accent : Theme.textDim
            font.family: page.monoFont
            font.pixelSize: Theme.textSizeSmall
            font.letterSpacing: 1
        }
        MouseArea {
            id: chMa
            anchors.fill: parent
            hoverEnabled: true
            enabled: ch.enabled
            cursorShape: Qt.PointingHandCursor
            onClicked: ch.clicked()
        }
    }

    // ── Layout ─────────────────────────────────────────────────────
    Column {
        anchors.fill: parent
        anchors.leftMargin: page.marginLeft; anchors.rightMargin: page.marginRight
        anchors.topMargin: page.marginTop; anchors.bottomMargin: page.marginBottom
        spacing: 14

        Text {
            text: "BATTERY"
            color: Theme.text
            font.family: page.monoFont
            font.pixelSize: Theme.textSizeTitle
            font.letterSpacing: 3
        }
        Rectangle { width: parent.width; height: 1; color: Theme.border }

        Item {
            id: scrollBox
            width: parent.width
            height: parent.height - y

            Flickable {
                id: flick
                anchors.fill: parent
                clip: true
                contentWidth: width
                contentHeight: body.implicitHeight + 12
                boundsBehavior: Flickable.StopAtBounds

                Column {
                    id: body
                    width: flick.width
                    spacing: 8

                    // ===== STATUS =====
                    Head { title: "STATUS" }

                    Item {
                        width: parent.width
                        height: 54

                        Text {
                            anchors { left: parent.left; verticalCenter: parent.verticalCenter }
                            text: page.have ? Math.round(page.pct) + "%" : "—"
                            color: Theme.text
                            font.family: page.monoFont
                            font.pixelSize: 44
                            font.bold: true
                        }
                        Column {
                            anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                            spacing: 4

                            Text {
                                anchors.right: parent.right
                                text: page.stateText
                                color: Theme.accent
                                font.family: page.monoFont
                                font.pixelSize: Theme.textSizeGroup
                                font.letterSpacing: 2
                            }
                            Text {
                                anchors.right: parent.right
                                text: page.fmtDur(page.secs) + (page.secs > 0 ? "  " + page.timeLabel : "")
                                color: Theme.textDim
                                font.family: page.monoFont
                                font.pixelSize: Theme.textSizeSmall
                                font.letterSpacing: 1
                            }
                        }
                    }

                    // charge gauge
                    Rectangle {
                        width: parent.width
                        height: 10
                        color: "#00000000"
                        border.width: 1
                        border.color: Theme.border

                        Rectangle {
                            x: 2; y: 2
                            height: parent.height - 4
                            width: Math.max(0, (parent.width - 4) * Math.min(1, page.pct / 100))
                            color: Theme.accent
                            Behavior on width { NumberAnimation { duration: 300; easing.type: Easing.OutCubic } }
                        }
                    }

                    KV { k: "SOURCE"; v: UPower.onBattery ? "BATTERY" : "AC" }
                    KV {
                        k: "POWER"
                        v: page.watts.toFixed(1) + " W" + (page.charging ? "  IN" : page.discharging ? "  OUT" : "")
                    }

                    // power draw, last ~2 minutes
                    Canvas {
                        id: spark
                        width: parent.width
                        height: 44

                        onWidthChanged: requestPaint()
                        onPaint: {
                            const ctx = getContext("2d")
                            ctx.reset()

                            ctx.lineWidth = 1
                            ctx.strokeStyle = Theme.border
                            ctx.beginPath()
                            ctx.moveTo(0, height - 0.5)
                            ctx.lineTo(width, height - 0.5)
                            ctx.stroke()

                            const s = page.samples
                            if (s.length < 2) return

                            let mx = 5
                            for (let i = 0; i < s.length; i++) if (s[i] > mx) mx = s[i]
                            mx *= 1.15

                            const step = width / 59
                            ctx.lineWidth = 1.5
                            ctx.strokeStyle = Theme.accent
                            ctx.beginPath()
                            for (let i = 0; i < s.length; i++) {
                                const x = width - (s.length - 1 - i) * step
                                const y = height - 3 - (s[i] / mx) * (height - 6)
                                if (i === 0) ctx.moveTo(x, y)
                                else ctx.lineTo(x, y)
                            }
                            ctx.stroke()
                        }

                        Connections {
                            target: page
                            function onSamplesChanged() { spark.requestPaint() }
                        }
                    }

                    // ===== HEALTH =====
                    Item { width: 1; height: 6 }
                    Head { title: "HEALTH" }

                    KV { k: "HEALTH"; v: page.designWh > 0 ? Math.round(page.healthPct) + "%" : "—" }
                    KV {
                        k: "CAPACITY"
                        v: page.designWh > 0 ? page.fullWh.toFixed(1) + " / " + page.designWh.toFixed(1) + " Wh" : "—"
                    }
                    KV {
                        k: "ENERGY"
                        v: page.fullWh > 0 ? page.nowWh.toFixed(1) + " / " + page.fullWh.toFixed(1) + " Wh" : "—"
                    }
                    KV { k: "CYCLES"; v: page.cycles >= 0 ? String(page.cycles) : "—" }

                    // ===== CONTROLS =====
                    Item { width: 1; height: 6 }
                    Head { title: "CONTROLS" }

                    // charge limit
                    Item {
                        width: parent.width
                        height: 40

                        Column {
                            anchors { left: parent.left; verticalCenter: parent.verticalCenter }
                            spacing: 3
                            Text {
                                text: "CHARGE LIMIT"
                                color: Theme.textDim
                                font.family: page.monoFont
                                font.pixelSize: Theme.textSizeSmall
                                font.letterSpacing: 2
                            }
                            Text {
                                text: !page.limitKnown ? "Not available on this machine"
                                    : page.limitOn ? "Stops charging at about 80%" : "Charges to 100%"
                                color: Theme.textFaint
                                font.family: page.monoFont
                                font.pixelSize: Theme.textSizeSmall
                            }
                        }
                        Row {
                            anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                            spacing: 6
                            Choice {
                                width: 56
                                label: "ON"
                                on: page.limitKnown && page.limitOn
                                enabled: page.limitKnown && !writeProc.running
                                onClicked: page.setLimit(true)
                            }
                            Choice {
                                width: 56
                                label: "OFF"
                                on: page.limitKnown && !page.limitOn
                                enabled: page.limitKnown && !writeProc.running
                                onClicked: page.setLimit(false)
                            }
                        }
                    }

                    // power profile
                    Text {
                        text: "POWER PROFILE"
                        color: Theme.textDim
                        font.family: page.monoFont
                        font.pixelSize: Theme.textSizeSmall
                        font.letterSpacing: 2
                    }
                    Row {
                        width: parent.width
                        spacing: 6
                        Choice {
                            width: (parent.width - 12) / 3
                            label: "SAVER"
                            on: PowerProfiles.profile === PowerProfile.PowerSaver
                            onClicked: page.setProfile(PowerProfile.PowerSaver)
                        }
                        Choice {
                            width: (parent.width - 12) / 3
                            label: "BALANCED"
                            on: PowerProfiles.profile === PowerProfile.Balanced
                            onClicked: page.setProfile(PowerProfile.Balanced)
                        }
                        Choice {
                            width: (parent.width - 12) / 3
                            label: "PERFORMANCE"
                            on: PowerProfiles.profile === PowerProfile.Performance
                            enabled: PowerProfiles.hasPerformanceProfile
                            onClicked: page.setProfile(PowerProfile.Performance)
                        }
                    }
                    Text {
                        visible: PowerProfiles.profile === PowerProfile.PowerSaver
                        width: parent.width
                        wrapMode: Text.WordWrap
                        text: "STATUS  power-saver turns the keyboard lights off on this machine"
                        color: Theme.textDim
                        font.family: page.monoFont
                        font.pixelSize: Theme.textSizeSmall
                        font.letterSpacing: 1
                    }

                    // CPU cap
                    Item { width: 1; height: 2 }
                    Text {
                        text: "CPU CAP" + (page.cap >= 0 ? "  ·  " + page.cap + "%" : "")
                        color: Theme.textDim
                        font.family: page.monoFont
                        font.pixelSize: Theme.textSizeSmall
                        font.letterSpacing: 2
                    }
                    Row {
                        width: parent.width
                        spacing: 6
                        Choice {
                            width: (parent.width - 12) / 3
                            label: "SAVER 70"
                            on: page.cap === 70
                            enabled: !writeProc.running
                            onClicked: page.setCap(70)
                        }
                        Choice {
                            width: (parent.width - 12) / 3
                            label: "BALANCED 85"
                            on: page.cap === 85
                            enabled: !writeProc.running
                            onClicked: page.setCap(85)
                        }
                        Choice {
                            width: (parent.width - 12) / 3
                            label: "FULL 100"
                            on: page.cap === 100
                            enabled: !writeProc.running
                            onClicked: page.setCap(100)
                        }
                    }
                    Text {
                        width: parent.width
                        wrapMode: Text.WordWrap
                        text: "The cap resets to 70 on battery and 100 on AC at the next plug or unplug."
                        color: Theme.textFaint
                        font.family: page.monoFont
                        font.pixelSize: Theme.textSizeSmall
                    }

                    // result of the last write
                    Text {
                        visible: page.message !== ""
                        width: parent.width
                        wrapMode: Text.WordWrap
                        text: page.message
                        color: page.messageErr ? Theme.danger : Theme.accent
                        font.family: page.monoFont
                        font.pixelSize: Theme.textSizeSmall
                        font.letterSpacing: 1
                    }
                }
            }
        }
    }
}
