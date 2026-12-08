import Quickshell
import Quickshell.Wayland
import Quickshell.Io
import Quickshell.Hyprland
import Quickshell.Bluetooth
import Quickshell.Networking
import QtQuick
import QtQuick.Layouts
import QtQuick.Shapes
import "../../services"
import "../../components"

// OpBar — optimised replacement for Bar.qml.
//
// Layout follows MyBar.qml: one RowLayout fills the bar, margins live on the
// layout, and a fillWidth spacer pushes the two groups apart. Nothing is
// positioned by chaining off a neighbour's left/right edge, so a group can be
// reordered by moving one block.
//
// Behavioural changes vs Bar.qml:
//   * network state comes from Quickshell.Networking instead of forking
//     `nmcli` every 5 s (2 Process objects + a timer, gone).
//   * workspace occupancy computed once per change, not once per slot.
//   * the `rawEvent -> refreshMonitors()` hack is gone.
//   * special labels dispatch `modules.specialworkspaces`, not the phantom
//     `utils.functions`.
//   * `perfCap` (written, never read) removed.
//
// Dropping in: change shell.qml to `OpBar {}`.

PanelWindow {
    id: root

    // =====================================================================
    //  CONFIG — the knobs worth touching
    // =====================================================================

    // ---- look ----
    readonly property string fontFamily: "Archivo"
    readonly property int    fontSize:   16
    readonly property int    fontWeight: 500
    readonly property color  fg:    "#ffffff"   // active / on
    readonly property color  fgMid: '#b5b5b5'   // occupied / idle
    readonly property color  fgDim: '#707070'   // off / empty

    // ---- layout ----
    readonly property int barHeight:  42
    readonly property int edgeMargin: 25        // clock distance from right edge
    readonly property int itemGap:    ShellSettings.barItemGap
    readonly property int wsCount:    5

    // vertical nudges (px) so glyphs line up optically. Applied as one offset
    // relative to the logo, so the whole row keeps its rhythm.
    readonly property int yDefault:    -1
    readonly property int yLogo:       -3
    readonly property int yWorkspaces: -1

    // ---- behaviour ----
    readonly property int  maxWorkspaces: 10

    // ---- workspaces (centre row, shown on switch) ----
    readonly property int  wsRevealMs:  150     // fade in
    readonly property int  wsFadeMs:    150     // fade out
    readonly property int  wsHoldMs:    1500    // stay visible after the last change

    // ---- active window tile (left) ----
    // Fixed width so a long name can never move the special labels or the
    // gap to them. Elided, so the width is also a hard cap on the text.
    readonly property int  winTileW:     260
    readonly property bool winTileShowTitle: false   // false: class only

    // ---- workspaces ----
    readonly property int wsSlotW: 36
    readonly property int wsSlotH: 22
    readonly property int specialGap: 20

    // Text style shared by the special-workspace labels and the window tile, so
    // the two can never drift apart. Family and weight come from `Glyph`.
    readonly property int wsLabelSize: 17
    readonly property var specials: [
        { name: "music",         label: "Music"         },
        { name: "sysmon",        label: "System"        },
        { name: "communication", label: "Communication" }
    ]

    // The Hyprland Lua module the special-workspace keybinds use, so a click
    // behaves exactly like the keybind. One constant, one place to rename.
    readonly property string specialToggleModule: "modules.specialworkspaces"

    // ---- battery / charge limit ----
    readonly property string conservationPath:
        "/sys/bus/platform/drivers/ideapad_acpi/VPC2004:00/conservation_mode"
    readonly property var chargeLimitCmd: ["sudo", "-n", "/usr/local/bin/charge-limit"]

    // ---- glyphs (Nerd Font) ----
    readonly property string logoGlyph:   "\uf385"   // cachyOS
    readonly property string shieldGlyph: "\uf132"   // fa-shield

    // =====================================================================
    //  WINDOW
    // =====================================================================
    anchors { top: true; left: true; right: true }
    implicitHeight: barHeight
    color: "transparent"

    // =====================================================================
    //  SMALL REUSABLE PIECES
    // =====================================================================
    component Glyph: Text {
        color: root.fg
        font.family: root.fontFamily
        font.pixelSize: root.fontSize
        font.weight: root.fontWeight
    }

    // The special-workspace labels and the window tile share this, so the two
    // are always set in exactly the same face. Family and weight come from
    // `Glyph`; only the size is overridden.
    component WsLabel: Glyph {
        font.pixelSize: root.wsLabelSize
        height: root.wsSlotH
        verticalAlignment: Text.AlignVCenter
    }

    component Hit: MouseArea {
        anchors.fill: parent
        cursorShape: Qt.PointingHandCursor
    }

    // =====================================================================
    //  STATE
    // =====================================================================

    // Battery, wifi and bluetooth state moved to StatusCluster so the lock can
    // read the same values. The bar keeps only what is bar-specific: the
    // charge-limit flag (the lock must never run sudo) and the sysfs reload it
    // triggers. `pluggedIn` is forwarded purely to keep that reload working.
    readonly property bool pluggedIn: statusCluster.pluggedIn

    property bool limitOn: false            // conservation mode
    onPluggedInChanged: limitFile.reload()

    // ---- caffeine (owned by AppState so the System page stays in sync) ----
    readonly property bool caffeine: AppState.caffeine
    IdleInhibitor { window: root; enabled: AppState.caffeine }

    // ---- workspaces ----
    // One scan per change, shared by all 20 slots. Reading t.workspace.id here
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

    // sliding window of `wsCount` slots, clamped to 1..maxWorkspaces
    readonly property int startId: Math.max(1,
        Math.min(maxWorkspaces + 1 - wsCount,
                 focusedId - Math.floor(wsCount / 2)))

    // The numerals are centred in fixed `wsSlotW` slots, so the block's width
    // is the constant `wsSlotW * wsCount`. The old left-side lead/trail
    // padding compensation is gone: it existed only to make the gap after the
    // logo look like `itemGap` when the numerals sat in the left cluster. The
    // numerals now live in the bar centre, where nothing follows them.

    // ---- active special workspace ----
    // `focusedWorkspace` does NOT change when a special workspace is opened
    // (verified on this machine: activeworkspace keeps reporting the normal
    // workspace behind it). The monitor's `lastIpcObject.specialWorkspace`
    // does carry the name, but it is NOT reactive: measured here, the property
    // never re-notified on a toggle, so a binding on it goes stale. The
    // `activespecial` raw event is therefore the live source, with the
    // monitor value only seeding the state at startup.
    property string specialName: {
        const m = Hyprland.focusedMonitor
        const sp = m && m.lastIpcObject ? (m.lastIpcObject.specialWorkspace || {}) : {}
        return sp.name || ""
    }
    readonly property bool specialActive: specialName !== ""

    // ---- window tile model ----
    //
    // The tile cannot read the window's class from the Hyprland object graph on
    // this build. A window opened while the bar is running frequently never
    // gets a populated `lastIpcObject` (measured: it stays at zero keys for
    // minutes, while the window is plainly on screen), and closed windows can
    // leave a "ghost" toplevel in the workspace list with the same empty
    // payload. So `lastIpcObject` cannot tell a live window from a dead one,
    // and cannot supply the class at all.
    //
    // The raw event stream can. `openwindow` carries
    //   <address>,<workspace>,<class>,<title>
    // and is the only reliable source for the class. `closewindow` and
    // `movewindowv2` keep the record set honest, and `workspacev2` /
    // `activespecial` say which workspace we are describing. All of it is
    // event-driven: no polling.

    // address -> { cls, title, ws } for every window we have seen open.
    property var winRecords: ({})

    // The workspace the tile describes, by name. For a special workspace this
    // is "special:<name>"; normal workspaces report their name, which equals
    // the bare id unless the workspace was given a custom name. Events always
    // carry the name, so matching on name (not id) is what keeps a named
    // workspace from losing its windows.
    readonly property string tileWsName: {
        if (specialActive) return specialName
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

    // Used instead of `activeToplevel === null`, which is always null here.
    readonly property int tileWindowCount: tileWindows.length

    // What the tile shows. Empty string keeps the slot (and its width) in
    // place while nothing is focused. Closing the focused window of several
    // can blank the tile for one event; Hyprland fires `activewindowv2` for the
    // window that inherits focus immediately afterwards.
    readonly property string winTileText: {
        if (tileWindowCount === 0) return "Desktop"
        if (winClass === "") return ""
        if (!winTileShowTitle) return winClass
        const r = recordOf(focusedAddr)
        return r && r.title ? winClass + " — " + r.title : winClass
    }
    readonly property bool winTileIsDesktop: tileWindowCount === 0

    // Windows that were already open when the bar started never emit
    // `openwindow`, and their `lastIpcObject` may be empty too, so the object
    // graph cannot seed them. One `hyprctl clients` query at startup can, and
    // it is a single shot rather than a poll.
    function seedWindowRecords(json) {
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

    function putWindowRecord(addr, ws, cls, title) {
        const next = Object.assign({}, root.winRecords)
        next[addr] = { cls: cls || "", title: title || "", ws: String(ws) }
        root.winRecords = next
    }

    function dropWindowRecord(addr) {
        if (!root.winRecords[addr]) return
        const next = Object.assign({}, root.winRecords)
        delete next[addr]
        root.winRecords = next
    }

    function moveWindowRecord(addr, ws) {
        const r = root.winRecords[addr]
        if (!r || String(ws) === r.ws) return
        const next = Object.assign({}, root.winRecords)
        next[addr] = { cls: r.cls, title: r.title, ws: String(ws) }
        root.winRecords = next
    }

    // ---- workspace row reveal ----
    // Starts hidden so there is no flash on startup. Every event that should
    // reveal the row calls pokeWorkspaces(), which shows it and restarts the
    // single hide timer.
    property bool wsVisible: false

    function pokeWorkspaces() {
        wsVisible = true
        wsHideTimer.restart()
    }

    onFocusedIdChanged: {
        // The shield and the hold glyph both depend on limitOn, and sysfs has
        // no change notification, so re-read when focus moves (cheap,
        // non-blocking).
        limitFile.reload()
    }

    // Special workspaces do not move focus (focusedWorkspace keeps reporting
    // the normal workspace), so the raw event is the only signal. `activespecial`
    // data is "<special-name>,<monitor>", empty name when it closes.
    //
    // The reveal is driven from raw events rather than from onFocusedIdChanged
    // so that the initial workspace assignment at startup does not flash the
    // numerals in. `workspace` fires only on a real switch.
    Connections {
        target: Hyprland
        function onRawEvent(e) {
            if (e.name === "activespecial") {
                // "<special-name>,<monitor>", empty name when it closes. This
                // is the only live signal; the monitor's IPC object is stale.
                const i = e.data.indexOf(",")
                root.specialName = i < 0 ? e.data : e.data.slice(0, i)
                pokeWorkspaces()
            } else if (e.name === "workspace" || e.name === "workspacev2") {
                pokeWorkspaces()
            } else if (e.name === "activewindowv2") {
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
                    root.putWindowRecord(addr, ws, cls, title)
                }
            } else if (e.name === "closewindow") {
                root.dropWindowRecord(e.data.trim())
            } else if (e.name === "movewindow" || e.name === "movewindowv2") {
                // movewindow is "<address>,<workspace-name>"; movewindowv2 is
                // "<address>,<workspace-id>,<workspace-name>". The name is the
                // last field in both, and the name is what records key on.
                const parts = e.data.split(",")
                if (parts.length >= 2)
                    root.moveWindowRecord(parts[0].trim(), parts[parts.length - 1].trim())
            } else if (e.name === "windowtitlev2") {
                // "<address>,<title>"
                const i = e.data.indexOf(",")
                if (i > 0) {
                    const addr = e.data.slice(0, i).trim()
                    const r = root.recordOf(addr)
                    if (r) root.putWindowRecord(addr, r.ws, r.cls, e.data.slice(i + 1))
                }
            }
        }
    }

    // Sole timer in the bar: one restartable hide delay. Not a poll.
    Timer {
        id: wsHideTimer
        interval: root.wsHoldMs
        repeat: false
        onTriggered: root.wsVisible = false
    }

    // =====================================================================
    //  HELPERS
    // =====================================================================
    function roman(n) {
        const map = [[10, "X"], [9, "IX"], [5, "V"], [4, "IV"], [1, "I"]]
        let s = ""
        for (const [v, r] of map)
            while (n >= v) { s += r; n -= v }
        return s
    }

    // =====================================================================
    //  BACKGROUND JOBS
    // =====================================================================

    // sysfs has no change notification and FileView.watchChanges does not fire
    // for it, so this is re-read on plug/unplug, on focus change, and after a
    // toggle (see onPluggedInChanged / onFocusedIdChanged / limitSet.onExited).
    FileView {
        id: limitFile
        path: root.conservationPath
        onLoaded: root.limitOn = text().trim() === "1"
    }

    Process { id: limitSet; onExited: limitFile.reload() }

    // One shot at startup: see seedWindowRecords(). Read-only, and the only way
    // to know about windows that opened before this process existed.
    Process {
        id: clientsSeed
        command: ["hyprctl", "clients", "-j"]
        running: true
        stdout: StdioCollector {
            onStreamFinished: root.seedWindowRecords(text)
        }
    }

    SystemClock { id: clock; precision: SystemClock.Minutes }

    // =====================================================================
    //  LAYOUT
    //  MyBar.qml's shape: margins on the layout, a fillWidth spacer in the
    //  middle, and the two clusters as flat siblings. Each cluster is a Row
    //  that fills the bar's height, so "vertically centred" means the bar's
    //  centre and the per-item optical nudges are plain anchor offsets.
    //  Nothing is positioned off a neighbour's left/right edge, so a cluster
    //  can be moved or reordered without re-anchoring anything else.
    // =====================================================================
    RowLayout {
        anchors.fill: parent
        anchors.leftMargin: root.itemGap
        anchors.rightMargin: root.edgeMargin
        spacing: 0

        // ---- left cluster ----
        // One Row: logo, then the workspaces block. Margins live on the Row
        // (MyBar's shape) instead of on each child, so RowLayout only has to
        // place two things and cannot round the inner items independently.
        Row {
            id: leftCluster
            // Fill the bar's height so "centre" means the bar's centre. A Row
            // only sizes to its tallest child (27px here), and centring that
            // lands on a half pixel and rounds the whole cluster 1px low.
            Layout.fillHeight: true
            Layout.alignment: Qt.AlignVCenter
            spacing: root.itemGap

            // logo
            Glyph {
                id: cachyLogo
                anchors.verticalCenter: parent.verticalCenter
                anchors.verticalCenterOffset: root.yLogo
                text: root.logoGlyph
                font.pixelSize: 24
                font.family: "Noto Sans Mono"
            }

            // special workspaces (only the ones enabled in settings)
            Row {
                id: specialRow
                anchors.verticalCenter: parent.verticalCenter
                anchors.verticalCenterOffset: root.yWorkspaces
                spacing: root.specialGap

                Repeater {
                    model: root.specials.filter(s => ShellSettings.isSpecialOn(s.name))

                    delegate: WsLabel {
                        required property var modelData
                        readonly property string full: "special:" + modelData.name
                        readonly property bool running:
                            Hyprland.workspaces.values.some(w => w.name === full)

                        text: modelData.label
                        // Height + vertical centring keep the ink position tied
                        // to the slot rather than to the font's line spacing,
                        // which is what made the labels move when the family
                        // changed.
                        color: running ? root.fg : root.fgDim

                        Hit {
                            onClicked: Quickshell.execDetached([
                                "hyprctl", "dispatch",
                                'require("' + root.specialToggleModule + '").toggle("' + modelData.name + '")'
                            ])
                        }
                    }
                }
            }

            // focused window, as a fixed-width elided tile so a long name can
            // never move the special labels or the gap to them.
            WsLabel {
                id: winTile
                anchors.verticalCenter: parent.verticalCenter
                anchors.verticalCenterOffset: root.yWorkspaces
                width: root.winTileW
                elide: Text.ElideRight
                text: root.winTileText
                // Dimmer than the labels; the placeholder reads dimmer still.
                color: root.winTileIsDesktop ? root.fg
                     : root.winTileText === "" ? root.fgDim
                     :                            root.fg
            }
        }

        // ---- spacer: pushes the right cluster to the far edge ----
        Item { Layout.fillWidth: true }

        // ---- right cluster ----
        // One Row with spacing = itemGap and the margins on the container, the
        // same shape MyBar.qml uses. Keeping the icons in a single Row also
        // means Row's integer layout decides positions, instead of RowLayout
        // rounding each child separately and nudging icons by 1px.
        Row {
            id: rightCluster
            Layout.fillHeight: true
            Layout.alignment: Qt.AlignVCenter
            spacing: root.itemGap

            // charge-limit shield
            Glyph {
                anchors.verticalCenter: parent.verticalCenter
                anchors.verticalCenterOffset: root.yDefault
                text: root.shieldGlyph
                font.pixelSize: 18
                color: root.limitOn ? root.fg : root.fgDim

                Hit {
                    onClicked: {
                        limitSet.command = root.chargeLimitCmd.concat(root.limitOn ? "off" : "on")
                        limitSet.running = true
                    }
                }
            }

            // caffeine cup
            Item {
                id: caffeineIcon
                readonly property real s: 1.4
                readonly property bool active: root.caffeine

                width: Math.round(16 * s)
                height: Math.round(16 * s)
                anchors.verticalCenter: parent.verticalCenter
                anchors.verticalCenterOffset: root.yDefault

                Shape {
                    width: 16
                    height: 16
                    scale: caffeineIcon.s
                    transformOrigin: Item.TopLeft
                    preferredRendererType: Shape.CurveRenderer

                    // cup + handle
                    ShapePath {
                        strokeColor: caffeineIcon.active ? root.fg : root.fgDim
                        strokeWidth: 1.5
                        fillColor: "transparent"
                        capStyle: ShapePath.RoundCap
                        joinStyle: ShapePath.RoundJoin
                        PathSvg {
                            path: "M 2.5 6.5 L 2.5 11 Q 2.5 13.5 5 13.5 L 8 13.5 Q 10.5 13.5 10.5 11 L 10.5 6.5 Z "
                                + "M 11 6.5 A 2.5 2.5 0 0 1 11 11.5"
                        }
                    }

                    // steam (invisible unless active)
                    ShapePath {
                        strokeColor: caffeineIcon.active ? root.fg : "transparent"
                        strokeWidth: 1.5
                        fillColor: "transparent"
                        capStyle: ShapePath.RoundCap
                        PathSvg { path: "M 5 4.2 C 4 3.2 6 2.2 5 1 M 8 4.2 C 7 3.2 9 2.2 8 1" }
                    }
                }

                Hit { onClicked: AppState.toggleCaffeine() }
            }

            // bluetooth, wifi and battery: shared with the lock, so the two can
            // never disagree about charge state. The shield and the clock stay
            // here because they are bar-only.
            StatusCluster {
                id: statusCluster
                anchors.verticalCenter: parent.verticalCenter

                fg:         root.fg
                fgMid:      root.fgMid
                fgDim:      root.fgDim
                gap:        root.itemGap
                yDefault:   root.yDefault
                fontFamily: root.fontFamily
                fontWeight: root.fontWeight
                limitOn:    root.limitOn

                // Clicks belong to the bar. The lock leaves this false, so a
                // stray tap there cannot toggle wifi or bluetooth.
                interactive: true
                onWifiClicked:      Networking.wifiEnabled = !Networking.wifiEnabled
                onBluetoothClicked: if (statusCluster.btAdapter)
                                        statusCluster.btAdapter.enabled = !statusCluster.btAdapter.enabled
            }

            // clock & date
            Row {
                id: clockText
                anchors.verticalCenter: parent.verticalCenter
                anchors.verticalCenterOffset: 2
                spacing: 22

                Glyph {
                    anchors.verticalCenter: parent.verticalCenter
                    text: Qt.formatDateTime(clock.date, "MMMM")
                    font.wordSpacing: -3
                    
                }

                Glyph {
                    anchors.verticalCenter: parent.verticalCenter
                    text: Qt.formatDateTime(clock.date, "dd")
                    font.wordSpacing: -3
                }

                Glyph {
                    anchors.verticalCenter: parent.verticalCenter
                    text: Qt.formatDateTime(clock.date, "HH:mm")
                }
            }
        }
    }

    // ---- centre: numeral workspaces, shown only just after a switch ----
    // A sibling of the RowLayout, anchored to the bar's centre, so it never
    // participates in left/right layout and cannot shift anything when it
    // appears or when the window slides.
    Item {
        id: wsCentre
        anchors.centerIn: parent
        anchors.verticalCenterOffset: root.yWorkspaces
        width: root.wsSlotW * root.wsCount
        height: root.wsSlotH
        clip: true
        opacity: root.wsVisible ? 1 : 0
        visible: opacity > 0
        z: 1

        // Fade direction follows the state that triggered it: appearing uses the
        // short reveal, disappearing the longer fade, so leaving the workspace
        // never snaps the numerals away.
        Behavior on opacity {
            NumberAnimation {
                duration: root.wsVisible ? root.wsRevealMs : root.wsFadeMs
            }
        }

        Repeater {
            model: root.maxWorkspaces

            delegate: Item {
                id: slot
                required property int index

                readonly property int wsId: index + 1
                readonly property int pos: wsId - root.startId
                readonly property bool inWindow: pos >= 0 && pos < root.wsCount
                readonly property bool active: root.focusedId === wsId
                readonly property bool busy: root.occupied.has(wsId)

                x: pos * root.wsSlotW
                width: root.wsSlotW
                height: root.wsSlotH
                opacity: inWindow ? 1 : 0
                visible: opacity > 0

                Behavior on x       { NumberAnimation { duration: 240; easing.type: Easing.OutCubic } }
                Behavior on opacity { NumberAnimation { duration: 180 } }

                Glyph {
                    anchors.centerIn: parent
                    text: root.roman(slot.wsId)
                    transform: Translate { y: -1 }
                    font.family: "Noto Sans"
                    font.pixelSize: 18
                    font.weight: slot.active
                        ? Math.min(900, root.fontWeight + 100)
                        : root.fontWeight
                    color: slot.active ? root.fg
                         : slot.busy   ? root.fgMid
                         :               root.fgDim
                }
            }
        }
    }
}
