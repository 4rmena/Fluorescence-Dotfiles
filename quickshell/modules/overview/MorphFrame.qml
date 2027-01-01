import QtQuick

Item {
    id: root

    property rect fromRect: Qt.rect(0, 0, 1, 1)
    property rect toRect: Qt.rect(0, 0, 1, 1)
    property int duration: 350
    // Six numbers, as Easing.BezierSpline wants them; see services/Motion.qml.
    property var curve: [0.215, 0.61, 0.355, 1.0, 1.0, 1.0]
    property bool playing: false
    // Closing expands onto the real window, where a hairline border would sit on
    // the window's own edge and then disappear. Fading it out over the last third
    // of the flight ends it as a highlight dissolving rather than a line
    // blinking off.
    property bool tailFade: false
    // Opening has to materialize: there is no border around a real window
    // (borderSize is 0), so one appearing at full strength on the mapping frame
    // would be a new white line popping around the screen. Closing replaces the
    // tile's border one-for-one, so it must not fade in.
    property bool instant: false
    property color borderColor: "#ffffff"
    property int borderWidth: 1

    property real progress: 0
    property real appear: 0

    signal landed()

    x: fromRect.x + (toRect.x - fromRect.x) * progress
    y: fromRect.y + (toRect.y - fromRect.y) * progress
    width: fromRect.width + (toRect.width - fromRect.width) * progress
    height: fromRect.height + (toRect.height - fromRect.height) * progress

    Component.onCompleted: appear = 1

    Behavior on appear {
        enabled: !root.instant
        NumberAnimation {
            duration: 110
            easing.type: Easing.OutCubic
        }
    }

    Rectangle {
        anchors.fill: parent
        color: "transparent"
        border.width: root.borderWidth
        border.color: root.borderColor
        opacity: root.appear * (root.tailFade
            ? Math.min(1, (1 - root.progress) / 0.35)
            : 1)
    }

    NumberAnimation {
        target: root
        property: "progress"
        from: 0
        to: 1
        duration: root.duration
        easing.type: Easing.BezierSpline
        easing.bezierCurve: root.curve
        running: root.playing
        onFinished: root.landed()
    }
}
