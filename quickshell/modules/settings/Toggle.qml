import Quickshell
import QtQuick

Item {
    id: root

    implicitWidth: button.width
    implicitHeight:  button.height

    property bool checked: false

    // DEBUG
    onCheckedChanged: console.log("Toggle checked ->", checked)

    signal toggled(bool checked)

    // Wifi Button
    Rectangle {
        id: button
        height: 50
        width: 50
        
        Text {
            anchors.centerIn: parent
            color: "#000000"
            text: root.checked ? "ON" : "OFF"
        }
    }

    // Makes the Item Clickable + toggle
    MouseArea {
        anchors.fill: parent
        onClicked: {
            root.toggled(!root.checked)
        }
    }

}