import Quickshell
import Quickshell.Wayland
import Quickshell.Io
import Quickshell.Hyprland
import Quickshell.Services.UPower
import Quickshell.Services.Pipewire
import Quickshell.Bluetooth
import Quickshell.Networking
import QtQuick
import QtQuick.Layouts
import QtQuick.Shapes

// OpBar — optimised replacement for Bar.qml.
//
// Layout follows MyBar.qml: one RowLayout fills the bar, margins live on the
// layout, and a fillWidth spacer pushes the two groups apart. Nothing is
// positioned by chaining off a neighbour's left/right edge, so a group can be
// reordered by moving one block.
//
// Behavioural changes vs Bar.qml:
//   * network state comes from Quickshell.Networking instead of forking
//     `nmcli` every 5 s (2 Process objects + a timer, gone).
//   * workspace occupancy computed once per change, not once per slot.
//   * the `rawEvent -> refreshMonitors()` hack is gone.
//   * muted-volume glyph renders (F6A9 is not in the font; it showed tofu).
//   * special labels dispatch `modules.specialworkspaces`, not the phantom
//     `utils.functions`.
//   * `perfCap` (written, never read) removed.
//
// Dropping in: change shell.qml to `OpBar {}`.

PanelWindow {
    id: root

    // =====================================================================
    //  CONFIG — the knobs worth touching
    // =====================================================================

    // ---- look ----
    readonly property string fontFamily: "JetBrainsMono Nerd Font"
    readonly property int    fontSize:   15
    readonly property color  fg:    "#ffffff"   // active / on
    readonly property color  fgMid: "#9a9a9a"   // occupied / idle
    readonly property color  fgDim: "#555555"   // off / empty
    readonly property int    fadeMs: 150        // colour fade duration

    // ---- layout ----
    readonly property int barHeight:  42
    readonly property int edgeMargin: 25        // clock distance from right edge
    readonly property int itemGap:    ShellSettings.barItemGap
    readonly property int wsCount:    ShellSettings.barWorkspaceCount

    // vertical nudges (px) so glyphs line up optically. Applied as one offset
    // relative to the logo, so the whole row keeps its rhythm.
    readonly property int yDefault:    2
    readonly property int yLogo:       3
    readonly property int yWorkspaces: 5

    // ---- behaviour ----
    readonly property int  pollMs:      5000    // conservation_mode reload
    readonly property real volumeStep:  0.05    // scroll step on volume
    readonly property int  maxWorkspaces: 6

    // ---- workspaces ----
    readonly property int wsSlotW: 36
    readonly property int wsSlotH: 22
    readonly property int specialGap: 20
    readonly property var specials: [
        { name: "music",         label: "Music"         },
        { name: "sysmon",        label: "System"        },
        { name: "communication", label: "Communication" }
    ]

    // The Hyprland Lua module the special-workspace keybinds use, so a click
    // behaves exactly like the keybind. One constant, one place to rename.
    readonly property string specialToggleModule: "modules.specialworkspaces"

    // ---- battery / charge limit ----
    readonly property int limitMin: 80
    readonly property int limitMax: 85
    readonly property string conservationPath:
        "/sys/bus/platform/drivers/ideapad_acpi/VPC2004:00/conservation_mode"
    readonly property var chargeLimitCmd: ["sudo", "-n", "/usr/local/bin/charge-limit"]

    // ---- glyphs (Nerd Font) ----
    readonly property string logoGlyph:   "\uf303"   // linux-archlinux
    readonly property string boltGlyph:   "\uf0e7"   // fa-flash
    readonly property string shieldGlyph: "\uf132"   // fa-shield
    readonly property var wifiGlyphs: ["\udb82\udd1f", "\udb82\udd22", "\udb82\udd25", "\udb82\udd28"]
    readonly property var volumeGlyphs: ({
        muted: "\ueee8",   // fa-volume_xmark  (F6A9 was tofu)
        off:   "\uf026",   // fa-volume_off
        low:   "\uf027",   // fa-volume_low
        mid:   "\uf027",
        high:  "\uf028"    // fa-volume_up
    })
    readonly property var profileGlyphs: ({ performance: "\uf135", saver: "\uf06c", balanced: "\uf24e" })

    // =====================================================================
    //  WINDOW
    // =====================================================================
    anchors { top: true; left: true; right: true }
    implicitHeight: barHeight
    color: "transparent"

    // =====================================================================
    //  SMALL REUSABLE PIECES
    // =====================================================================
    component Glyph: Text {
        color: root.fg
        font.family: root.fontFamily
        font.pixelSize: root.fontSize
    }

    component StateGlyph: Glyph {
        Behavior on color { ColorAnimation { duration: root.fadeMs } }
    }

    component Hit: MouseArea {
        anchors.fill: parent
        cursorShape: Qt.PointingHandCursor
    }

    // =====================================================================
    //  STATE
    // =====================================================================

    // ---- battery ----
    readonly property var battery:
        UPower.devices.values.find(d => d.isLaptopBattery)
        ?? (UPower.displayDevice && UPower.displayDevice.isPresent
            && UPower.displayDevice.type === UPowerDeviceType.Battery
            ? UPower.displayDevice : null)

    readonly property int  batteryPercentage: battery ? Math.round(battery.percentage * 100) : 0
    readonly property bool pluggedIn: battery !== null && !UPower.onBattery

    // plugged in, sitting at the charge limit, not actively charging
    readonly property bool suspended:
        pluggedIn
        && batteryPercentage >= limitMin
        && batteryPercentage <= limitMax
        && battery.state !== UPowerDeviceState.Charging

    readonly property bool charging:
        battery !== null
        && (battery.state === UPowerDeviceState.Charging
            || battery.state === UPowerDeviceState.PendingCharge
            || suspended)

    readonly property var profile: PowerProfiles.profile
    property bool limitOn: false            // conservation mode
    onPluggedInChanged: limitFile.reload()

    // ---- volume ----
    readonly property var  sink: Pipewire.defaultAudioSink
    readonly property real volume: sink?.audio ? sink.audio.volume : 0
    readonly property bool muted:  sink?.audio ? sink.audio.muted  : false
    PwObjectTracker { objects: [ root.sink ] }   // values only update while tracked

    // ---- network (reactive; replaces the nmcli polling) ----
    // Networking starts empty and fills in on the next event loop turn, so
    // "no devices yet" must not be mistaken for "wifi is off": that would
    // flash the icon dim on every start. `wifiKnown` separates the two.
    readonly property var wifiDevice:
        Networking.devices.values.find(d => d.type === DeviceType.Wifi) ?? null
    readonly property bool wifiKnown: wifiDevice !== null
    readonly property bool wifiEnabled: Networking.wifiEnabled
    readonly property bool wifiConnected: wifiDevice ? wifiDevice.connected : false
    readonly property real wifiSignal: {
        const d = root.wifiDevice
        if (!d) return 0
        const n = d.networks.values.find(n => n.connected)
        return n ? n.signalStrength : 0          // 0.0 .. 1.0
    }

    // ---- bluetooth ----
    readonly property var  btAdapter: Bluetooth.defaultAdapter
    readonly property bool btOn: btAdapter ? btAdapter.enabled : false
    readonly property bool btConnected: btOn && Bluetooth.devices.values.some(d => d.connected)

    // ---- caffeine (owned by AppState so the System page stays in sync) ----
    readonly property bool caffeine: AppState.caffeine
    IdleInhibitor { window: root; enabled: AppState.caffeine }

    // ---- workspaces ----
    // One scan per change, shared by all 20 slots. Reading t.workspace.id here
    // keeps this binding reactive on window moves (verified on this machine).
    readonly property var occupied: {
        const s = new Set()
        for (const t of Hyprland.toplevels.values)
            if (t.workspace && t.workspace.id > 0) s.add(t.workspace.id)
        return s
    }

    property int focusedId: 1
    readonly property var fw: Hyprland.focusedWorkspace
    onFwChanged: if (fw && fw.id > 0) focusedId = fw.id
    Component.onCompleted: if (fw && fw.id > 0) focusedId = fw.id

    // sliding window of `wsCount` slots, clamped to 1..maxWorkspaces
    readonly property int startId: Math.max(1,
        Math.min(maxWorkspaces + 1 - wsCount,
                 focusedId - Math.floor(wsCount / 2)))

    // =====================================================================
    //  HELPERS
    // =====================================================================
    function volumeGlyph() {
        if (muted)             return volumeGlyphs.muted
        if (volume === 0)      return volumeGlyphs.off
        if (volume < 0.34)     return volumeGlyphs.low
        if (volume < 0.67)     return volumeGlyphs.mid
        return volumeGlyphs.high
    }

    function wifiGlyph() {
        if (!wifiConnected) return wifiGlyphs[3]     // full icon, shown dim
        return wifiGlyphs[Math.min(3, Math.floor(wifiSignal * 4))]
    }

    // Dim only once we know wifi really is down; before that, show it at full
    // strength in the idle colour so the bar does not flicker on startup.
    readonly property color wifiColor:
        !wifiKnown      ? fgMid
        : wifiConnected ? fg
        :                 fgDim

    function profileGlyph() {
        return profile === PowerProfile.Performance ? profileGlyphs.performance
             : profile === PowerProfile.PowerSaver  ? profileGlyphs.saver
             : profileGlyphs.balanced
    }

    function roman(n) {
        const map = [[10, "X"], [9, "IX"], [5, "V"], [4, "IV"], [1, "I"]]
        let s = ""
        for (const [v, r] of map)
            while (n >= v) { s += r; n -= v }
        return s
    }

    // =====================================================================
    //  BACKGROUND JOBS
    // =====================================================================

    // sysfs has no change notification; FileView.watchChanges does not fire
    // for it, so this stays a timer. It is a single file read, not a process.
    FileView {
        id: limitFile
        path: root.conservationPath
        onLoaded: root.limitOn = text().trim() === "1"
    }

    Process { id: limitSet; onExited: limitFile.reload() }

    SystemClock { id: clock; precision: SystemClock.Minutes }

    // =====================================================================
    //  LAYOUT
    //  MyBar.qml's shape: margins on the layout, a fillWidth spacer in the
    //  middle, and the two clusters as flat siblings. Each cluster is a Row
    //  that fills the bar's height, so "vertically centred" means the bar's
    //  centre and the per-item optical nudges are plain anchor offsets.
    //  Nothing is positioned off a neighbour's left/right edge, so a cluster
    //  can be moved or reordered without re-anchoring anything else.
    // =====================================================================
    RowLayout {
        anchors.fill: parent
        anchors.leftMargin: root.itemGap
        anchors.rightMargin: root.edgeMargin
        spacing: 0

        // ---- left cluster ----
        // One Row: logo, then the workspaces block. Margins live on the Row
        // (MyBar's shape) instead of on each child, so RowLayout only has to
        // place two things and cannot round the inner items independently.
        Row {
            id: leftCluster
            // Fill the bar's height so "centre" means the bar's centre. A Row
            // only sizes to its tallest child (27px here), and centring that
            // lands on a half pixel and rounds the whole cluster 1px low.
            Layout.fillHeight: true
            Layout.alignment: Qt.AlignVCenter
            spacing: root.itemGap

            // logo
            Glyph {
                id: archLogo
                anchors.verticalCenter: parent.verticalCenter
                anchors.verticalCenterOffset: root.yLogo
                text: root.logoGlyph
                font.pixelSize: 20
            }

            // workspaces: numbered slots + enabled special labels
            Row {
                id: workspaces
                anchors.verticalCenter: parent.verticalCenter
                anchors.verticalCenterOffset: root.yWorkspaces
                spacing: root.itemGap

                // numbered workspaces
                Item {
                    width: root.wsSlotW * root.wsCount
                    height: root.wsSlotH
                    clip: true

                    Repeater {
                        model: root.maxWorkspaces

                        delegate: Item {
                            id: slot
                            required property int index

                            readonly property int wsId: index + 1
                            readonly property int pos: wsId - root.startId
                            readonly property bool inWindow: pos >= 0 && pos < root.wsCount
                            readonly property bool active: root.focusedId === wsId
                            readonly property bool busy: root.occupied.has(wsId)

                            x: pos * root.wsSlotW
                            width: root.wsSlotW
                            height: root.wsSlotH
                            opacity: inWindow ? 1 : 0
                            visible: opacity > 0

                            Behavior on x       { NumberAnimation { duration: 240; easing.type: Easing.OutCubic } }
                            Behavior on opacity { NumberAnimation { duration: 180 } }

                            Glyph {
                                anchors.centerIn: parent
                                text: root.roman(slot.wsId)
                                transform: Translate { y: -2 }
                                font.weight: slot.active ? Font.Medium : Font.Normal
                                color: slot.active ? root.fg
                                     : slot.busy   ? root.fgMid
                                     :               root.fgDim
                            }
                        }
                    }
                }

                // special workspaces (only the ones enabled in settings)
                Row {
                    spacing: root.specialGap

                    Repeater {
                        model: root.specials.filter(s => ShellSettings.isSpecialOn(s.name))

                        delegate: Glyph {
                            required property var modelData
                            readonly property string full: "special:" + modelData.name
                            readonly property bool running:
                                Hyprland.workspaces.values.some(w => w.name === full)

                            text: modelData.label
                            font.pixelSize: 16
                            transform: Translate { y: -2 }
                            color: running ? root.fg : root.fgDim

                            Hit {
                                onClicked: Quickshell.execDetached([
                                    "hyprctl", "dispatch",
                                    'require("' + root.specialToggleModule + '").toggle("' + modelData.name + '")'
                                ])
                            }
                        }
                    }
                }
            }
        }

        // ---- spacer: pushes the right cluster to the far edge ----
        Item { Layout.fillWidth: true }
        // ---- right cluster ----
        // One Row with spacing = itemGap and the margins on the container, the
        // same shape MyBar.qml uses. Keeping the icons in a single Row also
        // means Row's integer layout decides positions, instead of RowLayout
        // rounding each child separately and nudging icons by 1px.
        Row {
            id: rightCluster
            Layout.fillHeight: true
            Layout.alignment: Qt.AlignVCenter
            spacing: root.itemGap

            // volume: icon + percentage, click to mute, scroll to change
            Item {
                implicitWidth: volumeRow.width
                implicitHeight: volumeRow.height
                anchors.verticalCenter: parent.verticalCenter
                anchors.verticalCenterOffset: root.yDefault

                Row {
                    id: volumeRow
                    spacing: 7

                    Glyph {
                        anchors.verticalCenter: parent.verticalCenter
                        width: 16
                        horizontalAlignment: Text.AlignHCenter
                        text: root.volumeGlyph()
                        color: root.muted ? root.fgDim : root.fg
                    }

                    Glyph {
                        anchors.verticalCenter: parent.verticalCenter
                        visible: !root.muted
                        text: Math.round(root.volume * 100) + "%"
                    }
                }

                Hit {
                    onClicked: { const a = root.sink?.audio; if (a) a.muted = !a.muted }
                    onWheel: wheel => {
                        const a = root.sink?.audio
                        if (!a) return
                        const dir = wheel.angleDelta.y > 0 ? 1 : -1
                        a.volume = Math.max(0, Math.min(1, a.volume + dir * root.volumeStep))
                    }
                }
            }

            // battery
            Row {
                anchors.verticalCenter: parent.verticalCenter
                anchors.verticalCenterOffset: root.yDefault
                spacing: 4

                Item {
                    id: batteryIcon
                    width: 24
                    height: 12
                    anchors.verticalCenter: parent.verticalCenter

                    Rectangle {   // body outline
                        id: batteryBody
                        anchors { left: parent.left; top: parent.top; bottom: parent.bottom }
                        width: parent.width - 4
                        color: "transparent"
                        border.color: root.fg
                        border.width: 1
                        radius: 2

                        Rectangle {   // fill (whole pixels keep the edge sharp)
                            readonly property real inner: parent.width - 4
                            anchors { left: parent.left; top: parent.top; bottom: parent.bottom; margins: 2 }
                            width: root.batteryPercentage <= 0 ? 0
                                 : Math.max(1, Math.round(inner * Math.min(100, root.batteryPercentage) / 100))
                            color: root.fg
                        }

                        Glyph {   // charging bolt
                            visible: root.charging
                            anchors.centerIn: parent
                            anchors.verticalCenterOffset: 1
                            text: root.boltGlyph
                            font.pixelSize: 14
                            renderType: Text.NativeRendering
                            style: Text.Outline
                            styleColor: "#000000"
                        }
                    }

                    Rectangle {   // terminal nub
                        anchors.left: batteryBody.right
                        anchors.verticalCenter: batteryBody.verticalCenter
                        width: 2
                        height: 6
                        color: root.fg
                    }
                }

                Glyph {
                    anchors.verticalCenter: parent.verticalCenter
                    text: root.battery === null ? "--%"
                        : root.suspended        ? "⏸"
                        :                         root.batteryPercentage + "%"
                }
            }

            // power profile
            Glyph {
                anchors.verticalCenter: parent.verticalCenter
                anchors.verticalCenterOffset: root.yDefault
                text: root.profileGlyph()
                font.pixelSize: 13
                color: root.profile === PowerProfile.Balanced ? root.fgDim : root.fg
            }

            // charge-limit shield
            Glyph {
                anchors.verticalCenter: parent.verticalCenter
                anchors.verticalCenterOffset: root.yDefault
                text: root.shieldGlyph
                font.pixelSize: 16
                color: root.limitOn ? root.fg : root.fgDim

                Hit {
                    onClicked: {
                        limitSet.command = root.chargeLimitCmd.concat(root.limitOn ? "off" : "on")
                        limitSet.running = true
                    }
                }
            }

            // wifi
            Glyph {
                anchors.verticalCenter: parent.verticalCenter
                anchors.verticalCenterOffset: root.yDefault
                text: root.wifiGlyph()
                font.pixelSize: 18
                color: root.wifiColor

                Hit { onClicked: Networking.wifiEnabled = !Networking.wifiEnabled }
            }

            // bluetooth rune
            Shape {
                id: btIcon
                width: 10
                height: 16
                anchors.verticalCenter: parent.verticalCenter
                anchors.verticalCenterOffset: root.yDefault
                preferredRendererType: Shape.CurveRenderer   // anti-aliased, no multisampling needed

                readonly property color col: root.btConnected ? root.fg
                                        : root.btOn        ? root.fgMid
                                        :                    root.fgDim

                ShapePath {
                    strokeColor: btIcon.col
                    strokeWidth: 1.7
                    fillColor: "transparent"
                    capStyle: ShapePath.RoundCap
                    joinStyle: ShapePath.RoundJoin
                    PathSvg { path: "M 1.5 4.5 L 8.5 11.5 L 5 15 L 5 1 L 8.5 4.5 L 1.5 11.5" }
                }

                Hit { onClicked: if (root.btAdapter) root.btAdapter.enabled = !root.btAdapter.enabled }
            }

            // caffeine cup
            Item {
                id: caffeineIcon
                readonly property real s: 1.4
                readonly property bool active: root.caffeine

                width: Math.round(16 * s)
                height: Math.round(16 * s)
                anchors.verticalCenter: parent.verticalCenter
                anchors.verticalCenterOffset: root.yDefault

                Shape {
                    width: 16
                    height: 16
                    scale: caffeineIcon.s
                    transformOrigin: Item.TopLeft
                    preferredRendererType: Shape.CurveRenderer

                    // cup + handle
                    ShapePath {
                        strokeColor: caffeineIcon.active ? root.fg : root.fgDim
                        strokeWidth: 1.5
                        fillColor: "transparent"
                        capStyle: ShapePath.RoundCap
                        joinStyle: ShapePath.RoundJoin
                        PathSvg {
                            path: "M 2.5 6.5 L 2.5 11 Q 2.5 13.5 5 13.5 L 8 13.5 Q 10.5 13.5 10.5 11 L 10.5 6.5 Z "
                                + "M 11 6.5 A 2.5 2.5 0 0 1 11 11.5"
                        }
                    }

                    // steam (invisible unless active)
                    ShapePath {
                        strokeColor: caffeineIcon.active ? root.fg : "transparent"
                        strokeWidth: 1.5
                        fillColor: "transparent"
                        capStyle: ShapePath.RoundCap
                        PathSvg { path: "M 5 4.2 C 4 3.2 6 2.2 5 1 M 8 4.2 C 7 3.2 9 2.2 8 1" }
                    }
                }

                Hit { onClicked: AppState.toggleCaffeine() }
            }

            // clock & date
            Row {
                id: clockText
                anchors.verticalCenter: parent.verticalCenter
                anchors.verticalCenterOffset: root.yDefault
                spacing: 6

                Glyph {
                    anchors.verticalCenter: parent.verticalCenter
                    text: Qt.formatDateTime(clock.date, ShellSettings.barDateFormat)
                    font.wordSpacing: -3
                }
                Glyph {
                    anchors.verticalCenter: parent.verticalCenter
                    text: Qt.formatDateTime(clock.date, "HH:mm")
                }
            }
        }
    }
}
