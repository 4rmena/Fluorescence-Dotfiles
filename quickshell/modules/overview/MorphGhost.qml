import QtQuick

// One window in flight between the desktop and the overview's centre tile.
//
// A layer surface cannot move real windows, so this is the window's capture
// drawn over the desktop at the window's own rect, then animated - position and
// size together - to the rect it will occupy in the tile. Both ends are the
// window's own aspect, since the tile scales the whole workspace uniformly, so
// the linear interpolation never distorts it and the ghost lands exactly on the
// capture the tile draws.
//
// `playing` is set by the overview once every ghost has its first frame: until
// then the ghost is invisible and the real window underneath is what you see,
// which is why there is no pop at the start. The caller swaps fromRect and
// toRect for a closing flight.
Item {
    id: root

    property string address: ""
    property var source: null
    property rect fromRect: Qt.rect(0, 0, 1, 1)
    property rect toRect: Qt.rect(0, 0, 1, 1)
    // Required, not defaulted: the overview always supplies it from
    // services/Motion.qml, and a local default here is edited by nobody but
    // still looks authoritative.
    required property int duration
    // Six numbers for Easing.BezierSpline: control 1, control 2, endpoint. The
    // endpoint must be 1,1 and the list must have six entries - a four number
    // list is accepted silently and runs linear. Defaults to OutCubic, which is
    // what the flight used before it read Hyprland's timing.
    property var curve: [0.215, 0.61, 0.355, 1.0, 1.0, 1.0]
    property int delay: 0
    property bool playing: false
    // The opening ghost can freeze on its first frame: it is on screen for the
    // length of the flight and costs nothing. A closing ghost follows the live
    // window so the frame it lands on matches what the desktop is showing.
    property bool live: false
    // The window's own opacity on the desktop. The capture inside is opaque, so
    // without it the copy would be more solid than the window it starts on and
    // lands on. The overview supplies the value it reads from the Hyprland rule.
    property real windowOpacity: 1
    // True for a flight back to the desktop. A copy lands on top of the very
    // window it is a copy of, and 70% over 70% composites to 91%, so removing it
    // on the landing frame is a visible step up in brightness. Dissolving over
    // the last of the trip hands the pixels back to the window before that step
    // can be seen, and costs no extra time: by the final frame the copy is gone
    // and the window it landed on is exactly what is left.
    property bool closing: false

    readonly property real handOff: closing
        ? Math.max(0, Math.min(1, (1 - root.progress) / 0.15))
        : 1

    readonly property bool ready: preview.hasFrame
    property real progress: 0

    signal frameReady()
    signal landed()

    x: fromRect.x + (toRect.x - fromRect.x) * progress
    y: fromRect.y + (toRect.y - fromRect.y) * progress
    width: fromRect.width + (toRect.width - fromRect.width) * progress
    height: fromRect.height + (toRect.height - fromRect.height) * progress

    // Deliberately not gated on `ready`: an item that is not rendered never
    // captures, so hiding the ghost until its first frame would deadlock it.
    // The preview inside hides itself until the frame arrives instead.
    onReadyChanged: {
        if (ready)
            root.frameReady()
    }

    LivePreview {
        id: preview

        anchors.fill: parent
        source: root.source
        live: root.live
        fit: "contain"
        contentOpacity: root.windowOpacity * root.handOff
        // The first frame is already on top of the identical real window, so it
        // must not fade in.
        fadeIn: false
    }

    Timer {
        interval: root.delay
        running: root.playing
        onTriggered: motion.start()
    }

    NumberAnimation {
        id: motion

        target: root
        property: "progress"
        from: 0
        to: 1
        duration: root.duration
        // Hyprland's beziers are CSS curves, so its two control points are
        // exactly what a BezierSpline wants; see services/Motion.qml.
        easing.type: Easing.BezierSpline
        easing.bezierCurve: root.curve
        onFinished: root.landed()
    }
}
