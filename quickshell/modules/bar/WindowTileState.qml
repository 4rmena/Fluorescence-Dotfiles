import QtQuick
import Quickshell
import Quickshell.Hyprland
import "../../services"

Scope {
    id: root

    property string specialName: ""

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

    readonly property var tileWindows: {
        return WindowState.windowsOn(tileWsName);
    }

    readonly property string winAddr: WindowState.focusedAddress

    readonly property string focusedAddr: {
        if (winAddr !== "" && tileWindows.indexOf(winAddr) >= 0)
            return winAddr;
        return tileWindows.length === 1 ? tileWindows[0] : "";
    }

    function recordOf(addr) {
        return WindowState.recordOf(addr);
    }

    readonly property string winClass: {
        const r = recordOf(focusedAddr);
        return r && r.cls ? r.cls : "";
    }

    readonly property string appName: {
        if (winClass === "")
            return "";
        const entry = DesktopEntries.byId(winClass) ?? DesktopEntries.heuristicLookup(winClass);
        if (entry && entry.name)
            return entry.name;

        const parts = winClass.split(".");
        return parts.length > 1 ? parts[parts.length - 1] : winClass;
    }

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
