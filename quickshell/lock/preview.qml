import QtQuick
import Quickshell
import Quickshell.Wayland

// Preview harness: a real fullscreen overlay instead of a floating window, so
// the composition is judged at the real 1920x1080 rather than whatever size
// Hyprland decides to tile a window to. No PAM lock is taken here.
ShellRoot {
    LockContext { id: ctx; onUnlocked: Qt.quit() }

    Variants {
        model: Quickshell.screens

        WlrLayershell {
            required property var modelData
            screen: modelData
            anchors { top: true; bottom: true; left: true; right: true }
            layer: WlrLayer.Overlay
            // Exclusive would steal keys from the terminal running this test.
            keyboardFocus: WlrKeyboardFocus.OnDemand

            LockSurface {
                anchors.fill: parent
                context: ctx
                // Hardcoded here so the preview has no state-file dependency;
                // production passes the same path from the lock wrapper.
                wallpaper: "/home/zenlytic/Pictures/Wallpapers/Main.png"
                limitOn: true
            }
        }
    }
}
