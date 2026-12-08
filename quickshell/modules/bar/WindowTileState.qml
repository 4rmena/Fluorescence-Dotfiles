import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io

// The focused-window tile's model, split out of Bar.qml.
//
// The class cannot come from the Hyprland object graph on this build: a window
// opened while the bar is running frequently never gets a populated
// `lastIpcObject` (measured: zero keys for minutes while the window is plainly
// on screen), and closed windows can leave a "ghost" toplevel behind. So the
// tile is fed by the raw event stream instead — `openwindow` supplies the class,
// `closewindow`/`movewindowv2` keep the record set honest, and `workspacev2` /
// `activespecial` say which workspace we are describing. All event-driven; the
// only query is the one-shot `hyprctl clients` seed at startup.
Scope {
    id: root

    // Owned by WorkspaceState. When a special workspace is open the tile
    // describes it, otherwise the focused normal workspace.
    property string specialName: ""

    // false: class only. The title path is kept because the record has it.
    property bool showTitle: false

    // address -> { cls, title, ws } for every window we have seen open.
    property var winRecords: ({})

    // The workspace the tile describes, by name. For a special workspace this
    // is "special:<name>"; normal workspaces report their name, which equals
    // the bare id unless the workspace was given a custom name. Events always
    // carry the name, so matching on name (not id) is what keeps a named
    // workspace from losing its windows.
    readonly property string tileWsName: {
        if (specialName !== "") return specialName
        const w = Hyprland.focusedWorkspace
        if (!w) return ""
        return w.name ? String(w.name) : String(w.id)
    }

    // Windows believed to be on that workspace.
    readonly property var tileWindows: {
        const out = []
        for (const addr in winRecords) {
            const r = winRecords[addr]
            if (r && r.ws === tileWsName) out.push(addr)
        }
        return out
    }

    // The focused address. `Hyprland.activeToplevel` is null on this build even
    // with an obvious focus, so the address comes from `activewindowv2`.
    property string winAddr: ""

    readonly property string focusedAddr: {
        if (winAddr !== "" && tileWindows.indexOf(winAddr) >= 0) return winAddr
        // Before the first event, or when focus sits on another workspace, a
        // lone window on this workspace is unambiguous.
        return tileWindows.length === 1 ? tileWindows[0] : ""
    }

    function recordOf(addr) {
        return (addr !== "" && winRecords[addr]) ? winRecords[addr] : null
    }

    readonly property string winClass: {
        const r = recordOf(focusedAddr)
        return r && r.cls ? r.cls : ""
    }

    // Empty string keeps the slot (and its width) in place while nothing is
    // focused. Closing the focused window of several can blank the tile for one
    // event; Hyprland fires `activewindowv2` for the window that inherits focus
    // immediately afterwards.
    readonly property string tileText: {
        if (tileWindows.length === 0) return "Desktop"
        if (winClass === "") return ""
        if (!showTitle) return winClass
        const r = recordOf(focusedAddr)
        return r && r.title ? winClass + " — " + r.title : winClass
    }
    readonly property bool tileIsDesktop: tileWindows.length === 0

    // Windows that were already open when the bar started never emit
    // `openwindow`, and their `lastIpcObject` may be empty too, so the object
    // graph cannot seed them. One `hyprctl clients` query at startup can, and it
    // is a single shot rather than a poll.
    function seedFromClients(json) {
        let list = []
        try { list = JSON.parse(json) } catch (e) { return }
        // Merge, not replace: an `openwindow` event may already have landed,
        // and that record is more current than this snapshot.
        const next = Object.assign({}, root.winRecords)
        for (const c of list) {
            if (!c || !c.address) continue
            // Hyprland reports "0x…", the events drop the "0x".
            const addr = String(c.address).replace(/^0x/, "")
            if (next[addr]) continue
            const w = c.workspace || {}
            next[addr] = {
                cls: c.class || "",
                title: String(c.title || ""),
                ws: String(w.name || w.id || "")
            }
        }
        root.winRecords = next
    }

    function putRecord(addr, ws, cls, title) {
        const next = Object.assign({}, root.winRecords)
        next[addr] = { cls: cls || "", title: title || "", ws: String(ws) }
        root.winRecords = next
    }

    function dropRecord(addr) {
        if (!root.winRecords[addr]) return
        const next = Object.assign({}, root.winRecords)
        delete next[addr]
        root.winRecords = next
    }

    function moveRecord(addr, ws) {
        const r = root.winRecords[addr]
        if (!r || String(ws) === r.ws) return
        const next = Object.assign({}, root.winRecords)
        next[addr] = { cls: r.cls, title: r.title, ws: String(ws) }
        root.winRecords = next
    }

    Connections {
        target: Hyprland

        function onRawEvent(e) {
            if (e.name === "activewindowv2") {
                root.winAddr = e.data.trim()
            } else if (e.name === "activewindow") {
                // "<class>,<title>", empty when nothing is focused. Clearing the
                // address keeps the tile blank instead of showing the closed
                // window's class.
                if (e.data.startsWith(",")) root.winAddr = ""
            } else if (e.name === "openwindow") {
                // "<address>,<workspace>,<class>,<title>" — the only reliable
                // source for the class. Titles may contain commas, so split
                // only the first three fields.
                const parts = e.data.split(",")
                if (parts.length >= 4) {
                    const addr = parts[0].trim()
                    const ws   = parts[1].trim()
                    const cls  = parts[2].trim()
                    const title = parts.slice(3).join(",")
                    root.putRecord(addr, ws, cls, title)
                }
            } else if (e.name === "closewindow") {
                root.dropRecord(e.data.trim())
            } else if (e.name === "movewindow" || e.name === "movewindowv2") {
                // movewindow is "<address>,<workspace-name>"; movewindowv2 is
                // "<address>,<workspace-id>,<workspace-name>". The name is the
                // last field in both, and the name is what records key on.
                const parts = e.data.split(",")
                if (parts.length >= 2)
                    root.moveRecord(parts[0].trim(), parts[parts.length - 1].trim())
            } else if (e.name === "windowtitlev2") {
                // "<address>,<title>"
                const i = e.data.indexOf(",")
                if (i > 0) {
                    const addr = e.data.slice(0, i).trim()
                    const r = root.recordOf(addr)
                    if (r) root.putRecord(addr, r.ws, r.cls, e.data.slice(i + 1))
                }
            }
        }
    }

    Process {
        id: clientsSeed
        command: ["hyprctl", "clients", "-j"]
        running: true
        stdout: StdioCollector {
            onStreamFinished: root.seedFromClients(text)
        }
    }
}
