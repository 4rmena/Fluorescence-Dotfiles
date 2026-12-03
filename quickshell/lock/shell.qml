import Quickshell
import Quickshell.Wayland

ShellRoot {
    LockContext {
        id: ctx
        onUnlocked: {
            lock.locked = false
            Qt.quit()
        }
    }

    WlSessionLock {
        id: lock
        locked: true

        WlSessionLockSurface {
            LockSurface { anchors.fill: parent; context: ctx }
        }
    }
}
