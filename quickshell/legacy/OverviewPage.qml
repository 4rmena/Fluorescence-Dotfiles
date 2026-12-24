import QtQuick
import QtQuick.Shapes
import Quickshell
import Quickshell.Io
import "../"

Item {
    id: page

    property real cpuUsage: 0
    property real memoryUsage: 0
    property string memoryText: "Loading..."
    property string uptime: "Loading..."
    property string gpu: "Detecting..."
    property string os: "Loading..."
    property var cpuPrev: null

    // Battery
    property int batteryPercent: 0
    property string batteryStatus: "Unknown"
    property bool hasBattery: false

    readonly property string batteryLabel: {
        switch (batteryStatus) {
        case "Charging": return "CHARGING"
        case "Discharging": return "BATTERY"
        case "Full": return "FULL"
        case "Not charging": return "NOT CHARGING"
        default: return batteryStatus.toUpperCase()
        }
    }

    FileView {
        id: batCapacity
        path: "/sys/class/power_supply/BAT0/capacity"
        printErrors: false
        onLoaded: {
            var value = parseInt(text().trim())
            if (!isNaN(value)) {
                page.batteryPercent = value
                page.hasBattery = true
            }
        }
    }

    FileView {
        id: batStatus
        path: "/sys/class/power_supply/BAT0/status"
        printErrors: false
        onLoaded: page.batteryStatus = text().trim()
    }

    Process {
        id: gpuProbe
        command: ["sh", "-c",
            "lspci 2>/dev/null | grep -Ei 'VGA|3D|Display' | " +
            "head -n1 | sed -E 's/.*: //; s/ \\(rev.*\\)//'"]
        stdout: StdioCollector {
            onStreamFinished: page.gpu = text.trim() || "Unknown"
        }
        Component.onCompleted: running = true
    }

    Timer {
        interval: 2000
        running: page.visible
        repeat: true
        triggeredOnStart: true
        onTriggered: {
            batCapacity.reload()
            batStatus.reload()
        }
    }

    Flickable {
        anchors.fill: parent
        clip: true
        contentWidth: width
        contentHeight: contentColumn.implicitHeight
        boundsBehavior: Flickable.StopAtBounds

        Column {
            id: contentColumn
            width: parent.width
            spacing: 16

            Row {
                width: parent.width
                spacing: 12

                // Battery card
                Rectangle {
                    id: batteryCard
                    width: 170
                    height: 170
                    visible: page.hasBattery
                    radius: Theme.radius
                    color: '#00000000'
                    border.width: 0

                    Shape {
                        preferredRendererType: Shape.CurveRenderer
                        antialiasing: true
                        anchors.centerIn: parent
                        width: 170
                        height: 170

                        ShapePath {
                            strokeColor: "#86000000"
                            strokeWidth: 15
                            fillColor: "transparent"
                            capStyle: ShapePath.RoundCap

                            PathAngleArc {
                                centerX: 85
                                centerY: 85
                                radiusX: 73
                                radiusY: 73
                                startAngle: -90
                                sweepAngle: 360
                            }
                        }

                        ShapePath {
                            strokeColor: "#E0E0E0"
                            strokeWidth: 15
                            fillColor: "transparent"
                            capStyle: ShapePath.RoundCap

                            PathAngleArc {
                                centerX: 85
                                centerY: 85
                                radiusX: 73
                                radiusY: 73
                                startAngle: -90
                                sweepAngle: page.batteryPercent * 3.6
                            }
                        }
                    }

                    Column {
                        anchors.centerIn: parent
                        spacing: 5

                        Text {
                            anchors.horizontalCenter: parent.horizontalCenter
                            visible: text !== ""
                            text: page.batteryStatus === "Charging" ? "⚡" : ""
                            color: Theme.accent
                            font.family: Theme.iconFont
                            font.pixelSize: 22
                        }

                        Text {
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: page.batteryPercent + "%"
                            color: Theme.text
                            font.family: Theme.fontFamily
                            font.pixelSize: 32
                            font.weight: Font.Bold
                        }

                        Text {
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: page.batteryLabel
                            color: Theme.textDim
                            font.family: Theme.fontFamily
                            font.pixelSize: 10
                            font.weight: Font.Medium
                        }
                    }
                }
            }
        }
    }
}