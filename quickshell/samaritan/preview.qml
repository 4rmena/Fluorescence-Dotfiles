import Quickshell
import QtQuick

ShellRoot {
    LockContext {
        id: authContext

        onUnlocked: {
            console.info("PAM TEST: Authentication successful!")
            Qt.quit()
        }
    }

    FloatingWindow {
        title: "Samaritan - PAM Test"
        width: 1280
        height: 720
        visible: true

        LockSurface {
            anchors.fill: parent
            context: authContext
        }
    }
}