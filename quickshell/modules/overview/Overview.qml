import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland
import "../../services"

PanelWindow {
    id: root

    property bool overviewOpen: false
    property string selectedKind: "normal"
    property string selectedNormal: ""

    // The surface outlives the open state by a beat. A ScreencopyView that is
    // still alive when a layer surface unmaps crashes this Quickshell build
    // (SIGSEGV in QQuickWindow teardown, reproduced on every close), so the
    // previews are destroyed first - their models are gated on overviewOpen -
    // and the surface follows. One 50 ms frame was enough to avoid it; this
    // keeps a margin and is invisible, the scrim has already faded out by then.
    property bool surfaceVisible: false

    // The morph's state. "opening" and "closing" are flights in progress;
    // "open" is the settled overview. The ghosts are separate items above the
    // tile because the tile clips, and they are destroyed before the surface
    // unmaps like every other capture view.
    property string morphPhase: ""
    property var morphGhosts: []
    property var morphReady: []
    property int morphLanded: 0
    property bool morphPlaying: false
    // The scrim is deliberately not bound to overviewOpen. It waits for the
    // ghosts' first frames: dimming before the copies are on their windows
    // would make the copies pop out of an already-dark desktop.
    property bool scrimShown: false
    property real ghostOpacity: 1
    property Item centrePreview: null
    property var surfaceOrigin: ({ x: 0, y: 0 })

    // The flight starts this long after the scrim does. It is measured from the
    // toggle rather than from the frame the ghosts are ready, because the scrim
    // can begin on the mapping frame: the setup in between (the geometry query,
    // the first captures) then overlaps the lead instead of being added to it.
    // Measured before this change: 39 ms of setup plus 60 ms of lead made motion
    // start 102 ms after the key, which reads as the overview arriving and then
    // pausing before anything shrinks.
    readonly property int scrimLead: 60
    property double openedAt: 0
    property int playLead: 0

    // The flight is timed by Hyprland, not here: `windowsMove` is the animation
    // for a window changing rect, which is what the ghost is doing. It has no
    // Out counterpart, so closing mirrors the move animation exactly. Read live
    // from services/Motion.qml, which follows configreloaded.
    readonly property int morphDuration: Motion.duration("windows")
    readonly property var morphCurve: Motion.curve("specialWorkspaceIn")
    readonly property int morphStagger: 18

    // The centre tile's border, in flight. It is the fourth moving element: the
    // same duration, the same curve and no stagger, so the outline cannot arrive
    // before or after the windows it encloses. Its ends are the workspace frame
    // on the way in and the tile's own frame on the way out - the border belongs
    // to the workspace, not to the windows inside it, so a single small floating
    // window cannot drag it down to its own size. The frame lands exactly on the
    // tile's border rect, which is what lets the tile take its border back
    // without a seam. It is created per flight rather than kept alive, so
    // progress always starts at zero.
    property rect morphFrameFrom: Qt.rect(0, 0, 0, 0)
    property rect morphFrameTo: Qt.rect(0, 0, 0, 0)
    property bool morphFrameVisible: false
    property bool morphFrameTailFade: false
    property bool morphFrameInstant: false

    // True while the flying frame stands in for the centre tile's border. The
    // opening phase counts before the frame exists: the tile is created first,
    // and its border appearing and then handing over to the flying one would
    // blink. During a plain close the tile keeps its border until the frame is
    // built, which happens while the warm-up query runs and is a same-rect swap.
    readonly property bool frameOwnsTile:
        morphFrameVisible || morphPhase === "opening"

    // Hyprland's foreign-toplevel objects carry no geometry on this build
    // (`lastIpcObject` comes back empty), so the rects are read from
    // `hyprctl clients` at the two moments they are needed. The query takes
    // about one frame; the flight waits for it rather than starting from a
    // guessed position.
    property var windowGeometry: ({})
    property bool geometryFresh: false
    // Set when the monitor query has answered too: the window rects
    // are useless until the surface's offset from the screen is known.
    property bool monitorsFresh: false

    // The usable area of the monitor in screen coordinates: the monitor minus the
    // zones the bar reserves. The centred tile is a picture of exactly this, so
    // its frame is the workspace frame, and every window inside it can be placed
    // at its true relative size and position. That is what keeps a small floating
    // window small in the preview instead of stretching it to fill a cell.
    // Until the first monitor query it is the nominal monitor, whose 16:9 is 3.6%
    // off this screen's bar-reduced area - a difference the flight never sees,
    // because it waits for the query (see `monitorsFresh`).
    property rect workspaceArea: Qt.rect(0, 0, 1920, 1080)

    // The monitor in pixels, and the wallpaper the compositor is showing. The
    // previews need both: the wallpaper is drawn as the monitor rect scaled by
    // the same transform as the windows, so the 70% their captures are drawn at
    // composites over what the desktop composites over.
    readonly property size monitorSize: Qt.size(
        Math.round(screen && screen.width > 0 ? screen.width : designWidth),
        Math.round(screen && screen.height > 0 ? screen.height : designHeight))
    readonly property string wallpaperUrl: Wallpaper.url
    readonly property real workspaceAspect: workspaceArea.height > 0
        ? workspaceArea.width / workspaceArea.height
        : 16 / 9

    readonly property color fg: Colors.fg
    readonly property color fgMid: Colors.fgMid
    readonly property color fgDim: Colors.fgDim
    readonly property int bodySize: Look.barText

    // Every size in this file is written in pixels for a 1920x1080 screen and
    // scaled to the monitor, so another resolution gets the same layout at its
    // own scale instead of the same pixel sizes. The reference is the monitor,
    // not this surface: the surface is 38 px shorter because the bar reserves
    // its strip, and scaling by that would shrink every size by 3.5%.
    readonly property real designWidth: 1920
    readonly property real designHeight: 1080
    readonly property real widthScale:
        (screen && screen.width > 0 ? screen.width : width) / designWidth
    readonly property real heightScale:
        (screen && screen.height > 0 ? screen.height : height) / designHeight

    // Horizontal and vertical sizes scale separately so a non-16:9 monitor
    // still fits. On this one the two factors are both exactly 1.0.
    function across(px) {
        return Math.round(px * widthScale)
    }

    function down(px) {
        return Math.round(px * heightScale)
    }

    readonly property real previewAreaWidth:
        Math.max(down(320), Math.min(width * 0.86, across(1500)))
    readonly property int previewGap: across(18)
    readonly property int labelHeight: down(28)
    // Distance from the top of the surface to the strip.
    readonly property int stripTopMargin: down(20)
    // The centred tile starts below the strip and ends above the hint, so it
    // grows into whatever the strip leaves over. These are the breathing room
    // on either side of it, kept as tight as the hint allows: every pixel held
    // back here comes straight off the tile's width (it is height-bound).
    readonly property int centreGap: down(20)
    readonly property int hintReserve: down(40)
    // Height of the whole top band. It is a constant rather than a function of
    // the strip's width: the band is the only place the centred tile can take
    // height from, and every pixel it gives up becomes 1.84 pixels of tile
    // width. At 110 the band leaves the centre about 1467 px wide on this
    // monitor.
    readonly property int stripFrameHeight: down(110)

    // The height the strip row takes when it has anything in it, reserved from
    // the lists that populate it rather than read back from the row. The row's
    // height only exists once its delegates have laid out, a frame or more after
    // the surface maps, and the centred tile's position must not wait for that:
    // measured on a cold open, the tile was at y=40 when the copies were built
    // and at y=178 once the strip appeared, so the frame and the copies landed on
    // one layout while the previews drew another.
    readonly property int stripBandHeight:
        otherNormalItems.length > 0 ? stripFrameHeight + labelHeight : 0

    readonly property var normalItems: {
        const names = new Set(WindowState.occupiedNormal)
        const active = WindowState.focusedWorkspaceName
        if (active && !active.startsWith("special:"))
            names.add(active)

        const items = []
        for (const name of names) {
            if (!name)
                continue
            const id = Number(name)
            items.push({
                name: String(name),
                label: Number.isInteger(id) && id >= 1 && id <= 10
                    ? roman(id)
                    : String(name),
                active: String(name) === String(active)
            })
        }
        items.sort((a, b) => {
            const aId = Number(a.name)
            const bId = Number(b.name)
            if (Number.isInteger(aId) && Number.isInteger(bId))
                return aId - bId
            if (Number.isInteger(aId))
                return -1
            if (Number.isInteger(bId))
                return 1
            return a.name.localeCompare(b.name)
        })
        return items
    }

    // The workspace the overview opened on. It is frozen for the whole session:
    // a workspace key moves the selection, not this tile, so the big live
    // capture keeps showing where you actually are until you commit.
    property string openedNormalName: ""

    // What owns the centre of the screen: the workspace you were on when the
    // overview opened, never wherever the selection has moved to.
    readonly property string centreNormalName: {
        if (openedNormalName)
            return openedNormalName
        const active = WindowState.focusedWorkspaceName
        return active && !String(active).startsWith("special:")
            ? String(active)
            : ""
    }

    readonly property var currentItem: {
        for (const item of normalItems) {
            if (item.name === centreNormalName)
                return item
        }
        return null
    }

    // The special workspace that is on screen right now, as a full name
    // ("special:music"), or "". Hyprland keeps reporting the *normal* workspace
    // as active when a special is toggled on - the special is drawn above it,
    // not instead of it - so `focusedWorkspaceName` cannot see this and the
    // centre tile used to show a workspace with the special's window missing.
    readonly property string showingSpecialName: {
        const name = String(WindowState.activeSpecialName || "")
        if (name === "")
            return ""
        return name.startsWith("special:") ? name : "special:" + name
    }

    // The windows the centre tile draws: the workspace's, then the showing
    // special's. Specials are a layer above normal windows in Hyprland, so the
    // special's go last in this back-to-front list and paint over the rest -
    // which is what the screen actually looks like. The real rects come from the
    // same `hyprctl clients` query, so the special is placed at its true size and
    // position too, and the flight picks it up without knowing it is special.
    readonly property var centreAddresses: {
        const base = stackOrder(centreNormalName)
        if (showingSpecialName === "")
            return base
        return base.concat(stackOrder(showingSpecialName))
    }

    // Everything else: the workspaces you are not on. Specials are not tiles of
    // their own any more - the one that is showing appears inside the centre
    // tile, as part of what is on screen (see centreAddresses).
    readonly property var otherNormalItems:
        normalItems.filter(item => item.name !== centreNormalName)

    // Selection walks the strip, left to right.
    readonly property var selectableItems:
        otherNormalItems.map(item => ({
            kind: "normal", name: item.name, label: item.label
        }))

    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }
    color: "transparent"
    visible: surfaceVisible

    // address -> Wayland toplevel. Hyprland addresses toplevels with the same
    // string WindowState keys its records by (no "0x"), so the join is exact and
    // no titles are matched. The list is empty for about a second after start,
    // which only means the placeholders keep showing.
    readonly property var liveToplevels: {
        const map = ({})
        const toplevels = Hyprland.toplevels ? Hyprland.toplevels.values : []
        for (const toplevel of toplevels) {
            if (toplevel && toplevel.address && toplevel.wayland)
                map[String(toplevel.address)] = toplevel.wayland
        }
        return map
    }

    // A workspace switch is not dispatched from the key handler. Doing that
    // loses the race with the surface: the layer drops its keyboard grab on
    // close, the focused window is restored, and the restore drags the
    // workspace back - measured as a flat 0/6 successful switches once the big
    // centre preview made teardown slower, and 4/4 once the dispatch waited for
    // the surface to go. So the command is parked here and run afterwards.
    property var pendingSwitch: null

    function runPendingSwitch() {
        const command = pendingSwitch
        pendingSwitch = null
        if (command)
            Quickshell.execDetached(command)
    }

    Timer {
        id: closeHold
        interval: 120
        onTriggered: {
            root.surfaceVisible = false
            switchHold.restart()
        }
    }

    // Runs after the surface has hidden, not just when close has begun.
    Timer {
        id: switchHold
        interval: 100
        onTriggered: root.runPendingSwitch()
    }

    // If the tile or its windows never produce a frame, the overview must still
    // arrive; these caps keep a flight from becoming a hang.
    Timer {
        id: openFallback
        interval: 180
        onTriggered: root.beginOpenFlight()
    }

    Timer {
        id: ghostTimeout
        interval: 160
        onTriggered: {
            if (root.morphPhase === "opening")
                root.beginOpenFlight()
            else if (root.morphPhase === "closing")
                root.beginCloseFlight()
        }
    }

    Timer {
        id: closeWarmup
        interval: 130
        onTriggered: {
            if (root.morphPhase !== "closing")
                return
            if (root.morphGhosts.length > 0 || root.centrePreview)
                root.beginCloseFlight()
            else
                root.finishClose()
        }
    }

    // The opacity rule is not queryable, so it is read from the file that states
    // it. `cat` through sh resolves ${HOME} without this file needing to know
    // where the Hyprland config lives.
    Process {
        id: opacityQuery
        command: ["sh", "-c", "cat \"$HOME/.config/hypr/modules/rules.lua\""]
        running: true
        stdout: StdioCollector {
            onStreamFinished: root.applyWindowOpacity(text)
        }
    }

    // opacity.sh rewrites the rule and then reloads Hyprland, so this is the
    // event that means the number changed.
    Connections {
        target: Hyprland

        function onRawEvent(event) {
            if (event.name === "configreloaded")
                opacityQuery.running = true
        }
    }

    // Hyprland's foreign-toplevel objects carry no geometry on this build, so
    // the rects come from the compositor's own client list.
    Process {
        id: geometryQuery
        command: ["hyprctl", "clients", "-j"]
        running: false
        stdout: StdioCollector {
            onStreamFinished: root.applyWindowGeometry(text)
        }
    }

    // Where this surface starts on the monitor. Hyprland reports window rects in
    // screen coordinates and the ghosts are drawn in surface coordinates, so the
    // offset has to come off every window rect. It is the monitor's reserved top
    // zone, because the surface is placed directly under the bar.
    //
    // Quickshell's `Hyprland.monitorFor(screen).lastIpcObject` cannot be used for
    // this: it is a snapshot taken on a monitor event, and it was measured
    // holding `reserved: [0,0,0,0]` at the moment the overview opened while
    // `hyprctl` reported 38. That made every flight draw its windows 38 px too
    // low - the copies started below their real windows on open and landed below
    // them on close, which is the "does not match" seam. Asking the compositor
    // costs one more query inside a wait the flight already has.
    Process {
        id: monitorQuery
        command: ["hyprctl", "monitors", "-j"]
        running: false
        stdout: StdioCollector {
            onStreamFinished: root.applyMonitors(text)
        }
    }

    // The scrim leads the flight by 60 ms, as decided: by the time the copies
    // leave their windows those windows are already dark.
    Timer {
        id: playDelay
        interval: root.playLead
        onTriggered: {
            if (root.morphPhase === "open") {
                root.morphPlaying = true
                landingTimeout.restart()
            }
        }
    }

    // A cap, not the animation: it force-finishes a flight whose landings never
    // arrive. It has to outlast duration + the last window's stagger (three
    // gaps for the four window maximum).
    Timer {
        id: landingTimeout
        interval: root.morphDuration + root.morphStagger * 3 + 130
        onTriggered: {
            if (root.morphPhase === "open") {
                root.ghostOpacity = 0
                ghostFade.restart()
            } else if (root.morphPhase === "closing") {
                root.finishClose()
            }
        }
    }

    Timer {
        id: ghostFade
        interval: 120
        onTriggered: {
            root.clearFrame()
            root.morphGhosts = []
            root.morphReady = []
            root.morphPlaying = false
            root.ghostOpacity = 1
        }
    }

    WlrLayershell.namespace: "quickshell:workspace-overview"
    WlrLayershell.layer: WlrLayer.Overlay
    // Only grab the keyboard while the overview is actually open: the surface
    // lingers for a moment after closing, and an exclusive grab with nothing on
    // it would eat keystrokes.
    WlrLayershell.keyboardFocus: root.overviewOpen
        ? WlrKeyboardFocus.Exclusive
        : WlrKeyboardFocus.None

    function roman(value) {
        const digits = [
            [10, "X"], [9, "IX"], [5, "V"], [4, "IV"], [1, "I"]
        ]
        let remaining = value
        let result = ""
        for (const [amount, symbol] of digits) {
            while (remaining >= amount) {
                result += symbol
                remaining -= amount
            }
        }
        return result
    }

    // The centred tile is the workspace, so its frame takes the workspace's
    // aspect rather than 16:9: on this monitor the usable area is 1920x1042
    // (1.843), not 1920x1080. Without that the frame would letterbox the real
    // layout by 28 px and the border would no longer be the workspace edge.
    // Sized from the space between the strip and the hint, still capped by
    // previewAreaWidth, so a taller strip or another monitor shrinks it instead
    // of colliding.
    function currentWidth() {
        const available = Math.max(1, centreArea.height - labelHeight)
        return Math.min(previewAreaWidth, available * workspaceAspect)
    }

    // Strip previews: the same rule as before, so their size did not change.
    // The divisor is the number of tiles the strip actually draws: the current
    // workspace is no longer one of them, and counting it used to leave the row
    // short of previewAreaWidth (five normals squeezed into four tiles).
    // A strip preview is as wide as its band is tall, at the 16:9 the design was
    // written for: 110 down() x 16/9 = 196 px. It used to be whatever divided
    // previewAreaWidth, which made them 361 x 110 - a 3.3:1 bar, wider than any
    // window they show, and a size that came from spare space rather than from
    // the design. Now the band height sets both dimensions.
    //
    // The height is the only free variable left, so this stays a fit: if enough
    // workspaces are open that 16:9 tiles would overrun previewAreaWidth, they
    // shrink together rather than spill off the screen.
    function stripTileWidth() {
        const normals = otherNormalItems.length
        if (normals <= 0)
            return 0

        const natural = Math.round(stripFrameHeight * workspaceAspect)
        const gaps = previewGap * (normals - 1)
        const available = Math.max(1, previewAreaWidth - gaps)
        return Math.max(1, Math.min(natural, available / normals))
    }

    function windowAddresses(workspaceName) {
        return WindowState.windowsOn(workspaceName)
    }

    // The same windows in painting order for a preview: back to front, so the
    // window focused last covers the others exactly as it does on the desktop.
    // A miniature that packed every window into its own cell could not show this;
    // the true-size layout can, so the order has to be the desktop's.
    // focusHistoryID is 0 for the focused window, so descending rank puts the
    // oldest at the back. Windows the geometry query has not described yet sort
    // behind everything and keep their discovery order (the sort is stable).
    function stackRank(address) {
        const geometry = windowGeometry[String(address)]
        return geometry && geometry.focus !== undefined
            ? geometry.focus
            : Number.MAX_SAFE_INTEGER
    }

    function stackOrder(workspaceName) {
        return windowAddresses(workspaceName)
            .slice()
            .sort((a, b) => stackRank(b) - stackRank(a))
    }

    // One inner gap for every normal preview, since they are all one size now.
    function windowTileHeight(containerHeight, count) {
        if (count <= 0)
            return 0
        const gap = 8
        return Math.max(14, (containerHeight - gap * (count - 1)) / count)
    }

    // Hyprland draws every window at 70% over the wallpaper: the rule is in
    // hypr/modules/rules.lua and hypr/scripts/opacity.sh rewrites it. A preview is
    // a capture of the window's own surface, which is always opaque, so without
    // this the overview would show a solid window where the desktop shows a
    // translucent one - and the flying copy would be brighter than the window it
    // starts on and lands on. Nothing in Hyprland's IPC reports a rule's opacity
    // (`hyprctl clients -j` has no such field, and `decoration:active_opacity`
    // is the default the rule overrides), so the value is read from the same line
    // opacity.sh edits. It re-reads on `configreloaded`, which is what a load
    // from that script ends with. 1.0 is the fallback: that is exactly the look
    // before this existed, so a failed read cannot make the overview darker.
    property real windowOpacity: 1

    // The first `opacity = "x override"` in the file is the all-windows rule;
    // opacity.sh's sed edits that same first occurrence.
    function applyWindowOpacity(text) {
        const match = String(text).match(/opacity\s*=\s*"([0-9]*\.?[0-9]+)\s+override"/)
        const value = match ? Number(match[1]) : 1
        windowOpacity = value > 0 && value <= 1 ? value : 1
    }

    // --- morph -------------------------------------------------------------
    //
    // A layer surface cannot move real windows, so the flight is carried by
    // ghosts: the window's own capture drawn at its real screen rect, animated
    // into the rect it occupies in the centre tile (and back again on close).
    // Both ends are the window's own aspect - the tile scales the whole
    // workspace uniformly - so the interpolation never distorts it and the ghost
    // lands on the capture the tile draws.

    // Hyprland reports windows in screen coordinates; this surface starts below
    // the bar. The offset comes from the monitor query, which is why the flight
    // waits for it (see `monitorsFresh`). Read live rather than cached, because a
    // stale zero here moves every flying window by the bar's height.
    function applyMonitors(json) {
        let monitors
        try {
            monitors = JSON.parse(json)
        } catch (error) {
            console.warn("Overview: unable to parse Hyprland monitors: " + error)
            monitorsFresh = true
            maybeBuildGhosts()
            return
        }

        let found = null
        for (const monitor of monitors) {
            if (!monitor)
                continue
            if (screen && monitor.name === screen.name) {
                found = monitor
                break
            }
        }
        // One monitor and no name match still means that monitor: the name can
        // differ in case or be missing on some Hyprland versions.
        if (!found && monitors.length === 1)
            found = monitors[0]

        if (found) {
            // Hyprland's reserved array is [left, top, right, bottom].
            const reserved = found.reserved && found.reserved.length >= 4
                ? found.reserved : [0, 0, 0, 0]
            const left = Number(reserved[0] || 0)
            const top = Number(reserved[1] || 0)
            const right = Number(reserved[2] || 0)
            const bottom = Number(reserved[3] || 0)
            const monitorWidth = Number(found.width || 0)
            const monitorHeight = Number(found.height || 0)
            workspaceArea = Qt.rect(
                Number(found.x || 0) + left,
                Number(found.y || 0) + top,
                Math.max(1, monitorWidth - left - right),
                Math.max(1, monitorHeight - top - bottom))
            // The surface is placed exactly on that area, so its origin is the
            // area's origin; window rects are screen coordinates and the ghosts
            // are surface coordinates.
            surfaceOrigin = { x: workspaceArea.x, y: workspaceArea.y }
        }

        monitorsFresh = true
        maybeBuildGhosts()
    }

    function windowFlightRect(address) {
        const geometry = windowGeometry[String(address)]
        if (!geometry)
            return null
        return {
            address: String(address),
            x: geometry.x - surfaceOrigin.x,
            y: geometry.y - surfaceOrigin.y,
            width: geometry.width,
            height: geometry.height,
            aspect: geometry.height > 0
                ? geometry.width / geometry.height
                : 16 / 9
        }
    }

    // Both halves of a flight's input: the window rects and the offset that puts
    // them in this surface's coordinates. They are fetched together and the
    // flight waits for both, so neither can be applied against a stale other.
    function refreshWindowGeometry() {
        // One short-lived `awww query` per open: a wallpaper switched by a
        // keybind while the overview was closed is picked up here, and the
        // previews then composite over the image that is really on screen.
        Wallpaper.refresh()
        geometryFresh = false
        monitorsFresh = false
        geometryQuery.running = true
        monitorQuery.running = true
    }

    function maybeBuildGhosts() {
        if (!geometryFresh || !monitorsFresh)
            return
        if (morphPhase === "opening")
            buildOpenGhosts()
        else if (morphPhase === "closing")
            buildCloseGhosts()
    }

    function applyWindowGeometry(json) {
        let clients
        try {
            clients = JSON.parse(json)
        } catch (error) {
            console.warn("Overview: unable to parse Hyprland clients: " + error)
            geometryFresh = true
            maybeBuildGhosts()
            return
        }

        const next = ({})
        for (const client of clients) {
            if (!client || !client.address || !client.at || !client.size)
                continue
            if (!(client.size[1] > 0))
                continue
            next[String(client.address).replace(/^0x/, "")] = {
                x: Number(client.at[0]),
                y: Number(client.at[1]),
                width: Number(client.size[0]),
                height: Number(client.size[1]),
                // 0 is the focused window and it grows with age. The preview uses
                // it for stacking, which is why it is stored with the rect.
                focus: Number(client.focusHistoryID) || 0
            }
        }
        windowGeometry = next
        geometryFresh = true
        maybeBuildGhosts()
    }

    // The smallest box that contains every given rect. The frame's flight uses
    // this so it can enclose all the flying windows at once: both ends of every
    // ghost lie inside the corresponding end of the frame, and both interpolate
    // with the same curve, so the frame keeps enclosing them for the whole trip.
    // The rect WorkspacePreview draws the centre tile's border on, in
    // morphLayer coordinates: the whole tile width, with the label excluded.
    // The workspace frame, in this surface's coordinates. On this setup it is the
    // whole surface (the surface is placed on the area the bar leaves), but it is
    // derived rather than assumed, so another reserved zone still lines up.
    function workspaceBox() {
        return Qt.rect(workspaceArea.x - surfaceOrigin.x,
                       workspaceArea.y - surfaceOrigin.y,
                       workspaceArea.width, workspaceArea.height)
    }

    function tileFrameRect() {
        if (!centrePreview)
            return Qt.rect(0, 0, 0, 0)
        const mapped = centrePreview.mapToItem(morphLayer, 0, 0)
        return Qt.rect(mapped.x, mapped.y,
                       centrePreview.width, centrePreview.frameHeight)
    }

    function beginFrame(box, closing) {
        morphFrameFrom = closing ? tileFrameRect() : box
        morphFrameTo = closing ? box : tileFrameRect()
        // Closing replaces the tile's border one-for-one, so it must not fade
        // in; opening has no border around the real window to replace, so it
        // materializes. Closing also expands onto the window itself, where a
        // hairline would sit on the window edge and blink out, so the last
        // third dissolves instead.
        morphFrameTailFade = closing
        morphFrameInstant = closing
        morphFrameVisible = true
    }

    function clearFrame() {
        morphFrameVisible = false
        morphFrameTailFade = false
        morphFrameInstant = false
    }

    // The frame reached the tile's border rect (opening) or dissolved on the
    // window (closing). Either way the tile's own border is the correct outline
    // from here, so hand it back.
    function morphFrameLanded() {
        morphFrameVisible = false
        // With copies in flight the close ends on the last copy's landing, and
        // an open fades the layer once they are all down. With none the frame is
        // the whole flight, so its landing is the end of it in both directions.
        if (morphGhosts.length > 0)
            return
        if (morphPhase === "closing") {
            finishClose()
        } else if (morphPhase === "open") {
            landingTimeout.stop()
            morphPlaying = false
        }
    }

    function abortMorph() {
        openFallback.stop()
        ghostTimeout.stop()
        closeWarmup.stop()
        playDelay.stop()
        landingTimeout.stop()
        ghostFade.stop()
        clearFrame()
        morphGhosts = []
        morphReady = []
        morphLanded = 0
        morphPlaying = false
        ghostOpacity = 1
        morphPhase = ""
    }

    // True when two flights carry the same windows to the same rects. Used to
    // leave an already-correct flight alone: rebuilding it restarts every
    // capture, which costs a frame of black in each copy.
    function sameFlight(a, b) {
        if (a.length !== b.length)
            return false
        for (let i = 0; i < a.length; ++i) {
            if (a[i].address !== b[i].address)
                return false
            const pairs = [["fromRect", a[i].fromRect, b[i].fromRect],
                           ["toRect", a[i].toRect, b[i].toRect]]
            for (const [, p, q] of pairs) {
                if (p.x !== q.x || p.y !== q.y
                        || p.width !== q.width || p.height !== q.height)
                    return false
            }
        }
        return true
    }

    function buildOpenGhosts() {
        if (morphPhase !== "opening" || !centrePreview || !currentItem)
            return
        if (!geometryFresh)
            return
        // Once the copies are playing their rects are fixed for the trip; a
        // rebuild here would restart the captures mid-flight.
        if (morphPlaying)
            return
        // A surface that has just mapped can be laid out a frame later. The tile
        // exists by then, but at the degenerate size a zero-height parent gives
        // it, and rects measured from that fly to a point. A usable tile's frame
        // is taller than its label; the delegate calls this again when its size
        // changes, so waiting costs a frame rather than the flight. (Measured on
        // the first open after a launch: a 1.8 px tile sent the window to a
        // 1x1 rect at the surface origin.)
        if (!(centrePreview.frameHeight > centrePreview.labelHeight))
            return
        // The tile's own list, in its own order: the copies must be the windows
        // the preview draws, or one of them would fly to a rect nothing shows.
        const addresses = centrePreview.shownAddresses
        const ghosts = []
        for (let index = 0; index < addresses.length; ++index) {
            const window = windowFlightRect(addresses[index])
            if (!window)
                continue
            const rect = centrePreview.windowRect(window.address)
            if (!(rect.width > 0) || !(rect.height > 0))
                continue
            const mapped = centrePreview.mapToItem(morphLayer, rect.x, rect.y)
            ghosts.push({
                address: window.address,
                fromRect: Qt.rect(window.x, window.y,
                                  window.width, window.height),
                toRect: Qt.rect(mapped.x, mapped.y, rect.width, rect.height),
                delay: index * root.morphStagger
            })
        }

        if (ghosts.length === 0) {
            // Nothing to fly. That is a flight of the frame alone when the
            // workspace is really empty, but a build that ran before the window
            // list arrived looks identical - and starting the flight there is
            // what turned the first open after a launch into a plain crossfade.
            // `seeded` separates the two; anything else waits for the delegates
            // to re-ask, with `openFallback` covering a list that never comes.
            if (WindowState.seeded && centrePreview.shownAddresses.length === 0)
                beginOpenFlight()
            return
        }

        // The tile's size can still settle after the first pass: the surface's
        // own width and the monitor query arrive in that order, so the tile
        // measured 1415x796 -> 1467x768 -> 1467x796 on a cold open. The position
        // no longer moves, because the strip's band is reserved from the lists
        // (`stripBandHeight`) rather than read back from the laid-out row - that
        // was what once sent the copies 138 px above the tile. Rebuilding on a
        // size change keeps the copies on the rects the tile draws; `sameFlight`
        // means a layout that did not change costs nothing and keeps the
        // captures it has.
        if (sameFlight(morphGhosts, ghosts))
            return

        // The frame leaves from the workspace's own edge, not from a box around
        // the windows: that edge is what the tile's border becomes, so it is the
        // same object the whole way in.
        beginFrame(workspaceBox(), false)

        morphGhosts = ghosts
        morphReady = []
        morphLanded = 0
        ghostOpacity = 1
        ghostTimeout.restart()
    }

    function ghostFrameReady(address) {
        if (morphReady.indexOf(address) >= 0)
            return
        const ready = morphReady.slice()
        ready.push(address)
        morphReady = ready
        if (morphGhosts.length === 0 || ready.length < morphGhosts.length)
            return
        if (morphPhase === "opening")
            beginOpenFlight()
        else if (morphPhase === "closing")
            beginCloseFlight()
    }

    function beginOpenFlight() {
        if (morphPhase !== "opening")
            return
        openFallback.stop()
        ghostTimeout.stop()
        // The frame is one of the things a flight moves, and on an empty
        // workspace it is the only one: there are no copies to build against.
        // buildOpenGhosts builds it next to its copies, so this only catches the
        // flights that never get that far (an empty workspace, or a window list
        // that never arrived). Without it the tile's border popped in instead of
        // the frame sweeping across, which is the one case the animation read
        // differently.
        if (!morphFrameVisible && centrePreview)
            beginFrame(workspaceBox(), false)
        morphPhase = "open"
        morphPlaying = false
        morphLanded = 0
        ghostOpacity = 1
        scrimShown = true

        // Whatever is left of the lead. Usually this is 20-30 ms, since the scrim
        // has been ramping since the surface mapped.
        const elapsed = openedAt > 0 ? Date.now() - openedAt : scrimLead
        playLead = Math.max(0, scrimLead - elapsed)
        if (playLead <= 0 && elapsed > 0) {
            morphPlaying = true
            landingTimeout.restart()
        } else {
            playDelay.restart()
        }
    }

    function beginCloseFlight() {
        if (morphPhase !== "closing")
            return
        // A workspace with no windows still has one thing to fly out: the frame
        // itself. It leaves the tile's border and expands to the workspace edge,
        // so an empty close is the same flight as a populated one with no copies
        // inside instead of the border blinking off.
        if (!morphFrameVisible) {
            if (!centrePreview) {
                // No tile to leave from either, so there is no flight to build.
                finishClose()
                return
            }
            beginFrame(workspaceBox(), true)
        }
        closeWarmup.stop()
        ghostTimeout.stop()
        // The ghosts start on the rects the tile is showing, so dropping the
        // tile on this frame is invisible; the chrome goes with it.
        overviewOpen = false
        scrimShown = false
        morphPlaying = true
        morphLanded = 0
        landingTimeout.restart()
    }

    function ghostLanded() {
        morphLanded += 1
        if (morphGhosts.length === 0 || morphLanded < morphGhosts.length)
            return
        landingTimeout.stop()
        if (morphPhase === "open") {
            // The tile's own live capture is already underneath, showing the
            // same window, so the ghost can simply fade away on the spot.
            ghostOpacity = 0
            ghostFade.restart()
        } else if (morphPhase === "closing") {
            finishClose()
        }
    }

    function finishClose() {
        if (morphPhase !== "closing")
            return
        ghostFade.stop()
        clearFrame()
        // The close can also end here without beginCloseFlight ever running:
        // neither the copies nor the frame got built. This is the only other
        // place that lowers these two, and leaving overviewOpen true made the
        // next toggle take the close branch again - the surface was already gone,
        // there was nothing to build, and the overview could not be reopened.
        // (Empty workspace: first open and close looked fine, every toggle after
        // that did nothing.)
        overviewOpen = false
        scrimShown = false
        morphGhosts = []
        morphReady = []
        morphPlaying = false
        morphPhase = ""
        closeHold.restart()
    }

    function buildCloseGhosts() {
        if (morphPhase !== "closing" || !centrePreview || !currentItem)
            return
        if (morphGhosts.length > 0)
            return
        // A frame-only flight (an empty workspace, so nothing to build) may
        // already be under way by the time a slow geometry query answers.
        // Rebuilding here would reset `morphPlaying` and stop it mid-trip.
        if (morphPlaying)
            return

        // The same list the tile is drawing, so the copies leave the rects that
        // are actually on screen - including the four window cap and the
        // stacking order.
        const addresses = centrePreview ? centrePreview.shownAddresses
                                        : windowAddresses(currentItem.name)
        const ghosts = []
        for (let index = 0; index < addresses.length; ++index) {
            const window = windowFlightRect(addresses[index])
            if (!window)
                continue
            const rect = centrePreview
                ? centrePreview.windowRect(window.address)
                : Qt.rect(0, 0, 0, 0)
            if (!(rect.width > 0) || !(rect.height > 0))
                continue
            const mapped = centrePreview.mapToItem(morphLayer, rect.x, rect.y)
            ghosts.push({
                address: window.address,
                fromRect: Qt.rect(mapped.x, mapped.y, rect.width, rect.height),
                toRect: Qt.rect(window.x, window.y,
                                window.width, window.height),
                delay: index * root.morphStagger
            })
        }

        if (ghosts.length === 0)
            // No copies to fly. `beginCloseFlight()` still builds the frame, so
            // an empty workspace closes with the same flight, just without them.
            return

        // Starts on the tile's own border and expands back to the workspace
        // frame. Not to the envelope of the windows: the frame is the workspace,
        // so a single small floating window must not drag it down to its own
        // size on the way out.
        beginFrame(workspaceBox(), true)
        morphGhosts = ghosts
        morphReady = []
        morphLanded = 0
        morphPlaying = false
        ghostOpacity = 1
    }

    function openOverview() {
        // The tile in the middle is the workspace you are on at this moment.
        // Freeze it here: a workspace key only moves the selection, so the
        // centre keeps showing where you are until something is committed.
        const active = WindowState.focusedWorkspaceName
        openedNormalName = active && !String(active).startsWith("special:")
            ? String(active)
            : ""
        // Nothing is preselected: the centre tile already is the workspace you
        // are on, and Enter on it would only close the overview.
        selectedKind = ""
        selectedNormal = ""
        // A switch committed just before reopening still has to happen; the
        // timers that would have run it are about to be stopped.
        closeHold.stop()
        switchHold.stop()
        runPendingSwitch()

        abortMorph()
        // Read before mapping: the surface must not shift the reserved zone
        // this offset is taken from.
        refreshWindowGeometry()
        morphPhase = "opening"
        openedAt = Date.now()
        // Dim from the mapping frame. Nothing is flying yet, but the overview is
        // on screen and this is the response to the key.
        scrimShown = true
        // Map first: the previews capture when they are created, and they are
        // only created once overviewOpen flips.
        surfaceVisible = true
        overviewOpen = true
        openFallback.restart()
    }

    function closeOverview() {
        if (morphPhase === "closing")
            return
        if (!overviewOpen) {
            closeHold.restart()
            return
        }
        if (morphPhase === "opening") {
            // No stable rects to start from yet: finish as a plain close.
            abortMorph()
            overviewOpen = false
            scrimShown = false
            closeHold.restart()
            return
        }

        // Read the windows where they are now, not where they were at open:
        // they may have moved or resized since. The tile stays up while the
        // query runs, then the ghosts start on the rects it is showing.
        ghostFade.stop()
        abortMorph()
        morphPhase = "closing"
        refreshWindowGeometry()
        closeWarmup.restart()
    }

    function toggleOverview() {
        if (overviewOpen)
            closeOverview()
        else
            openOverview()
    }

    // The command that focuses a workspace, built once so the deferred switch
    // and the immediate one cannot drift apart.
    function focusCommand(name) {
        const numericId = Number(name)
        let workspaceValue
        if (Number.isInteger(numericId) && numericId > 0) {
            workspaceValue = String(numericId)
        } else {
            const escapedName = String(name)
                .replace(/\\/g, "\\\\")
                .replace(/"/g, "\\\"")
                .replace(/\n/g, "\\n")
            workspaceValue = "\"" + escapedName + "\""
        }

        return [
            "hyprctl",
            "eval",
            "hl.dispatch(hl.dsp.focus({ workspace = " + workspaceValue + " }))"
        ]
    }

    function changeNormal(name) {
        // Deferred, because dispatching while the surface still holds the
        // keyboard loses the switch to the focus restore. See pendingSwitch.
        pendingSwitch = focusCommand(name)
        closeOverview()
    }

    // A workspace number from outside: a workspace keybind while the overview
    // is open, or a digit key on its own. It moves the selection and nothing
    // else - the switch happens on Enter, once the surface has gone.
    // With the overview closed the same number focuses that workspace, so the
    // keybind behaves exactly as it always did.
    function selectWorkspace(name) {
        if (!overviewOpen) {
            // The surface outlives the open state, and dispatching while it
            // still holds the keyboard is what the deferred switch exists to
            // avoid. Park it instead when the surface is still up.
            if (surfaceVisible) {
                pendingSwitch = focusCommand(name)
                switchHold.restart()
            } else {
                Quickshell.execDetached(focusCommand(name))
            }
            return
        }

        // The workspace the overview opened on has no strip tile; its own
        // number selects the big tile, and Enter then just closes.
        if (String(name) === centreNormalName) {
            selectedKind = "centre"
            selectedNormal = ""
            return
        }

        for (const item of otherNormalItems) {
            if (item.name === String(name)) {
                selectItem({ kind: "normal", name: item.name, label: item.label })
                return
            }
        }
        // Anything else is a workspace with no windows, which the overview
        // does not draw, so there is nothing to select.
    }

    function selectItem(item) {
        if (!item)
            return
        selectedKind = item.kind
        selectedNormal = item.kind === "normal" ? item.name : ""
    }

    function moveSelection(delta) {
        const items = selectableItems
        if (items.length === 0)
            return

        let index = -1
        for (let i = 0; i < items.length; i++) {
            const item = items[i]
            if (item.kind === selectedKind && item.name === selectedNormal) {
                index = i
                break
            }
        }

        // Nothing selected yet: enter the strip from whichever end the arrow
        // points at.
        if (index < 0)
            index = delta > 0 ? -1 : 0

        selectItem(items[(index + delta + items.length) % items.length])
    }

    function commitSelection() {
        if (selectedKind === "centre")
            closeOverview()
        else if (selectedNormal)
            changeNormal(selectedNormal)
    }

    onOverviewOpenChanged: {
        if (overviewOpen)
            Qt.callLater(() => keyboardFocus.forceActiveFocus())
    }

    IpcHandler {
        target: "overview"

        function toggle() {
            root.toggleOverview()
        }

        // Called by the workspace keybinds in hypr/modules/keybinds.lua when
        // the overview is up, so Super+N selects instead of switching behind it.
        function workspace(name: string) {
            root.selectWorkspace(name)
        }
    }

    Rectangle {
        id: scrim

        anchors.fill: parent
        color: "transparent"
        opacity: root.scrimShown ? 1.00 : 0

        Behavior on opacity {
            NumberAnimation {
                duration: 110
                easing.type: Easing.OutCubic
            }
        }
    }

    MouseArea {
        anchors.fill: parent
        enabled: root.overviewOpen
        z: 1
        onClicked: root.closeOverview()
    }

    Item {
        id: keyboardFocus
        anchors.fill: parent
        visible: root.overviewOpen
        focus: root.overviewOpen
        z: 2

        Keys.onPressed: event => {
            if (event.key === Qt.Key_Escape) {
                root.closeOverview()
                event.accepted = true
            } else if (event.key === Qt.Key_Return ||
                       event.key === Qt.Key_Enter) {
                root.commitSelection()
                event.accepted = true
            } else if (event.key === Qt.Key_Left ||
                       event.key === Qt.Key_H) {
                root.moveSelection(-1)
                event.accepted = true
            } else if (event.key === Qt.Key_Right ||
                       event.key === Qt.Key_L) {
                root.moveSelection(1)
                event.accepted = true
            } else if (event.key >= Qt.Key_0 && event.key <= Qt.Key_9) {
                const id = event.key === Qt.Key_0
                    ? 10
                    : event.key - Qt.Key_0
                root.selectWorkspace(String(id))
                event.accepted = true
            }
        }

        // The workspaces you are not on, along the top.
        Row {
            id: stripRow
            anchors {
                top: parent.top
                topMargin: root.stripTopMargin
                horizontalCenter: parent.horizontalCenter
            }
            spacing: root.previewGap

            Row {
                id: normalRow
                spacing: root.previewGap

                Repeater {
                    // Gated so the previews (and their capture views) exist
                    // only while the overview is open. See surfaceVisible.
                    model: root.overviewOpen ? root.otherNormalItems : []

                    delegate: WorkspacePreview {
                        required property var modelData

                        uiScale: root.heightScale
                        width: root.stripTileWidth()
                        height: root.stripFrameHeight + root.labelHeight
                        // Short and wide: crop rather than letterbox into
                        // slivers.
                        fit: "cover"
                        workspaceName: modelData.name
                        label: modelData.label
                        addresses: root.stackOrder(modelData.name)
                        toplevels: root.liveToplevels
                        geometry: root.windowGeometry
                        workspaceArea: root.workspaceArea
                        wallpaper: root.wallpaperUrl
                        monitorSize: root.monitorSize
                        selected: root.selectedKind === "normal"
                                  && root.selectedNormal === modelData.name
                        windowOpacity: root.windowOpacity
                        live: selected
                        onActivated: root.changeNormal(workspaceName)
                    }
                }
            }

        }

        // The space the centred tile may use: from under the strip down to the
        // hint. The strip's band is reserved from the lists rather than read off
        // the row, so the tile is in its final place on the first layout pass and
        // the flight builds against a rect that cannot move.
        Item {
            id: centreArea

            anchors {
                top: parent.top
                topMargin: root.stripTopMargin + root.stripBandHeight + root.centreGap
                bottom: parent.bottom
                bottomMargin: root.hintReserve
                left: parent.left
                right: parent.right
            }

            // The workspace you are on: alone, and in the middle of that space.
            // A repeater of at most one, for the same reason the strip uses one:
            // the tile (and its capture view) must not outlive the surface. It
            // is also the only preview left live, so a stale view here is the
            // worst case for the teardown crash described at surfaceVisible.
            Repeater {
                model: root.overviewOpen && root.currentItem
                    ? [root.currentItem] : []

                // Remember the one tile so the ghosts can be built against the
                // rects it is actually laying out, then clear it before the
                // tile (and its capture) goes away.
                onItemAdded: (index, item) => {
                    root.centrePreview = item
                    root.buildOpenGhosts()
                }
                onItemRemoved: (index, item) => {
                    if (root.centrePreview === item)
                        root.centrePreview = null
                }

                delegate: WorkspacePreview {
                    required property var modelData

                    anchors.centerIn: parent

                    uiScale: root.heightScale
                    width: root.currentWidth()
                    // The frame is the workspace, so its height follows the
                    // workspace's aspect rather than 16:9. The label is extra.
                    height: width / root.workspaceAspect + root.labelHeight

                    workspaceName: modelData.name
                    label: modelData.label
                    // Includes the special that is showing over this workspace,
                    // so the miniature is what is on screen.
                    addresses: root.centreAddresses
                    toplevels: root.liveToplevels
                    geometry: root.windowGeometry
                    workspaceArea: root.workspaceArea
                    wallpaper: root.wallpaperUrl
                    monitorSize: root.monitorSize
                    primary: true
                    windowOpacity: root.windowOpacity
                    // The ghosts read windowRect(), so the morph follows the
                    // same transform without knowing about it.
                    // Selected when the workspace key for this very workspace
                    // was pressed: Enter then closes without switching.
                    selected: root.selectedKind === "centre"
                    // The flying frame is the border until it lands.
                    showFrame: !root.frameOwnsTile
                    // The first layout after the surface maps can resize the
                    // tile after the geometry query has arrived; buildOpenGhosts
                    // refuses the degenerate size and is re-asked here.
                    onWidthChanged: root.buildOpenGhosts()
                    onHeightChanged: root.buildOpenGhosts()
                    onYChanged: root.buildOpenGhosts()
                    // The workspace you are on is the one worth watching.
                    live: true
                }
            }
        }
    }

    // The flight itself. Above the tile and the strip so a window can grow past
    // both on its way back to the desktop; the layer fades as a unit when the
    // ghosts land.
    //
    // It is a child of the surface, not of `keyboardFocus`. That matters: the
    // keyboard item is visible only while `overviewOpen`, and a close clears
    // that on the first frame of the flight - so a layer inside it drew the
    // whole reverse flight while invisible, and the close read as an instant
    // cut. It has to outlive `overviewOpen` and live as long as the surface
    // does; the ghosts are destroyed at the end of the flight, not here.
    Item {
        id: morphLayer

        anchors.fill: parent
        z: 40
        opacity: root.ghostOpacity

        Behavior on opacity {
            NumberAnimation {
                duration: 120
                easing.type: Easing.OutCubic
            }
        }

        Repeater {
            model: root.morphGhosts

            delegate: MorphGhost {
                required property var modelData

                address: modelData.address
                source: root.liveToplevels[modelData.address] || null
                fromRect: modelData.fromRect
                toRect: modelData.toRect
                delay: modelData.delay
                duration: root.morphDuration
                curve: root.morphCurve
                windowOpacity: root.windowOpacity
                // A closing ghost follows the window so the frame it lands on
                // matches the desktop; an opening ghost can freeze.
                live: root.morphPhase === "closing"
                closing: root.morphPhase === "closing"
                playing: root.morphPlaying
                onFrameReady: root.ghostFrameReady(modelData.address)
                onLanded: root.ghostLanded()
            }
        }

        // The tile's border, above the ghosts so the outline hugs the shrinking
        // windows instead of being covered by them. It is built per flight -
        // `morphFrameVisible` is the model - so a new flight always starts its
        // progress at zero instead of at the previous landing's.
        Repeater {
            model: root.morphFrameVisible ? 1 : 0

            delegate: MorphFrame {
                fromRect: root.morphFrameFrom
                toRect: root.morphFrameTo
                duration: root.morphDuration
                curve: root.morphCurve
                playing: root.morphPlaying
                tailFade: root.morphFrameTailFade
                instant: root.morphFrameInstant
                // Matches the centre tile's own border, so the hand-off in
                // either direction is a same-colour, same-width line at the same
                // rect.
                borderColor: root.selectedKind === "centre"
                    ? root.fg : root.fgMid
                borderWidth: root.selectedKind === "centre"
                    ? Math.max(1, root.down(2)) : 1
                onLanded: root.morphFrameLanded()
            }
        }
    }
}
