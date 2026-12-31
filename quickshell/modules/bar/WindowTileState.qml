import QtQuick
import Quickshell
import Quickshell.Hyprland
import "../../services"

// The focused-window tile's model, split out of Bar.qml.
//
// The class cannot come from the Hyprland object graph on this build. The
// shared WindowState service owns the raw-event records and the one-shot
// startup clients seed, so the overview and this tile use the same live data.
Scope {
    id: root

    // Owned by WorkspaceState. When a special workspace is open the tile
    // describes it, otherwise the focused normal workspace.
    property string specialName: ""

    // false: app name only. The title path is kept because the record has it.
    property bool showTitle: false
    property bool overviewOpen: false

    Connections {
        target: Hyprland
        function onRawEvent(event) {
            if (event.name === "submap")
                root.overviewOpen = event.data === "scrolloverview";
        }
    }

    // The workspace the tile describes, by name. For a special workspace this
    // is "special:<name>"; normal workspaces report their name, which equals
    // the bare id unless the workspace was given a custom name. Events always
    // carry the name, so matching on name (not id) is what keeps a named
    // workspace from losing its windows.
    readonly property string tileWsName: {
        if (specialName !== "")
            return specialName;
        return WindowState.focusedWorkspaceName;
    }

    // Windows believed to be on that workspace.
    readonly property var tileWindows: {
        return WindowState.windowsOn(tileWsName);
    }

    // The focused address. `Hyprland.activeToplevel` is null on this build even
    // with an obvious focus, so the address comes from `activewindowv2`.
    readonly property string winAddr: WindowState.focusedAddress

    readonly property string focusedAddr: {
        if (winAddr !== "" && tileWindows.indexOf(winAddr) >= 0)
            return winAddr;
        // Before the first event, or when focus sits on another workspace, a
        // lone window on this workspace is unambiguous.
        return tileWindows.length === 1 ? tileWindows[0] : "";
    }

    function recordOf(addr) {
        return WindowState.recordOf(addr);
    }

    readonly property string winClass: {
        const r = recordOf(focusedAddr);
        return r && r.cls ? r.cls : "";
    }

    // NEW: Resolve the raw window class to its .desktop entry's human-readable name.
    readonly property string appName: {
        if (winClass === "")
            return "";
        const entry = DesktopEntries.byId(winClass) ?? DesktopEntries.heuristicLookup(winClass);
        if (entry && entry.name)
            return entry.name;

        // Fallback for apps without a .desktop file (e.g., terminal TUIs or custom scripts):
        // strip reverse-DNS prefixes like "com.mitchellh.ghostty" -> "ghostty"
        const parts = winClass.split(".");
        return parts.length > 1 ? parts[parts.length - 1] : winClass;
    }

    // Empty string keeps the slot (and its width) in place while nothing is
    // focused. Closing the focused window of several can blank the tile for one
    // event; Hyprland fires `activewindowv2` for the window that inherits focus
    // immediately afterwards.
    readonly property string tileText: {
        if (overviewOpen)
            return "Overview";
        if (tileWindows.length === 0)
            return "Desktop";
        if (appName === "")
            return "";
        if (!showTitle)
            return appName;

        const r = recordOf(focusedAddr);
        return r && r.title ? appName + " — " + r.title : appName;
    }
}
