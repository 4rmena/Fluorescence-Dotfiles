import QtQuick
import Quickshell
import Quickshell.Wayland

// Preview harness: a real fullscreen overlay instead of a floating window, so
// the composition is judged at the real 1920x1080 rather than whatever size
// Hyprland decides to tile a window to. No PAM lock is taken here.
//
// It drives the same LockFlow and LockSurface properties as lock/shell.qml, so
// the entrance stagger, the exit fade and the watchdog are the production ones
// rather than a copy that could drift.
ShellRoot {
    id: preview

    LockContext { id: ctx; onUnlocked: flow.beginExit() }

    LockFlow {
        id: flow
        // Stand-in for the session lock's release.
        onReleaseRequested: Qt.quit()
    }

    // Nothing calls secure here, so the harness starts the entrance itself,
    // after a short beat so the empty first frame can be inspected.
    Timer {
        interval: 400
        running: true
        repeat: false
        onTriggered: flow.beginEntrance()
    }

    Variants {
        model: Quickshell.screens

        WlrLayershell {
            required property var modelData
            screen: modelData
            anchors { top: true; bottom: true; left: true; right: true }
            layer: WlrLayer.Overlay
            // Exclusive would steal keys from the terminal running this test.
            keyboardFocus: WlrKeyboardFocus.OnDemand
            // The layer window's own colour. Transparent so the crossfade has the
            // live desktop behind it here as it does under a session lock; the
            // default would put an opaque colour behind the fading backdrop and
            // the harness would be testing a different composition than
            // production.
            color: "transparent"

            LockSurface {
                anchors.fill: parent
                // Bindings, not handlers: this object is created inside a
                // Variants delegate, so an id here is not visible to the root.
                entering: flow.phase === "entering"
                exiting:  flow.phase === "unlocking"
                context: ctx
                // Hardcoded here so the preview has no state-file dependency;
                // production passes the same path from the lock wrapper.
                wallpaper: "/home/zenlytic/Pictures/Wallpapers/Main.png"
                limitOn: true
                // The preview exists to tune this; production only enables it
                // when the compositor keeps the desktop drawn and the wallpaper
                // decoded (see lock/shell.qml).
                liveBackdrop: true
                // This harness shows its layer immediately, so the fade can
                // start at once; production waits for the session-lock surface.
                presented: true
                onEntranceFinished: flow.finishEntrance()
                onExitFadeFinished: flow.finishExit()
            }
        }
    }
}
