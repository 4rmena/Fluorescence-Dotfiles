import QtQuick
import Quickshell
import Quickshell.Wayland
import "components"

Item {
    id: root
    required property var context

    anchors.fill: parent

    Colors { id: colors }

    property int bootStage: 0
    property bool interfaceReady: false
    property int uptimeSeconds: 0
    property string currentTime: Qt.formatDateTime(new Date(), "yyyy-MM-dd hh:mm:ss")

    property string initializationText: "SYSTEM LOCKED: IDENTITY VERIFICATION REQURIED"
    property string displayedText: ""
    property int typingIndex: 0

    opacity: 0

    Component.onCompleted: {
        appearAnimation.start()
        typingTimer.start()
    }

    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.NoButton
        hoverEnabled: true
        cursorShape: Qt.BlankCursor
    }


    NumberAnimation {
        id: appearAnimation
        target: root
        property: "opacity"
        from: 0
        to: 1
        duration: 1000
        easing.type: Easing.OutCubic
    }

    Connections {
        target: root.context

        function onUnlockAnimationRequested() {
            disappearAnimation.start()
        }
    }

    NumberAnimation {
        id: disappearAnimation
        target: fadeOverlay
        property: "opacity"
        from: 0
        to: 1
        duration: 3000
        easing.type: Easing.InOutSine

        onFinished: root.context.unlockAnimationFinished()
    }

    Rectangle {
        anchors.fill: parent
        color: colors.background
    }

    Rectangle {
        id: fadeOverlay
        anchors.fill: parent
        color: "#000000"
        opacity: 0
        z: 999

        Behavior on opacity {
            NumberAnimation {
                duration: 700
                easing.type: Easing.InCubic
            }
        }
    }

    Timer {
        interval: 1000
        running: true
        repeat: true
        onTriggered: {
            root.currentTime = Qt.formatDateTime(new Date(), "yyyy-MM-dd hh:mm:ss")
            root.uptimeSeconds++
        }
    }

    Timer {
        id: bootTimer
        interval: 700
        repeat: false

        onTriggered: {
            root.bootStage++

            if (root.bootStage >= 4) {
                root.interfaceReady = true
            } else if (root.bootStage === 1) {
                typingTimer.start()
            } else {
                bootTimer.start()
            }
        }
    }

    Timer {
        id: typingTimer
        interval: 35
        repeat: true

        onTriggered: {
            if (root.typingIndex < root.initializationText.length) {
                root.typingIndex++
                root.displayedText = root.initializationText.substring(0, root.typingIndex)
            } else {
                stop()
                bootTimer.start()
            }
        }
    }

    Text {
        anchors.centerIn: parent

        text: root.displayedText

        font.family: colors.mainFont
        font.pointSize: 10
        color: colors.bootText

        opacity: root.bootStage < 3 ? 1 : 0

        Behavior on opacity {
            NumberAnimation { duration: 1000 }
        }
    }

    Text {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.verticalCenter
        anchors.topMargin: 65
        text: "SYSTEM ENCRYPTED"
        font.family: colors.mainFont
        font.pointSize: 10
        color: colors.onlineText
        opacity: root.bootStage >= 3 ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: 1000 } }
    }

    // Top-left identity and clock.
    Column {
        
        anchors.left: parent.left
        anchors.top: parent.top
        anchors.leftMargin: 40
        anchors.topMargin: 40
        spacing: 14
        opacity: root.interfaceReady ? 1 : 0

        Text {
            text: "FLUORESCNECE v2.189.074"
            font.family: colors.samaritanFont
            font.pointSize: 20
            color: colors.primaryText
        }

        Text {
            text: "SYSTEM STATUS"
            font.family: colors.headerFont
            font.pointSize: 13
            color: colors.headerText
        }

        Column {
            spacing: 5
            Repeater {
                model: [
                    ["CORE", "CACHYOS / LINUX"],
                    ["NETWORK", "LOCAL NODE"],
                    ["GOVERNMENT FEEDS", "ACTIVE"]
                ]
                delegate: Row {
                    spacing: 25
                    Text {
                        width: 150
                        text: modelData[0]
                        font.family: colors.mainFont
                        font.pointSize: 9
                        color: colors.mutedText
                    }
                    Text {
                        text: modelData[1]
                        font.family: colors.mainFont
                        font.pointSize: 9
                        color: colors.secondaryText
                    }
                }
            }
        }

        Behavior on opacity { NumberAnimation { duration: 1000 } }
    }

    // Left status panel.
    Column {
        anchors.left: parent.left
        anchors.bottom: parent.bottom
        anchors.leftMargin: 40
        anchors.bottomMargin: 45
        spacing: 8
        opacity: root.interfaceReady ? 1 : 0

        Item { width: 1; height: 8 }

        Text {
            text: "LOCK SESSION"
            font.family: colors.headerFont
            font.pointSize: 13
            color: colors.headerText
        }

        Text {
            text: root.currentTime.split(" ")[1]
            font.family: colors.mainFont
            font.pointSize: 9
            color: colors.secondaryText
        }

        Behavior on opacity { NumberAnimation { duration: 1000 } }
    }

    // Right profile panel.
    Column {
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.rightMargin: 40
        anchors.topMargin: 45
        spacing: 8
        opacity: root.interfaceReady ? 1 : 0

        Text {
            text: "SYSTEM PROFILE"
            font.family: colors.headerFont
            font.pointSize: 13
            color: colors.headerText
        }

        Item { width: 1; height: 16 }

        Column {
            spacing: 8
            Repeater {
                model: [
                    ["INSTANCE", "FLUORESCENCE"],
                    ["VERSION", "2.189.074"],
                    ["PLATFORM", "WAYLAND"],
                    ["ARCHITECTURE", "x86_64"],
                    ["THREAT ANALYSIS", "ACTIVE"],
                ]
                delegate: Row {
                    spacing: 25
                    Text {
                        width: 140
                        text: modelData[0]
                        font.family: colors.mainFont
                        font.pointSize: 9
                        color: colors.mutedText
                    }
                    Text {
                        text: modelData[1]
                        font.family: colors.mainFont
                        font.pointSize: 9
                        color: colors.secondaryText
                    }
                }
            }
        }

        Behavior on opacity { NumberAnimation { duration: 1000 } }
    }

    // Central Samaritan authentication interface.
    Column {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.verticalCenter: parent.verticalCenter
        anchors.verticalCenterOffset: -130
        spacing: 24
        opacity: root.interfaceReady ? 1 : 0

        SamaritanPrompt {
            id: prompt
            anchors.horizontalCenter: parent.horizontalCenter
            failed: root.context.showFailure
            palette: colors
        }

        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            text: root.context.unlockInProgress ? "VERIFYING CREDENTIALS..." :
                  root.context.showFailure ? "AUTHORIZATION FAILED" : "ENTER CREDENTIALS"
            font.family: colors.mainFont
            font.pointSize: 9
            color: root.context.showFailure ? colors.accessDenied : colors.mutedText
        }

        Behavior on opacity { NumberAnimation { duration: 1000 } }
        LockPassword {
            anchors.horizontalCenter: parent.horizontalCenter
            context: root.context
            palette: colors
        }
    }

    Text {
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        anchors.rightMargin: 40
        anchors.bottomMargin: 25

        text: "ENTER - AUTHENTICATE     F2 - SHOW PASSWORD     ESC - CLEAR"
        font.family: colors.mainFont
        font.pointSize: 8
        color: colors.mutedText
        opacity: root.interfaceReady ? 1 : 0

        Behavior on opacity { NumberAnimation { duration: 1000 } }

    }

}