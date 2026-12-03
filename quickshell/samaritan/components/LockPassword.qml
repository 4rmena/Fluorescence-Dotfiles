import QtQuick

Rectangle {
    id: root

    required property var context
    required property var palette
    property bool passwordVisible: false
    property bool capsLockActive: false

    width: 400
    height: 60
    color: "transparent"
    border.width: 0
    clip: true

    TextInput {
        id: input
        anchors.fill: parent
        color: "#F8F8FF"
        font.family: palette.mainFont
        font.pixelSize: 16
        font.letterSpacing: 2
        horizontalAlignment: TextInput.AlignHCenter
        verticalAlignment: TextInput.AlignVCenter
        echoMode: root.passwordVisible ? TextInput.Normal : TextInput.Password
        passwordCharacter: "*"
        selectByMouse: false

        enabled: !root.context.unlockInProgress

        text: root.context.currentText
        focus: true
        onTextEdited: root.context.currentText = text
	Component.onCompleted: input.forceActiveFocus()

        onAccepted: root.context.tryUnlock()

        Keys.onPressed: event => {
            if (event.key === Qt.Key_F2) {
                root.passwordVisible = !root.passwordVisible
                event.accepted = true
            } else if (event.key === Qt.Key_Escape) {
                root.context.currentText = ""
                event.accepted = true
            } else if (event.key === Qt.Key_CapsLock) {
                root.capsLockActive = !root.capsLockActive
            }
        }

        cursorDelegate: Rectangle {
            width: 2
            height: 12
            color: palette.primaryText
            SequentialAnimation on opacity {
                running: true
                loops: Animation.Infinite
                NumberAnimation { to: 0; duration: 500 }
                NumberAnimation { to: 1; duration: 500 }
            }
        }
    }

    Text {
        anchors.left: parent.left
        anchors.verticalCenter: parent.verticalCenter
        text: root.capsLockActive ? "CAPS LOCK" : ""
        color: palette.triangleColor
        font.family: palette.mainFont
        font.pixelSize: 11
    }

    Text {
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        text: root.passwordVisible ? "◉" : "○"
        color: palette.mutedText
        font.family: palette.mainFont
        font.pixelSize: 13
        visible: true
    }
}
