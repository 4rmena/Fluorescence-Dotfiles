import Quickshell
import Quickshell.Wayland
import QtQuick
import Quickshell.Io
import Quickshell.Services.UPower
import Quickshell.Hyprland
import Quickshell.Services.Pipewire
import Quickshell.Bluetooth
import QtQuick.Effects
import "."

PanelWindow {
    id: root
    property int perfCap: 100

    anchors.top: true
    anchors.left: true
    anchors.right: true

    // Driven by the Quickshell page. ShellSettings defaults to 25, so the bar is
    // pixel-identical until the value is changed there.
    readonly property int itemGap: ShellSettings.barItemGap
    readonly property int wsCount: ShellSettings.barWorkspaceCount

    implicitHeight: 42
    color: "#00000000"

    // ---- battery information ----
    readonly property var battery:
        UPower.devices.values.find(d => d.isLaptopBattery)
        ?? (UPower.displayDevice && UPower.displayDevice.isPresent
            && UPower.displayDevice.type === UPowerDeviceType.Battery
            ? UPower.displayDevice : null)

    readonly property int batteryPercentage: 
        battery ? Math.round(battery.percentage * 100) : 0

    readonly property bool pluggedIn:
        battery !== null && !UPower.onBattery

    // ---- 80% charge-limit detection ----
    readonly property bool suspended:
        pluggedIn
        && batteryPercentage >= 80
        && batteryPercentage <= 85
        && battery.state !== UPowerDeviceState.Charging

    readonly property bool charging:
        battery !== null
        && (battery.state === UPowerDeviceState.Charging
            || battery.state === UPowerDeviceState.PendingCharge
            || suspended)

    // ---- charge limit (conservation mode) ----
    property bool limitOn: false

    // ---- volume ----
    readonly property var sink: Pipewire.defaultAudioSink
    readonly property real volume: sink?.audio ? sink.audio.volume : 0
    readonly property bool muted: sink?.audio ? sink.audio.muted : false

    // PipeWire values only update while the node is tracked
    PwObjectTracker { objects: [ root.sink ] }

    // ---- bluetooth ----
    readonly property var btAdapter: Bluetooth.defaultAdapter
    readonly property bool btOn: btAdapter ? btAdapter.enabled : false
    readonly property bool btConnected: btOn && Bluetooth.devices.values.some(d => d.connected)

    // ---- wifi (via nmcli) ----
    property bool wifiEnabled: false
    property bool wifiConnected: false
    property int wifiSignal: 0

    // ---- caffeine (idle inhibitor) ----
    // Owned by AppState so the System page's CAFE tile and this cup stay in sync.
    readonly property bool caffeine: AppState.caffeine

    IdleInhibitor {
        window: root
        enabled: AppState.caffeine
    }

    Process {
        id: wifiProc
        command: ["sh", "-c",
            "echo \"$(nmcli radio wifi)|$(nmcli -t -f IN-USE,SIGNAL dev wifi | grep '^\\*' | cut -d: -f2)\""]
        stdout: StdioCollector {
            onStreamFinished: {
                const parts = text.trim().split("|")
                root.wifiEnabled = parts[0] === "enabled"
                root.wifiConnected = parts.length > 1 && parts[1] !== ""
                root.wifiSignal = parseInt(parts[1]) || 0
            }
        }
    }

    Process {
        id: wifiToggle
        onExited: wifiProc.running = true
    }

    Timer {
        interval: 5000
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: wifiProc.running = true
    }

    FileView {
        id: limitFile
        // use the exact path from your ls output (the VPC2004:00 part may differ)
        path: "/sys/bus/platform/drivers/ideapad_acpi/VPC2004:00/conservation_mode"
        onLoaded: root.limitOn = text().trim() === "1"
    }

    Process {
        id: limitSet
        onExited: limitFile.reload()
    }

    Timer {
        interval: 5000
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: limitFile.reload()
    }

    // ---- Arch logo ----
    Text {
        id: archLogo
        anchors.left: parent.left
        anchors.leftMargin: root.itemGap
        anchors.verticalCenter: parent.verticalCenter
        anchors.verticalCenterOffset: 3

        text: ""
        color: "#ffffff"
        font.family: "JetBrainsMono Nerd Font"
        font.pixelSize: 20
    }

    // ---- Workspace indicators ----
    Row {
        id: workspaces
        anchors.left: archLogo.right
        anchors.leftMargin: root.itemGap
        anchors.verticalCenter: parent.verticalCenter
        anchors.verticalCenterOffset: 5
        spacing: root.itemGap

        Component.onCompleted: if (fw && fw.id > 0) focusedId = fw.id

        readonly property color activeColor: "#ffffff"
        readonly property color occupiedColor: "#9a9a9a"
        readonly property color emptyColor: "#555555"
        readonly property color specialOccupiedColor: '#ffffff'
        readonly property var specials: [
            { name: "music",         label: "Music"          },
            { name: "notion",        label: "Notion"         },
            { name: "sysmon",        label: "System"         },
            { name: "communication", label: "Communication"  },
        ]
        property int focusedId: 1
        readonly property var fw: Hyprland.focusedWorkspace
        onFwChanged: if (fw && fw.id > 0) focusedId = fw.id

        readonly property int maxVisible: root.wsCount
        readonly property int visibleCount: root.wsCount
        readonly property int startId:
            // centred window of `visibleCount` slots, clamped to 1..20
            Math.max(1, Math.min(21 - visibleCount, focusedId - Math.floor(visibleCount / 2)))

        function roman(n) {
            const map = [
                    [10, "X"],
                    [9, "IX"],
                    [8, "IIX "],
                    [7, "VII "],
                    [6, "VI"],
                    [5, "V"],
                    [4, "IV"],
                    [3, "III"],
                    [2, "II "],
                    [1, "I"]
                    ]
            let s = ""
            for (const [v, r] of map) {
                while (n >= v) { s += r; n -= v }
            }
            return s
        }

        Item {
            id: numberStrip
            readonly property real slotW: 36
            readonly property real slotH: 22
            readonly property int maxWs: 20
            readonly property real totalW: slotW * workspaces.visibleCount
            readonly property real cellW: slotW
            width: totalW
            height: slotH
            clip: true

            Repeater {
                model: numberStrip.maxWs
                delegate: Item {
                    id: nws
                    required property int index

                    property int pos: wsId - workspaces.startId
                    property bool inWindow: pos >= 0 && pos < workspaces.visibleCount
                    x: pos * numberStrip.slotW
                    width: numberStrip.slotW

                    property int wsId: index + 1


                    property bool active: workspaces.focusedId === wsId
                    property bool occupied: Hyprland.toplevels.values.some(t => t.workspace && t.workspace.id === wsId)

                    height: numberStrip.slotH

                    opacity: inWindow ? 1 : 0
                    visible: opacity > 0

                    Behavior on x { NumberAnimation { duration: 240; easing.type: Easing.OutCubic } }
                    Behavior on opacity { NumberAnimation { duration: 180 } }

                    Text {
                        id: numLabel
                        anchors.centerIn: parent
                        text: workspaces.roman(nws.wsId)
                        font.family: "JetBrainsMono Nerd Font"
                        font.pixelSize: 15
                        transform: Translate { y: -2 }
                        font.weight: nws.active ? Font.Medium : Font.Normal
                        color: nws.active ? workspaces.activeColor
                             : nws.occupied ? workspaces.occupiedColor
                             : workspaces.emptyColor
                        Behavior on color { ColorAnimation { duration: 150 } }
                    }
                }
            }
        }

        Row{
            spacing: 20
            Repeater {
                // only the enabled labels, in the bar's canonical order
                model: workspaces.specials.filter(s => ShellSettings.isSpecialOn(s.name))
                delegate: Text {
                    required property var modelData
                    property string full: "special:" + modelData.name
                    property bool running: Hyprland.workspaces.values.some(w => w.name === full)
                    property bool open: Hyprland.focusedMonitor?.lastIpcObject?.specialWorkspace?.name === full
                    text: modelData.label
                    font.family: "JetBrainsMono Nerd Font"
                    font.pixelSize: 16
                    transform: Translate { y: -2 }
                    color: running ? workspaces.specialOccupiedColor
                        : workspaces.emptyColor
                    Behavior on color { ColorAnimation { duration: 150 } }
                    MouseArea {
                        anchors.fill: parent
                        onClicked: Quickshell.execDetached([
                            "hyprctl", "dispatch",
                            'require("utils.functions").toggle("' + modelData.name + '")'
                        ])
                    }
                }
            }
        }
    }

    // ---- Battery indicator ----
    Row {
        anchors.right: statusIcons.left     // was: parent.right
        anchors.rightMargin: root.itemGap
        anchors.verticalCenter: parent.verticalCenter
        anchors.verticalCenterOffset: 2

        // ---- power mode ----
        readonly property var profile: PowerProfiles.profile   // from Quickshell.Services.UPower (already imported)

        // ---- volume ----
        Item {
            width: volRow.width
            height: volRow.height
            anchors.verticalCenter: parent.verticalCenter

            Row {
                id: volRow
                spacing: 7

                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    width: 16
                    horizontalAlignment: Text.AlignHCenter

                    text: root.muted || root.volume === 0 ? "\uf6a9"   // muted
                        : root.volume < 0.34 ? "\uf026"                // low
                        : root.volume < 0.67 ? "\uf027"                // medium
                        : "\uf028"                                     // high
                    color: root.muted ? "#555555" : "#ffffff"
                    font.family: "JetBrainsMono Nerd Font"
                    font.pixelSize: 15
                    Behavior on color { ColorAnimation { duration: 150 } }
                }

                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    visible: !root.muted

                    text: Math.round(root.volume * 100) + "%"
                    color: "#ffffff"
                    font.family: "JetBrainsMono Nerd Font"
                    font.pixelSize: 15
                }
            }

            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor

                onClicked: {
                    const a = root.sink?.audio
                    if (a) a.muted = !a.muted
                }

                onWheel: wheel => {
                    const a = root.sink?.audio
                    if (!a) return
                    const step = wheel.angleDelta.y > 0 ? 0.05 : -0.05
                    a.volume = Math.max(0, Math.min(1, a.volume + step))
                }
            }
        }

        // sysfs doesn't send change events, so re-read every 5 s (a tiny read)
        Timer {
            interval: 5000
            running: true
            repeat: true
            triggeredOnStart: true
            onTriggered: capFile.reload()
        }

        spacing: root.itemGap

        Item {
            id: batImg
            width: 24
            height: 12
            anchors.verticalCenter: parent.verticalCenter

            Rectangle {
                id: batteryBody
                anchors.left: parent.left
                anchors.top: parent.top
                anchors.bottom: parent.bottom
                width: parent.width - 4

                color: "transparent"
                border.color: "#ffffff"
                border.width: 1
                radius: 2

                Rectangle {
                    // usable interior: body width minus (border 1 + gap 1) on each side
                    readonly property real inner: parent.width - 4

                    anchors.left: parent.left
                    anchors.top: parent.top
                    anchors.bottom: parent.bottom
                    anchors.margins: 2

                    // whole pixels so the edge stays sharp; at least 1 px if there's any charge
                    width: root.batteryPercentage <= 0 ? 0
                         : Math.max(1, Math.round(inner * Math.min(100, root.batteryPercentage) / 100))
                    radius: 0
                    color: "#ffffff"
                }

                // ---- Charging lightning bolt ----
                Text {
                    visible: root.charging
                    anchors.centerIn: parent
                    anchors.verticalCenterOffset: 1

                    text: ""
                    font.family: "JetBrainsMono Nerd Font"
                    font.pixelSize: 14
                    renderType: Text.NativeRendering
                    color: "#ffffff"
                    style: Text.Outline
                    styleColor: "#000000"
                }

            }

            Rectangle {
                anchors.left: batteryBody.right
                anchors.verticalCenter: batteryBody.verticalCenter
                width: 2
                height: 6
                radius: 0
                color: "#ffffff"
            }

            Text {
                anchors.verticalCenter: parent.verticalCenter

                text: {
                    if (root.battery === null) return "--%"
                    if (root.suspended) return "⏸"
                    return root.batteryPercentage + "%"
                }

                transform: Translate { x: 24 }

                color: "#ffffff"
                font.family: "JetBrainsMono Nerd Font"
                font.pixelSize: 15
            }
            
        }

        Text {
            anchors.verticalCenter: parent.verticalCenter
            leftPadding: 16
            rightPadding: 4       

            readonly property bool balanced: root.profile === PowerProfile.Balanced

            text: {
                const g = root.profile === PowerProfile.Performance ? "\uf135"
                        : root.profile === PowerProfile.PowerSaver  ? "\uf06c"
                        : "\uf24e"
                return (root.perfCap < 100 ? root.perfCap + " " : "") + g
            }

            color: balanced ? "#555555" : '#ffffff'
            font.family: "JetBrainsMono Nerd Font"
            font.pixelSize: 13
        }

        Text {
            anchors.verticalCenter: parent.verticalCenter
            rightPadding: 4

            text: "\uf132"        // shield
            color: root.limitOn ? '#feffff' : "#555555"
            font.family: "JetBrainsMono Nerd Font"
            font.pixelSize: 16

            Behavior on color { ColorAnimation { duration: 150 } }

            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: {
                    limitSet.command = ["sudo", "-n", "/usr/local/bin/charge-limit",
                                        root.limitOn ? "off" : "on"]
                    limitSet.running = true
                }
            }
        }

    }

    // ---- network icons ----
    Row {
        id: statusIcons
        anchors.right: caffeineIcon.left   // was: clockText.left
        anchors.rightMargin: root.itemGap
        anchors.verticalCenter: parent.verticalCenter
        anchors.verticalCenterOffset: 2
        spacing: root.itemGap

        // Wi-Fi
        Text {
            anchors.verticalCenter: parent.verticalCenter

            text: !root.wifiConnected ? "\udb82\udd28"        // full icon, shown dim
                : root.wifiSignal < 25 ? "\udb82\udd1f"
                : root.wifiSignal < 50 ? "\udb82\udd22"
                : root.wifiSignal < 75 ? "\udb82\udd25"
                : "\udb82\udd28"
            color: root.wifiConnected ? "#ffffff" : "#555555"
            font.family: "JetBrainsMono Nerd Font"
            font.pixelSize: 18
            Behavior on color { ColorAnimation { duration: 150 } }

            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: {
                    wifiToggle.command = ["nmcli", "radio", "wifi", root.wifiEnabled ? "off" : "on"]
                    wifiToggle.running = true
                }
            }
        }

        // ---- Bluetooth (rune) ----
        Canvas {
            id: btIcon
            width: 10
            height: 16
            anchors.verticalCenter: parent.verticalCenter

            readonly property color col: root.btConnected ? "#ffffff"
                                       : root.btOn ? "#9a9a9a"
                                       : "#555555"
            onColChanged: requestPaint()

            onPaint: {
                const ctx = getContext("2d")
                ctx.clearRect(0, 0, width, height)
                ctx.strokeStyle = col
                ctx.lineWidth = 1.7
                ctx.lineCap = "round"
                ctx.lineJoin = "round"

                ctx.beginPath()
                ctx.moveTo(1.5, 4.5)
                ctx.lineTo(8.5, 11.5)
                ctx.lineTo(5, 15)
                ctx.lineTo(5, 1)
                ctx.lineTo(8.5, 4.5)
                ctx.lineTo(1.5, 11.5)
                ctx.stroke()
            }

            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: if (root.btAdapter) root.btAdapter.enabled = !root.btAdapter.enabled
            }
        }
    }

    Canvas {
        id: caffeineIcon
        readonly property real s: 1.4          // size multiplier: 1.0 = current, 1.3 = 30% bigger

        width: 16 * s
        height: 16 * s
        anchors.right: clockText.left
        anchors.rightMargin: root.itemGap
        anchors.verticalCenter: parent.verticalCenter
        anchors.verticalCenterOffset: 2
        z: 10

        property bool active: root.caffeine
        onActiveChanged: requestPaint()
        Component.onCompleted: requestPaint()

        onPaint: {
            const ctx = getContext("2d")
            ctx.reset()
            ctx.scale(s, s)                    // everything below is drawn at scale
            ctx.strokeStyle = active ? "#ffffff" : "#555555"
            ctx.lineWidth = 1.5                // scales with the cup; use 1.5 / s to keep a fixed thickness
            ctx.lineCap = "round"
            ctx.lineJoin = "round"

            // cup body
            ctx.beginPath()
            ctx.moveTo(2.5, 6.5)
            ctx.lineTo(2.5, 11)
            ctx.quadraticCurveTo(2.5, 13.5, 5, 13.5)
            ctx.lineTo(8, 13.5)
            ctx.quadraticCurveTo(10.5, 13.5, 10.5, 11)
            ctx.lineTo(10.5, 6.5)
            ctx.closePath()
            ctx.stroke()

            // handle
            ctx.beginPath()
            ctx.arc(11, 9, 2.5, -Math.PI / 2, Math.PI / 2)
            ctx.stroke()

            // steam, only when active
            if (active) {
                ctx.beginPath()
                ctx.moveTo(5, 4.2)
                ctx.bezierCurveTo(4, 3.2, 6, 2.2, 5, 1)
                ctx.moveTo(8, 4.2)
                ctx.bezierCurveTo(7, 3.2, 9, 2.2, 8, 1)
                ctx.stroke()
            }
        }

        MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onClicked: AppState.toggleCaffeine()
        }
    }

    // ---- Clock & date ----
    SystemClock {
        id: clock
        precision: SystemClock.Minutes
    }

        // ---- keep special workspace "open" state fresh ----
    Connections {
        target: Hyprland
        function onRawEvent(event) {
            if (event.name.startsWith("activespecial"))
                Hyprland.refreshMonitors()
        }
    }

    Row {
        id: clockText
        anchors.right: parent.right
        anchors.rightMargin: 25
        anchors.verticalCenter: parent.verticalCenter
        anchors.verticalCenterOffset: 2
        spacing: 6         // gap between date and time, in px

        Text {
            text: Qt.formatDateTime(clock.date, ShellSettings.barDateFormat)
            color: "#ffffff"
            font.family: "JetBrainsMono Nerd Font"
            font.pixelSize: 15
            font.wordSpacing: -3  
        }

        Text {
            text: Qt.formatDateTime(clock.date, "HH:mm")
            color: "#ffffff"
            font.family: "JetBrainsMono Nerd Font"
            font.pixelSize: 15
        }
    }
}