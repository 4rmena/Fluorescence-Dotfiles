import QtQuick

Item {
    id: root

    property bool failed: false
    property color textColor: palette.headerText
    property string displayedText: "AWAITING"
    required property var palette

    width: 300
    height: 66

    onFailedChanged: {
        if (failed) {
            sequenceIndex = 0
            failureTimer.restart()
        } else {
            failureTimer.stop()
            idleTimer.start()
        }
    }

    property int sequenceIndex: 0

    function showFailureStep() {
        const words = ["VERIFYING", "CREDENTIALS", "...", "AUTHORIZATION", "FAILED"]
        const delays = [900, 1200, 1000, 900, 2000]
        if (sequenceIndex >= words.length) {
            displayedText = "AWAITING"
            textColor = palette.headerText
            failureTimer.stop()
            return
        }
        displayedText = words[sequenceIndex]
        textColor = sequenceIndex === 4 ? palette.accessDenied : palette.headerText
        failureTimer.interval = delays[sequenceIndex]
        sequenceIndex++
        failureTimer.restart()
    }

    Text {
        text: root.displayedText
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: promptLine.top
        anchors.bottomMargin: 15
        font.family: palette.samaritanFont
        font.pointSize: 14
        color: root.textColor
    }

    Rectangle {
        id: promptLine
        width: 185
        height: 1
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        color: root.textColor
    }

    Canvas {
        width: 20
        height: 18
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: promptLine.bottom
        anchors.topMargin: 6
        rotation: 180

        onPaint: {
            const ctx = getContext("2d")
            ctx.fillStyle = palette.triangleColor
            ctx.beginPath()
            ctx.moveTo(1, 1)
            ctx.lineTo(width - 1, 1)
            ctx.lineTo(width / 2, height - 1)
            ctx.closePath()
            ctx.fill()
        }

        SequentialAnimation on opacity {
            running: true
            loops: Animation.Infinite
            NumberAnimation { to: 0.2; duration: 850 }
            NumberAnimation { to: 1.0; duration: 850 }
        }
    }

    Timer {
        id: idleTimer
        interval: 900
        repeat: true
        running: !root.failed
        onTriggered: {
            const idle = ["AWAITING", "CREDENTIALS", ".", "..", "...", ""]
            root.displayedText = idle[(idle.indexOf(root.displayedText) + 1) % idle.length]
            root.textColor = palette.headerText
        }
    }

    Timer {
        id: failureTimer
        repeat: false
        onTriggered: root.showFailureStep()
    }
}
