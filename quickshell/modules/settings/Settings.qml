pragma ComponentBehavior: Bound
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import QtQuick

import "../../services"

// Blank dashboard: only the 3D PerspectivePanel card remains.
// Toggle:  qs ipc call dashboard toggle
Scope {
    id: root

    // ---- lifecycle -------------------------------------------------------
    property bool showing: false      // logical "dashboard is open"
    property bool mounted: false      // window exists
    property int keepAliveMs: ShellSettings.dashboardKeepAliveMs   // how long the window stays alive after closing
    property string currentPage: "network"
    function show() {
        showing = true;
    }
    function hide() {
        showing = false;
    }
    function toggle() {
        showing = !showing;
    }

    onShowingChanged: {
        if (showing) {
            unmountTimer.stop();
            mounted = true;
        } else {
            unmountTimer.restart();
        }
    }

    Timer {
        id: unmountTimer
        interval: Math.max(600, root.keepAliveMs)
        onTriggered: if (!root.showing)
            root.mounted = false
    }

    // ---- card size (fixed, centered) -------------------------------------
    property real cardMargin: 40
    property real winW: 0
    property real winH: 0
    readonly property real cardWidth: Math.min(1050, Math.max(0, winW - cardMargin * 2))
    readonly property real cardHeight: Math.min(700, Math.max(0, winH - cardMargin * 2))

    IpcHandler {
        target: "dashboard"
        function toggle(): void {
            root.toggle();
        }
        function show(): void {
            root.show();
        }
        function hide(): void {
            root.hide();
        }
        function toggleParallax(): void {
            ShellSettings.dashboardParallax = !ShellSettings.dashboardParallax;
            ShellSettings.scheduleSave();
        }
    }

    // ---- the window: only exists while mounted ---------------------------
    LazyLoader {
        active: root.mounted

        // qmllint disable uncreatable-type
        PanelWindow {
            id: win

            property bool warm: false       // fallback so a broken page can't keep the window hidden
            readonly property bool pageReady: true   // no page loader yet; becomes a real check when pages exist
            readonly property bool canReveal: sized && (pageReady || warm)

            property bool reveal: false
            property bool sized: false
            property bool revealBound: false
            property int warmFrames: 0

            // Wait until the card has been rendered/cached a few frames, then
            // bind reveal to `showing` so the 3D open animation starts smoothly.
            function bindReveal() {
                if (revealBound)
                    return;
                revealBound = true;
                reveal = Qt.binding(function () {
                    return root.showing;
                });
            }

            // fallback so a page that fails to load can't keep the window hidden forever
            Timer {
                running: true
                interval: 600
                onTriggered: win.warm = true
            }

            // reveal once the card can be shown (page loaded, or the fallback fired)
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
                        win.bindReveal();
                }
            }

            anchors {
                top: true
                left: true
                right: true
                bottom: true
            }
            color: "transparent"
            exclusionMode: ExclusionMode.Ignore
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.namespace: "dashboard"
            WlrLayershell.keyboardFocus: root.showing ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None

            // whole screen takes input while open (backdrop closes on click);
            // otherwise clicks pass through
            mask: Region {
                item: root.showing ? backdrop : null
            }

            function syncSize() {
                root.winW = width;
                root.winH = height;
                if (width > 0 && height > 0)
                    sized = true;
            }
            onWidthChanged: syncSize()
            onHeightChanged: syncSize()
            Component.onCompleted: syncSize()

            Rectangle {
                id: backdrop
                anchors.fill: parent
                color: "transparent"
                focus: root.showing

                MouseArea {
                    anchors.fill: parent
                    onClicked: root.hide()
                }
            }

            // ---- the 3D tilt/parallax card ----
            PerspectivePanel {
                id: card
                parallaxEnabled: ShellSettings.dashboardParallax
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

                Rectangle {
                    anchors.fill: parent
                    color: "#80000000"
                    border.color: '#ffffff'
                    border.width: 1
                }

                // swallow clicks so the backdrop doesn't close the card
                MouseArea {
                    anchors.fill: parent
                    onClicked: {}
                }

                // Pages
                NetworkPage {
                    id: networkPage
                    anchors.fill: parent
                    anchors.margins: 24
                    anchors.leftMargin: sidebar.width + networkPage.anchors.margins
                    visible: root.currentPage === "network"
                }
                BluetoothPage {
                    anchors.fill: parent
                    anchors.margins: networkPage.anchors.margins
                    anchors.leftMargin: networkPage.anchors.leftMargin
                    visible: root.currentPage === "bluetooth"
                }

                // SideBar
                Rectangle {
                    id: sidebar
                    anchors.left: parent.left
                    height: parent.height
                    width: 200
                    color: "transparent"

                    border {
                        width: 1
                        color: Colors.fg
                    }

                    Rectangle {
                        id: parentBtn

                        anchors {
                            left: parent.left
                            right: parent.right
                            top: parent.top

                            margins: 8
                            leftMargin: 12
                            rightMargin: parentBtn.anchors.leftMargin
                        }

                        height: 42

                        color: root.currentPage === "network" ? "#1AFFFFFF" : "transparent"

                        border.width: 1
                        border.color: root.currentPage === "network" ? Colors.fg : "transparent"

                        Text {
                            id: parentTxt

                            font {
                                pixelSize: 14
                                family: "Satoshi Medium"
                                weight: Font.DemiBold
                            }

                            anchors.verticalCenter: parent.verticalCenter
                            anchors.left: parent.left
                            anchors.leftMargin: parentBtn.anchors.leftMargin

                            text: "Network"
                            color: root.currentPage === "network" ? Colors.fg : Colors.fgMid
                        }

                        MouseArea {
                            anchors.fill: parent
                            onClicked: root.currentPage = "network"
                        }
                    }

                    // Bluetooth Page
                    Rectangle {

                        anchors {
                            left: parent.left
                            right: parent.right
                            top: parentBtn.bottom

                            margins: parentBtn.anchors.margins
                            leftMargin: parentBtn.anchors.leftMargin
                            rightMargin: parentBtn.anchors.rightMargin
                        }

                        height: parentBtn.height

                        color: root.currentPage === "bluetooth" ? "#1AFFFFFF" : "transparent"

                        border.width: 1
                        border.color: root.currentPage === "bluetooth" ? Colors.fg : "transparent"

                        Text {

                            font {
                                pixelSize: parentTxt.font.pixelSize
                                family: parentTxt.font.family
                                weight: parentTxt.font.weight
                            }

                            anchors.verticalCenter: parent.verticalCenter
                            anchors.left: parent.left
                            anchors.leftMargin: parentBtn.anchors.leftMargin

                            text: "Bluetooth"
                            color: root.currentPage === "bluetooth" ? Colors.fg : Colors.fgMid
                        }

                        MouseArea {
                            anchors.fill: parent
                            onClicked: root.currentPage = "bluetooth"
                        }
                    }
                }
            }
        }
    }
}
