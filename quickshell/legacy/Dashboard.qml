import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import QtQuick.Layouts

// Console-style settings dashboard for CachyOS + Hyprland.
//
//   qs -c dashboard
//   qs -c dashboard ipc call dashboard toggle
//
// Keys while open:  /  focus search,  Esc  close,  Tab  next page
Scope {
    id: root

    property int sidebarWidth: 230
    property string currentPage: "SystemPage"
    property bool advanced: false

    property var sections: [
        { title: "01  OVERVIEW", items: [
            { name: "System",  page: "SystemPage",  keywords: "cachyos kernel scheduler services session uptime hardware" },
            { name: "Battery", page: "BatteryPage", keywords: "power charge profile cpu cap governor" } ] },
        { title: "02  CONNECTIONS", items: [
            { name: "Network",   page: "WifiPage",      keywords: "wifi ethernet dns ip proxy" },
            { name: "Bluetooth", page: "BluetoothPage", keywords: "devices pair audio" } ] }
    ]

    readonly property var navPages: ["SystemPage", "BatteryPage", "WifiPage", "BluetoothPage"]

    // Emitted when a page asks to run a session action (lock / suspend / ...).
    // Nothing is wired up on purpose — connect it in shell.qml where you can
    // see the command you're running.
    signal sessionRequested(string id)

    // ---- lifecycle ------------------------------------------------------
    property bool showing: Sys.openOnStart
    property bool mounted: false
    property int keepAliveMs: 20000

    function show()   { showing = true }
    function hide()   { showing = false }
    function toggle() { showing = !showing }

    onShowingChanged: {
        if (showing) {
            unmountTimer.stop()
            mounted = true
        } else {
            unmountTimer.restart()
        }
    }

    Component.onCompleted: if (showing) mounted = true

    Timer {
        id: unmountTimer
        interval: Math.max(800, root.keepAliveMs)
        onTriggered: if (!root.showing) root.mounted = false
    }

    IpcHandler {
        target: "dashboard"
        function toggle(): void { root.toggle() }
        function show(): void { root.show() }
        function hide(): void { root.hide() }
        function page(name: string): void {
            for (var i = 0; i < root.navPages.length; i++)
                if (root.navPages[i].toLowerCase() === name.toLowerCase()) {
                    root.currentPage = root.navPages[i]
                    return
                }
        }
    }

    // ---- card size ------------------------------------------------------
    property real cardMargin: 40
    property real winW: 0
    property real winH: 0
    readonly property real cardWidth: Math.min(1060, Math.max(320, winW - cardMargin * 2))
    readonly property real cardHeight: Math.min(700, Math.max(320, winH - cardMargin * 2))

    // ---- window ---------------------------------------------------------
    LazyLoader {
        active: root.mounted

        PanelWindow {
            id: win

            property bool warm: false
            readonly property bool pageReady: pageLoader.status === Loader.Ready
            readonly property bool canReveal: sized && (pageReady || warm)

            property bool reveal: false
            property bool sized: false
            property bool revealBound: false
            property int warmFrames: 0

            // Only start the open animation once the page has rendered a few
            // frames, so the first thing you see is not a half-built card.
            function bindReveal() {
                if (revealBound) return
                revealBound = true
                reveal = Qt.binding(function () { return root.showing })
            }

            Timer {
                running: true
                interval: 600
                onTriggered: win.warm = true
            }

            Timer {
                running: win.canReveal && !win.revealBound
                interval: 250
                onTriggered: win.bindReveal()
            }

            Connections {
                target: card.Window.window
                ignoreUnknownSignals: true
                function onFrameSwapped() {
                    if (win.sized && win.pageReady && !win.revealBound && ++win.warmFrames >= 3)
                        win.bindReveal()
                }
            }

            anchors { top: true; left: true; right: true; bottom: true }
            color: "transparent"
            exclusionMode: ExclusionMode.Ignore
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.namespace: "dashboard"
            WlrLayershell.keyboardFocus: root.showing ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None

            // Whole screen takes input while open, so a click outside closes.
            // Closed windows are click-through.
            mask: Region { item: root.showing ? backdrop : null }

            function syncSize() {
                root.winW = width
                root.winH = height
                if (width > 0 && height > 0) sized = true
            }
            onWidthChanged: syncSize()
            onHeightChanged: syncSize()
            Component.onCompleted: syncSize()

            Rectangle {
                id: backdrop
                anchors.fill: parent
                color: "transparent"
                focus: root.showing

                Keys.onPressed: (event) => {
                    if (event.text === "/") {
                        sidebar.focusSearch()
                        event.accepted = true
                    } else if (event.key === Qt.Key_Escape) {
                        root.hide()
                        event.accepted = true
                    } else if (event.key === Qt.Key_Tab) {
                        var i = 0
                        for (var k = 0; k < root.navPages.length; k++)
                            if (root.navPages[k] === root.currentPage) i = k
                        root.currentPage = root.navPages[(i + 1) % root.navPages.length]
                        event.accepted = true
                    }
                }

                MouseArea {
                    anchors.fill: parent
                    onClicked: root.hide()
                }
            }

            // ---- the 3D card ----
            PerspectivePanel {
                id: card
                // whole pixels, so the layer texture is never resampled at a
                // half-pixel offset
                x: Math.round((win.width - width) / 2)
                y: Math.round((win.height - height) / 2)
                width: Math.round(root.cardWidth)
                height: Math.round(root.cardHeight)
                open: win.reveal

                cacheContent: true
                prewarm: win.sized && !win.revealBound
                fadeDuration: 150
                popDuration: 170
                tiltDuration: 220
                popEasing: Easing.OutCubic
                closedScale: 0.93
                pointerYaw: 3.2
                pointerPitch: 2.2

                // swallow clicks so the backdrop doesn't close the card
                MouseArea {
                    anchors.fill: parent
                    onClicked: {}
                }

                Rectangle {
                    anchors.fill: parent
                    color: Theme.bg
                    radius: Theme.radius
                    border.color: Theme.line
                    border.width: Theme.hair
                    clip: true

                    Sidebar {
                        id: sidebar
                        anchors { top: parent.top; bottom: parent.bottom; left: parent.left }
                        width: root.sidebarWidth
                        sections: root.sections
                        current: root.currentPage
                        advanced: root.advanced
                        onPicked: (page) => root.currentPage = page
                        onSearchDone: backdrop.forceActiveFocus()
                        onAdvancedToggled: (on) => root.advanced = on
                    }

                    Rectangle {
                        anchors { top: parent.top; bottom: parent.bottom; left: sidebar.right }
                        width: Theme.hair
                        color: Theme.lineFaint
                    }

                    Item {
                        id: content
                        anchors {
                            top: parent.top
                            bottom: parent.bottom
                            right: parent.right
                            left: sidebar.right
                        }
                        clip: true

                        Loader {
                            id: pageLoader
                            anchors.fill: parent
                            asynchronous: true
                            source: "SettingsPages/" + root.currentPage + ".qml"
                        }

                        Connections {
                            target: pageLoader.item
                            ignoreUnknownSignals: true

                            // Pages that own a session action handle it
                            // themselves; this is the dashboard's hook for
                            // anything else that wants to react.
                            function onSessionAction(id) {
                                root.sessionRequested(id)
                            }
                        }
                    }
                }
            }
        }
    }
}
