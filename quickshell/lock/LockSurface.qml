import QtQuick
import Quickshell

Rectangle {
    id: root
    required property LockContext context

    // Solid, not transparent: a real WlSessionLock surface shows the last
    // frame behind it, so wallpaper-blur here would be a preview-only effect.
    color: "#08080a"

    property string mono: "JetBrainsMono Nerd Font"
    property color fg: "#f4f4f5"
    property color dim: "#7a7a84"
    property color fault: "#ff5f5f"

    property alias input: input

    opacity: 0
    Behavior on opacity { NumberAnimation { duration: 240; easing.type: Easing.OutCubic } }

    Component.onCompleted: {
        opacity = 1
        input.forceActiveFocus()
    }

    SystemClock {
        id: clock
        precision: SystemClock.Minutes
    }

    Column {
        anchors.centerIn: parent
        anchors.verticalCenterOffset: -46
        spacing: 44

        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            text: Qt.formatDateTime(clock.date, "HH:mm")
            color: root.fg
            font.family: root.mono
            font.pixelSize: 156
            font.weight: Font.ExtraLight
            font.letterSpacing: -3
            renderType: Text.NativeRendering
        }

        Item {
            id: field
            anchors.horizontalCenter: parent.horizontalCenter
            width: 260
            height: 40

            // Placeholder sits behind the input and vanishes on the first key.
            Text {
                anchors.centerIn: parent
                text: "PASSWORD"
                visible: input.text.length === 0
                color: root.dim
                font.family: root.mono
                font.pixelSize: 11
                font.letterSpacing: 4
            }

            TextInput {
                id: input
                anchors.fill: parent

                echoMode: TextInput.Password
                passwordCharacter: "•"
                passwordMaskDelay: 0

                color: root.fg
                selectionColor: "#26262e"
                selectedTextColor: root.fg
                font.family: root.mono
                font.pixelSize: 20
                font.letterSpacing: 8
                horizontalAlignment: TextInput.AlignHCenter
                verticalAlignment: TextInput.AlignVCenter
                clip: true
                maximumLength: 128
                enabled: !root.context.unlockInProgress
                readOnly: root.context.unlockInProgress

                onTextChanged: root.context.currentText = text
                onAccepted: root.context.tryUnlock()

                // Hidden while empty, so it does not sit inside the placeholder.
                cursorDelegate: Rectangle {
                    width: 2
                    height: 22
                    color: root.fg
                    visible: input.text.length > 0 && input.activeFocus && input.cursorVisible
                }

                Connections {
                    target: root.context
                    function onCurrentTextChanged() {
                        if (input.text !== root.context.currentText)
                            input.text = root.context.currentText
                    }
                }
            }

            // The underline: dim by default, bright while focused, red on a
            // failed attempt. This is the only chrome in the whole screen.
            Rectangle {
                id: rule
                anchors.top: field.bottom
                anchors.topMargin: 8
                width: field.width
                height: 1

                readonly property bool bad: root.context.showFailure

                color: bad ? root.fault
                     : input.activeFocus ? "#4a4a56"
                     : "#23232a"

                Behavior on color { ColorAnimation { duration: 140 } }
            }

            Text {
                anchors.top: rule.bottom
                anchors.topMargin: 14
                anchors.horizontalCenter: parent.horizontalCenter
                text: "WRONG PASSWORD"
                color: root.fault
                font.family: root.mono
                font.pixelSize: 9
                font.letterSpacing: 3
                opacity: root.context.showFailure ? 1 : 0
                Behavior on opacity { NumberAnimation { duration: 140 } }
            }
        }
    }
}
