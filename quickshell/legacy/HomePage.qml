import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Networking
import Quickshell.Bluetooth
import Quickshell.Services.UPower
import "../"

// Home page: one-glance status tiles plus quick toggles.
// Lives in SettingsPages/ next to WifiPage.qml.
// Emits navigate("WifiPage") etc. so Dashboard.qml can switch pages.
Item {
    id: page

    property string monoFont: "Noto Sans Mono"
    readonly property bool live: page.visible

    signal navigate(string target)

    // ── live state ─────────────────────────────────────────────────
    property real cpu: 0
    property real lastTot: 0
    property real lastIdle: 0
    property real memTotal: 0
    property real memAvail: 0
    property real swapTotal: 0
    property real swapFree: 0
    property real downSpeed: 0
    property real upSpeed: 0
    property real lastRx: -1
    property real lastTx: -1
    property real lastTs: 0

    property int cap: 100
    property string gpu: ""
    property real temp: -1
    property bool chargeLimit: false
    property bool dnd: false

    property string host: "—"
    property string kernel: "—"
    property int uptimeS: 0
    property real rootSize: 0
    property real rootUsed: 0
    property real rootAvail: 0
    property string rootFs: "—"
    property int failedUnits: 0

    SystemClock { id: clk; precision: SystemClock.Minutes }

    // ── helpers ────────────────────────────────────────────────────
    function fmtBytes(b) {
        const u = ["B", "KB", "MB", "GB", "TB"]
        let i = 0, v = b
        while (v >= 1000 && i < u.length - 1) { v /= 1000; i++ }
        return v.toFixed(i === 0 || v >= 100 ? 0 : 1) + " " + u[i]
    }
    function fmtSpeed(bps) {
        if (bps < 1024) return bps.toFixed(0) + " B/s"
        if (bps < 1048576) return (bps / 1024).toFixed(1) + " KB/s"
        return (bps / 1048576).toFixed(1) + " MB/s"
    }
    function fmtUptime(s) {
        const d = Math.floor(s / 86400), h = Math.floor(s % 86400 / 3600), m = Math.floor(s % 3600 / 60)
        return (d > 0 ? d + "d " : "") + h + "h " + m + "m"
    }

    // Wi-Fi device and current network (same lookup as WifiPage)
    readonly property var wifiDev: {
        const d = Networking.devices.values
        for (let i = 0; i < d.length; i++)
            if (d[i].scannerEnabled !== undefined) return d[i]
        return null
    }
    readonly property var current: {
        if (!wifiDev) return null
        const n = wifiDev.networks.values
        for (let i = 0; i < n.length; i++)
            if (n[i].connected) return n[i]
        return null
    }

    // Bluetooth
    readonly property var btAdapter: Bluetooth.defaultAdapter
    readonly property int btConnected: {
        const d = Bluetooth.devices.values
        let n = 0
        for (let i = 0; i < d.length; i++) if (d[i].connected) n++
        return n
    }

    // Battery / power
    readonly property var bat: UPower.displayDevice
    readonly property real batPct: bat && bat.ready ? bat.percentage : -1
    readonly property string profileText: {
        switch (PowerProfiles.profile) {
        case PowerProfile.PowerSaver:  return "POWER SAVER"
        case PowerProfile.Performance: return "PERFORMANCE"
        default:                       return "BALANCED"
        }
    }

    readonly property real rootPct: rootSize > 0 ? rootUsed / rootSize : 0
    readonly property real memPct: memTotal > 0 ? (memTotal - memAvail) / memTotal : 0

    // Only red thing on the page: things that need you
    readonly property var attention: {
        const a = []
        if (UPower.onBattery && batPct >= 0 && batPct <= 20) a.push("BATTERY " + Math.round(batPct) + "%")
        if (failedUnits > 0) a.push(failedUnits + " FAILED UNIT" + (failedUnits > 1 ? "S" : ""))
        if (rootPct > 0.9) a.push("ROOT " + Math.round(rootPct * 100) + "% FULL")
        return a
    }

    // ── fast sampling (2 s while visible) ──────────────────────────
    FileView {
        id: statF
        path: "/proc/stat"
        onLoaded: {
            const f = text().split("\n")[0].trim().split(/\s+/).slice(1).map(Number)
            const idle = f[3] + (f[4] || 0)
            const tot = f.reduce((a, b) => a + b, 0)
            if (page.lastTot > 0 && tot > page.lastTot)
                page.cpu = Math.max(0, Math.min(1, 1 - (idle - page.lastIdle) / (tot - page.lastTot)))
            page.lastTot = tot
            page.lastIdle = idle
        }
    }

    FileView {
        id: memF
        path: "/proc/meminfo"
        onLoaded: {
            const g = k => {
                const m = new RegExp("^" + k + ":\\s+(\\d+)", "m").exec(text())
                return m ? parseFloat(m[1]) * 1024 : 0
            }
            page.memTotal = g("MemTotal")
            page.memAvail = g("MemAvailable")
            page.swapTotal = g("SwapTotal")
            page.swapFree = g("SwapFree")
        }
    }

    FileView {
        id: netF
        path: "/proc/net/dev"
        onLoaded: {
            const lines = text().split("\n")
            let rx = 0, tx = 0
            for (let i = 2; i < lines.length; ++i) {
                const line = lines[i].trim()
                if (!line) continue
                const idx = line.indexOf(":")
                if (idx < 0) continue
                const name = line.slice(0, idx).trim()
                if (name === "lo" || name.indexOf("veth") === 0 || name.indexOf("docker") === 0
                    || name.indexOf("br-") === 0 || name.indexOf("virbr") === 0) continue
                const p = line.slice(idx + 1).trim().split(/\s+/)
                rx += parseFloat(p[0]) || 0
                tx += parseFloat(p[8]) || 0
            }
            const now = Date.now()
            if (page.lastTs > 0) {
                const dt = (now - page.lastTs) / 1000
                if (dt > 0) {
                    page.downSpeed = Math.max(0, (rx - page.lastRx) / dt)
                    page.upSpeed = Math.max(0, (tx - page.lastTx) / dt)
                }
            }
            page.lastRx = rx
            page.lastTx = tx
            page.lastTs = now
        }
    }

    // sysfs values. The dGPU state is read from runtime_status only, never nvidia-smi (it wakes the card).
    Process {
        id: sampleProc
        command: ["sh", "-c", [
            "echo cap=$(cat /sys/devices/system/cpu/intel_pstate/max_perf_pct 2>/dev/null)",
            "echo gpu=$(cat /sys/bus/pci/devices/0000:01:00.0/power/runtime_status 2>/dev/null)",
            "echo cl=$(cat /sys/bus/platform/drivers/ideapad_acpi/*/conservation_mode 2>/dev/null | head -n1)",
            "for z in /sys/class/thermal/thermal_zone*; do",
            "  if [ \"$(cat $z/type 2>/dev/null)\" = x86_pkg_temp ]; then echo temp=$(cat $z/temp); break; fi",
            "done"
        ].join("\n")]
        stdout: StdioCollector {
            onStreamFinished: {
                const lines = text.split("\n")
                for (let i = 0; i < lines.length; i++) {
                    const p = lines[i].indexOf("=")
                    if (p < 0) continue
                    const k = lines[i].substring(0, p)
                    const v = lines[i].substring(p + 1).trim()
                    if (k === "cap") page.cap = parseInt(v) || 100
                    else if (k === "gpu") page.gpu = v
                    else if (k === "cl") page.chargeLimit = v === "1"
                    else if (k === "temp") page.temp = (parseInt(v) || 0) / 1000
                }
            }
        }
    }

    Process {
        id: dndProc
        command: ["qs", "ipc", "call", "notifications", "isDnd"]
        stdout: StdioCollector { onStreamFinished: page.dnd = text.trim() === "true" }
    }

    Timer {
        interval: 2000
        running: page.live
        repeat: true
        triggeredOnStart: true
        onTriggered: {
            statF.reload()
            memF.reload()
            netF.reload()
            if (!sampleProc.running) sampleProc.running = true
            if (!dndProc.running) dndProc.running = true
        }
    }

    // ── slow sampling (hostname, uptime, root usage, failed units) ──
    Process {
        id: slowProc
        command: ["sh", "-c", [
            "echo \"host|$(hostname)\"",
            "echo \"kernel|$(uname -r)\"",
            "echo \"up|$(cut -d. -f1 /proc/uptime)\"",
            "echo \"df|$(df -B1 --output=size,used,avail,fstype / | tail -n1)\"",
            "echo \"failed|$(systemctl --failed --no-legend --plain 2>/dev/null | wc -l)\""
        ].join("\n")]
        stdout: StdioCollector {
            onStreamFinished: {
                const lines = text.split("\n")
                for (let i = 0; i < lines.length; i++) {
                    const p = lines[i].indexOf("|")
                    if (p < 0) continue
                    const k = lines[i].substring(0, p)
                    const v = lines[i].substring(p + 1).trim()
                    if (k === "host") page.host = v
                    else if (k === "kernel") page.kernel = v
                    else if (k === "up") page.uptimeS = parseInt(v) || 0
                    else if (k === "failed") page.failedUnits = parseInt(v) || 0
                    else if (k === "df") {
                        const f = v.split(/\s+/)
                        if (f.length >= 4) {
                            page.rootSize = parseFloat(f[0]) || 0
                            page.rootUsed = parseFloat(f[1]) || 0
                            page.rootAvail = parseFloat(f[2]) || 0
                            page.rootFs = f[3]
                        }
                    }
                }
            }
        }
    }

    Timer {
        interval: 30000
        running: page.live
        repeat: true
        triggeredOnStart: true
        onTriggered: if (!slowProc.running) slowProc.running = true
    }

    // ── toggle actions ─────────────────────────────────────────────
    Process {
        id: dndToggle
        command: ["qs", "ipc", "call", "notifications", "dnd"]
        onExited: dndProc.running = true
    }

    Process {
        id: clToggle
        onExited: sampleProc.running = true
    }
    function toggleChargeLimit() {
        if (clToggle.running) return
        clToggle.command = ["sudo", "-n", "/usr/local/bin/charge-limit", page.chargeLimit ? "off" : "on"]
        clToggle.running = true
    }

    // ── reusable pieces ────────────────────────────────────────────
    // tile with bracket corners (top-left and bottom-right) and a :: TITLE :: header
    component Tile: Rectangle {
        id: t
        property string title: ""
        property bool clickable: false
        readonly property int arm: 8
        default property alias content: body.data
        signal clicked()

        color: "#00000000"
        border.width: 1
        border.color: Theme.border

        MouseArea {
            anchors.fill: parent
            enabled: t.clickable
            hoverEnabled: true
            cursorShape: t.clickable ? Qt.PointingHandCursor : Qt.ArrowCursor
            onClicked: t.clicked()
        }

        Rectangle { x: 0; y: 0; width: t.arm; height: 1; color: Theme.text }
        Rectangle { x: 0; y: 0; width: 1; height: t.arm; color: Theme.text }
        Rectangle { x: t.width - t.arm; y: t.height - 1; width: t.arm; height: 1; color: Theme.text }
        Rectangle { x: t.width - 1; y: t.height - t.arm; width: 1; height: t.arm; color: Theme.text }

        Text {
            x: 12
            y: 9
            text: ":: " + t.title + " ::"
            color: Theme.textDim
            font.family: page.monoFont
            font.pixelSize: Theme.textSizeSmall
            font.letterSpacing: 2
        }

        Item {
            id: body
            anchors { fill: parent; margins: 12; topMargin: 32 }
        }
    }

    // thin usage bar
    component Meter: Item {
        id: m
        property real value: 0
        property color fill: Theme.accent
        height: 4
        Rectangle { anchors.fill: parent; color: Theme.alpha(Theme.textFaint, 0.25) }
        Rectangle {
            width: m.width * Math.max(0, Math.min(1, m.value))
            height: m.height
            color: m.fill
            Behavior on width { NumberAnimation { duration: 300; easing.type: Easing.OutCubic } }
        }
    }

    component Big: Text {
        color: Theme.text
        font.family: page.monoFont
        font.pixelSize: 24
        font.bold: true
    }

    component Sub: Text {
        color: Theme.textDim
        font.family: page.monoFont
        font.pixelSize: Theme.textSizeSmall
        elide: Text.ElideRight
    }

    // [ LABEL ] toggle
    component Toggle: Rectangle {
        id: tg
        property string label: ""
        property bool on: false
        property bool enabledTg: true
        readonly property int arm: 8
        signal clicked()

        height: 34
        opacity: enabledTg ? 1 : 0.4
        color: on ? Theme.alpha(Theme.accent, 0.12)
             : tgMa.containsMouse ? Theme.alpha(Theme.text, 0.06) : "#00000000"
        readonly property color edge: on ? Theme.accent : Theme.border
        border.width: 1
        border.color: edge

        Text {
            anchors.centerIn: parent
            text: tg.label + "  " + (tg.on ? "ON" : "OFF")
            color: tg.on ? Theme.accent : Theme.textDim
            font.family: page.monoFont
            font.pixelSize: Theme.textSizeSmall
            font.letterSpacing: 1
            font.bold: tg.on
        }
        MouseArea {
            id: tgMa
            anchors.fill: parent
            hoverEnabled: true
            enabled: tg.enabledTg
            cursorShape: Qt.PointingHandCursor
            onClicked: tg.clicked()
        }
    }

    // ── layout ─────────────────────────────────────────────────────
    Column {
        anchors.fill: parent
        anchors.rightMargin: 10
        spacing: 12

        // header
        Item {
            width: parent.width
            height: 24

            Text {
                anchors { left: parent.left; verticalCenter: parent.verticalCenter }
                text: "HOME"
                color: Theme.text
                font.family: page.monoFont
                font.pixelSize: Theme.textSizeTitle
                font.letterSpacing: 3
            }
            Text {
                anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                text: page.host + "  //  " + page.kernel + "  //  UP " + page.fmtUptime(page.uptimeS)
                      + "  //  " + Qt.formatDateTime(clk.date, "HH:mm")
                color: Theme.textDim
                font.family: page.monoFont
                font.pixelSize: Theme.textSizeSmall
                font.letterSpacing: 1
            }
        }

        Rectangle { width: parent.width; height: 1; color: Theme.border }

        // attention line (red, only when something needs you)
        Text {
            visible: page.attention.length > 0
            width: parent.width
            wrapMode: Text.WordWrap
            text: "!! " + page.attention.join("  //  ")
            color: Theme.danger
            font.family: page.monoFont
            font.pixelSize: Theme.textSizeSmall
            font.letterSpacing: 1
        }

        // four stat tiles
        Row {
            id: stats
            width: parent.width
            height: 104
            spacing: 10
            readonly property real w: (width - spacing * 3) / 4

            Tile {
                width: stats.w; height: parent.height
                title: "CPU"
                Column {
                    width: parent.width
                    spacing: 6
                    Big { text: Math.round(page.cpu * 100) + "%" }
                    Meter { width: parent.width; value: page.cpu }
                    Sub {
                        width: parent.width
                        text: (page.temp >= 0 ? Math.round(page.temp) + "°C  ·  " : "") + "CAP " + page.cap + "%"
                    }
                }
            }

            Tile {
                width: stats.w; height: parent.height
                title: "RAM"
                Column {
                    width: parent.width
                    spacing: 6
                    Big { text: Math.round(page.memPct * 100) + "%" }
                    Meter { width: parent.width; value: page.memPct; fill: page.memPct > 0.9 ? Theme.danger : Theme.accent }
                    Sub {
                        width: parent.width
                        text: page.fmtBytes(page.memTotal - page.memAvail) + " / " + page.fmtBytes(page.memTotal)
                    }
                }
            }

            Tile {
                width: stats.w; height: parent.height
                title: "GPU"
                Column {
                    width: parent.width
                    spacing: 6
                    Big {
                        text: page.gpu === "suspended" ? "SLEEP" : page.gpu === "active" ? "ACTIVE" : "—"
                        font.pixelSize: 20
                        color: page.gpu === "active" ? Theme.accent : Theme.text
                    }
                    Sub { width: parent.width; text: "RTX 2050" }
                    Sub { width: parent.width; text: page.gpu !== "" ? page.gpu : "unknown" }
                }
            }

            Tile {
                width: stats.w; height: parent.height
                title: "POWER"
                Column {
                    width: parent.width
                    spacing: 6
                    Big {
                        text: page.batPct >= 0 ? Math.round(page.batPct) + "%" : "--%"
                        color: UPower.onBattery && page.batPct >= 0 && page.batPct <= 20 ? Theme.danger : Theme.text
                    }
                    Meter { width: parent.width; value: page.batPct / 100 }
                    Sub {
                        width: parent.width
                        text: (UPower.onBattery ? "BATTERY" : "AC") + (page.chargeLimit ? "  ·  LIMIT 80" : "")
                    }
                }
            }
        }

        // link + storage
        Row {
            id: wide
            width: parent.width
            height: 132
            spacing: 10
            readonly property real w: (width - spacing) / 2

            Tile {
                width: wide.w; height: parent.height
                title: "LINK"
                clickable: true
                onClicked: page.navigate("WifiPage")

                Column {
                    width: parent.width
                    spacing: 5

                    Text {
                        width: parent.width
                        elide: Text.ElideRight
                        text: !Networking.wifiEnabled ? "WI-FI OFF"
                            : page.current ? page.current.name : "NOT CONNECTED"
                        color: Theme.text
                        font.family: page.monoFont
                        font.pixelSize: Theme.textSizeSection
                        font.bold: true
                    }
                    Sub {
                        width: parent.width
                        visible: page.current !== null && Networking.wifiEnabled
                        text: page.current
                            ? Math.round(page.current.signalStrength * 100) + "%  ·  "
                              + (Networking.connectivity === NetworkConnectivity.Full ? "ONLINE" : "NO INTERNET")
                            : ""
                    }
                    Sub { width: parent.width; text: "↓ " + page.fmtSpeed(page.downSpeed) + "   ↑ " + page.fmtSpeed(page.upSpeed) }
                    Sub {
                        width: parent.width
                        text: !page.btAdapter ? "BLUETOOTH: NO ADAPTER"
                            : !page.btAdapter.enabled ? "BLUETOOTH OFF"
                            : "BLUETOOTH: " + page.btConnected + (page.btConnected === 1 ? " DEVICE" : " DEVICES")
                    }
                }
            }

            Tile {
                width: wide.w; height: parent.height
                title: "STORAGE"
                // not clickable yet; link this to the Disk Center rebuild later

                Column {
                    width: parent.width
                    spacing: 6
                    Big { text: Math.round(page.rootPct * 100) + "%"; font.pixelSize: 20 }
                    Meter { width: parent.width; value: page.rootPct; fill: page.rootPct > 0.9 ? Theme.danger : Theme.accent }
                    Sub { width: parent.width; text: page.fmtBytes(page.rootUsed) + " used of " + page.fmtBytes(page.rootSize) }
                    Sub { width: parent.width; text: page.fmtBytes(page.rootAvail) + " free  ·  " + page.rootFs }
                }
            }
        }

        // quick toggles
        Row {
            id: toggles
            width: parent.width
            spacing: 10
            readonly property real w: (width - spacing * 3) / 4

            Toggle {
                width: toggles.w
                label: "WI-FI"
                on: Networking.wifiEnabled
                enabledTg: Networking.wifiHardwareEnabled
                onClicked: Networking.wifiEnabled = !Networking.wifiEnabled
            }
            Toggle {
                width: toggles.w
                label: "BLUETOOTH"
                on: page.btAdapter !== null && page.btAdapter.enabled
                enabledTg: page.btAdapter !== null
                onClicked: page.btAdapter.enabled = !page.btAdapter.enabled
            }
            Toggle {
                width: toggles.w
                label: "DND"
                on: page.dnd
                onClicked: dndToggle.running = true
            }
            Toggle {
                width: toggles.w
                label: "CHARGE LIMIT"
                on: page.chargeLimit
                onClicked: page.toggleChargeLimit()
            }
        }
    }
}
