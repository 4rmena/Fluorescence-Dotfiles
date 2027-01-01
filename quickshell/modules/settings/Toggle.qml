import QtQuick
import "../../services"

Item {
    id: root

    implicitWidth: 50 // Fallback width incase of errors.
    implicitHeight: button.height

    property bool checked: false
    property string label: ""

    // DEBUG
    onCheckedChanged: console.log("Toggle checked ->", checked)

    signal toggled(bool checked)

    // Parent Button
    Rectangle {
        id: button
        height: 44
        width: root.width

        color: root.checked ? "#1AFFFFFF" : "transparent"

        border.width: 1
        border.color: root.checked ? Colors.fg : Colors.fgMid

        Text {
            font {
                pixelSize: 14
                family: "Satoshi Medium"
                weight: Font.Bold
                letterSpacing: 2.0
            }

            anchors.centerIn: parent

            text: root.checked ? `${root.label} ON` : `${root.label} OFF`
            color: root.checked ? Colors.fg : Colors.fgMid
        }
    }

    // Makes the Item Clickable + toggle
    MouseArea {
        anchors.fill: parent

        cursorShape: Qt.PointingHandCursor
        onClicked: {
            root.toggled(!root.checked);
        }
    }
}
