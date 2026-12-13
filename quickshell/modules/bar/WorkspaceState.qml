import QtQuick
import Quickshell
import Quickshell.Hyprland

// Workspace occupancy, focus, and the transient centre-row reveal.
//
// Split out of Bar.qml so the numerals, the tile and (later) the lock can reason
// about workspaces without depending on the bar's layout. The knobs stay plain
// properties: the bar decides the values, this object only tracks state.
//
// The reveal is driven from raw events rather than from onFocusedIdChanged so
// that the initial workspace assignment at startup does not flash the numerals
// in. `workspace` fires only on a real switch.
Scope {
    id: root

    required property int maxWorkspaces
    required property int wsCount
    property int wsHoldMs: 1500

    // One scan per change, shared by all slots. Reading t.workspace.id here
    // keeps this binding reactive on window moves (verified on this machine).
    readonly property var occupied: {
        const s = new Set()
        for (const t of Hyprland.toplevels.values)
            if (t.workspace && t.workspace.id > 0) s.add(t.workspace.id)
        return s
    }

    property int focusedId: 1
    readonly property var fw: Hyprland.focusedWorkspace
    onFwChanged: if (fw && fw.id > 0) focusedId = fw.id
    Component.onCompleted: if (fw && fw.id > 0) focusedId = fw.id

    // Sliding window of `wsCount` slots, clamped to 1..maxWorkspaces.
    readonly property int startId: Math.max(1,
        Math.min(maxWorkspaces + 1 - wsCount,
                 focusedId - Math.floor(wsCount / 2)))

    // `focusedWorkspace` does NOT change when a special workspace is opened
    // (verified on this machine: activeworkspace keeps reporting the normal
    // workspace behind it). The monitor's `lastIpcObject.specialWorkspace` does
    // carry the name, but it is NOT reactive, so it only seeds the state here;
    // the `activespecial` raw event below is the live source.
    property string specialName: {
        const m = Hyprland.focusedMonitor
        const sp = m && m.lastIpcObject ? (m.lastIpcObject.specialWorkspace || {}) : {}
        return sp.name || ""
    }
    readonly property bool specialActive: specialName !== ""

    // Starts hidden so there is no flash on startup. Every event that should
    // reveal the row calls poke(), which shows it and restarts the single hide
    // timer. Sole timer in the bar: one restartable delay, not a poll.
    property bool wsVisible: false

    function poke() {
        wsVisible = true
        hideTimer.restart()
    }

    Timer {
        id: hideTimer
        interval: root.wsHoldMs
        repeat: false
        onTriggered: root.wsVisible = false
    }

    Connections {
        target: Hyprland

        function onRawEvent(e) {
            if (e.name === "activespecial") {
                // "<special-name>,<monitor>", empty name when it closes. This
                // is the only live signal; the monitor's IPC object is stale.
                const i = e.data.indexOf(",")
                root.specialName = i < 0 ? e.data : e.data.slice(0, i)
                root.poke()
            } else if (e.name === "workspace" || e.name === "workspacev2") {
                root.poke()
            }
        }
    }
}
