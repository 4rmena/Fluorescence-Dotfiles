import QtQuick
import Quickshell
import Quickshell.Services.UPower
import Quickshell.Bluetooth
import Quickshell.Networking
import QtQuick.Shapes

// Bluetooth, wifi and battery, shared by the bar and the lock so the two can
// never disagree about charge state. Colours are injected: the bar uses
// fg/fgMid/fgDim, the lock has its own set, and hardcoding either one would
// force the other to drift.
Row {
    id: root

    property color fg:    "#ffffff"
    property color fgMid: "#b5b5b5"
    property color fgDim: "#707070"
    property real  gap:      25
    property int   yDefault: -1
    property int   percentSize: 14
    property string fontFamily: "Archivo"
    property int   fontWeight: 500

    // Charge limit is owned by whoever has the sysfs plumbing (Bar). The lock
    // leaves it false, so the hold glyph simply never appears there.
    property bool limitOn: false

    // Clicks are opt-in: the bar toggles wifi/bluetooth, the lock must not.
    property bool interactive: false
    signal wifiClicked()
    signal bluetoothClicked()

    spacing: gap

    readonly property string boltGlyph: "\uf0e7"
    readonly property var    wifiGlyphs: ["\udb82\udd1f", "\udb82\udd22", "\udb82\udd25", "\udb82\udd28"]

    readonly property var battery:
        UPower.devices.values.find(d => d.isLaptopBattery)
        ?? (UPower.displayDevice && UPower.displayDevice.isPresent
            && UPower.displayDevice.type === UPowerDeviceType.Battery
            ? UPower.displayDevice : null)

    readonly property int  batteryPercentage: battery ? Math.round(battery.percentage * 100) : 0
    readonly property bool pluggedIn: battery !== null && !UPower.onBattery

    // Held at the limit: limit on, charger attached, current not flowing.
    readonly property bool suspended:
        limitOn
        && pluggedIn
        && battery.state !== UPowerDeviceState.Charging

    // Charging only. PendingCharge is deliberately excluded: UPower reports it
    // while the firmware holds the battery at its limit, and counting it hid
    // the hold glyph.
    readonly property bool charging:
        battery !== null
        && battery.state === UPowerDeviceState.Charging

    readonly property var wifiDevice:
        Networking.devices.values.find(d => d.type === DeviceType.Wifi) ?? null
    readonly property bool wifiKnown: wifiDevice !== null
    readonly property bool wifiConnected: wifiDevice ? wifiDevice.connected : false
    readonly property real wifiSignal: {
        const d = root.wifiDevice
        if (!d) return 0
        const n = d.networks.values.find(n => n.connected)
        return n ? n.signalStrength : 0
    }

    function wifiGlyph() {
        if (!wifiConnected) return wifiGlyphs[3]
        return wifiGlyphs[Math.min(3, Math.floor(wifiSignal * 4))]
    }

    readonly property color wifiColor:
        !wifiKnown      ? fgMid
        : wifiConnected ? fg
        :                 fgDim

    readonly property var  btAdapter: Bluetooth.defaultAdapter
    readonly property bool btOn: btAdapter ? btAdapter.enabled : false
    readonly property bool btConnected: btOn && Bluetooth.devices.values.some(d => d.connected)

    component Glyph: Text {
        color: root.fg
        font.family: root.fontFamily
        font.pixelSize: 16
        font.weight: root.fontWeight
    }

    component Hit: MouseArea {
        anchors.fill: parent
        cursorShape: Qt.PointingHandCursor
        enabled: root.interactive
        onClicked: root.bluetoothClicked()
    }

    // bluetooth rune
    Shape {
        id: btIcon
        width: 10
        height: 16
        anchors.verticalCenter: parent.verticalCenter
        anchors.verticalCenterOffset: root.yDefault
        preferredRendererType: Shape.CurveRenderer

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

        Hit { onClicked: root.bluetoothClicked() }
    }

    // wifi
    Glyph {
        anchors.verticalCenter: parent.verticalCenter
        anchors.verticalCenterOffset: root.yDefault
        text: root.wifiGlyph()
        font.pixelSize: 18
        color: root.wifiColor

        Hit { onClicked: root.wifiClicked() }
    }

    // battery: percentage first, then the cell
    Row {
        anchors.verticalCenter: parent.verticalCenter
        spacing: 8

        Glyph {
            anchors.verticalCenter: parent.verticalCenter
            anchors.verticalCenterOffset: 2
            text: root.battery === null ? "--%" : root.batteryPercentage + "%"
            font.pixelSize: root.percentSize
        }

        Item {
            id: batteryIcon
            readonly property int bodyW: 22
            readonly property int bodyH: 12
            readonly property int nubW:   3
            readonly property int nubH:   7
            readonly property int nubGap: -1

            width: bodyW + nubGap + nubW
            height: bodyH
            anchors.verticalCenter: parent.verticalCenter
            anchors.verticalCenterOffset: 2

            Rectangle {
                id: batteryBody
                anchors { left: parent.left; top: parent.top; bottom: parent.bottom }
                width: batteryIcon.bodyW
                color: "transparent"
                border.color: root.fg
                border.width: 1
                radius: 2

                Rectangle {
                    id: fill
                    readonly property real inner: parent.width - 4
                    readonly property bool low: root.batteryPercentage > 0
                                               && root.batteryPercentage < 15
                                               && !root.charging
                    anchors { left: parent.left; top: parent.top; bottom: parent.bottom; margins: 2 }
                    width: root.batteryPercentage <= 0 ? 0
                        : Math.max(1, Math.round(inner * Math.min(100, root.batteryPercentage) / 100))
                    color: low ? "#ff3b3b" : root.fg

                    SequentialAnimation on opacity {
                        running: fill.low
                        loops: Animation.Infinite
                        NumberAnimation { to: 0.2; duration: 450; easing.type: Easing.InOutSine }
                        NumberAnimation { to: 1.0; duration: 450; easing.type: Easing.InOutSine }
                        onRunningChanged: if (!running) fill.opacity = 1.0
                    }
                }

                Glyph {
                    visible: root.charging
                    anchors.centerIn: parent
                    text: root.boltGlyph
                    font.pixelSize: 14
                    renderType: Text.NativeRendering
                    style: Text.Outline
                    styleColor: "#000000"
                }

                Glyph {
                    visible: root.suspended && !root.charging
                    anchors.centerIn: parent
                    anchors.horizontalCenterOffset: -1
                    text: "\uF06C"
                    font.pixelSize: 15
                    renderType: Text.NativeRendering
                    style: Text.Outline
                    styleColor: "#000000"
                }
            }

            Rectangle {
                anchors.left: batteryBody.right
                anchors.leftMargin: batteryIcon.nubGap
                anchors.verticalCenter: batteryBody.verticalCenter
                width: batteryIcon.nubW
                height: batteryIcon.nubH
                color: root.fg
            }
        }
    }
}
