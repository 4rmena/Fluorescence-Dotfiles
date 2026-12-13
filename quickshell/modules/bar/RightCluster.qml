import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Networking
import QtQuick.Shapes
import "../../components"
import "../../services"

// Right cluster: charge-limit shield, caffeine cup, the shared status cluster
// (bluetooth / wifi / battery) and the clock. Split out of Bar.qml.
//
// One Row with spacing = itemGap and the margins on the parent layout, the same
// shape MyBar.qml uses. Keeping the icons in a single Row also means Row's
// integer layout decides positions, instead of RowLayout rounding each child
// separately and nudging icons by 1px.
Row {
    id: root

    property color  fg:      "#ffffff"
    property color  fgMid:   "#b5b5b5"
    property color  fgDim:   "#707070"
    property string fontFamily: "Archivo"
    property int    fontSize:   Look.barText
    property int    fontWeight: 500

    property real itemGap:  25
    property int  yDefault: -1

    property string shieldGlyph: ""
    property bool   limitOn: false
    property bool   caffeine: false

    // Clicks are handled by the owner: the bar wires these to the charge-limit
    // command and AppState, so this file owns no state of its own.
    signal chargeLimitClicked()
    signal caffeineClicked()

    // Forwarded so the bar can re-read sysfs on plug/unplug.
    readonly property bool pluggedIn: statusCluster.pluggedIn

    Layout.fillHeight: true
    Layout.alignment: Qt.AlignVCenter
    spacing: root.itemGap

    component Glyph: Text {
        color: root.fg
        font.family: root.fontFamily
        font.pixelSize: root.fontSize
        font.weight: root.fontWeight
    }

    component Hit: MouseArea {
        anchors.fill: parent
        cursorShape: Qt.PointingHandCursor
    }

    // charge-limit shield
    Glyph {
        anchors.verticalCenter: parent.verticalCenter
        anchors.verticalCenterOffset: root.yDefault
        text: root.shieldGlyph
        font.pixelSize: Look.barIcon
        color: root.limitOn ? root.fg : root.fgDim

        Hit {
            onClicked: root.chargeLimitClicked()
        }
    }

    // caffeine cup
    Item {
        id: caffeineIcon
        // Same dial as the type: the cup is drawn geometry, so it cannot follow
        // a font size and needs the multiplier explicitly.
        readonly property real s: 1.4 * Look.barScale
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

        Hit { onClicked: root.caffeineClicked() }
    }

    // bluetooth, wifi and battery: shared with the lock, so the two can never
    // disagree about charge state. The shield and the clock stay here because
    // they are bar-only.
    StatusCluster {
        id: statusCluster
        anchors.verticalCenter: parent.verticalCenter

        fg:         root.fg
        fgMid:      root.fgMid
        fgDim:      root.fgDim
        gap:        root.itemGap
        yDefault:   root.yDefault
        fontSize:   root.fontSize
        iconSize:   Look.barIcon
        percentSize: Look.barSmall
        scale:      Look.barScale
        fontFamily: root.fontFamily
        fontWeight: root.fontWeight
        limitOn:    root.limitOn

        // Clicks belong to the bar. The lock leaves this false, so a stray tap
        // there cannot toggle wifi or bluetooth.
        interactive: true
        onWifiClicked:      Networking.wifiEnabled = !Networking.wifiEnabled
        onBluetoothClicked: if (statusCluster.btAdapter)
                                statusCluster.btAdapter.enabled = !statusCluster.btAdapter.enabled
    }

    // clock & date
    Row {
        id: clockText
        anchors.verticalCenter: parent.verticalCenter
        anchors.verticalCenterOffset: 2
        spacing: 22

        Glyph {
            anchors.verticalCenter: parent.verticalCenter
            text: Qt.formatDateTime(clock.date, "MMMM")
        }

        Glyph {
            anchors.verticalCenter: parent.verticalCenter
            text: Qt.formatDateTime(clock.date, "dd")
        }

        Glyph {
            anchors.verticalCenter: parent.verticalCenter
            text: Qt.formatDateTime(clock.date, "HH:mm")
            // Tabular figures. Proportional ones make this 2 px narrower at
            // 11:11 than at 00:00, and the row is right-anchored, so the left
            // edge twitched as minutes went by. Measured: 40-42 px
            // proportional, a flat 42 with tnum.
            font.features: { "tnum": 1 }
        }
    }

    // Minute precision: the clock is the only reader.
    property SystemClock clock: SystemClock { precision: SystemClock.Minutes }
}
