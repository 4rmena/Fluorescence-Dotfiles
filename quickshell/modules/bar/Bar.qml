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

// The bar: one RowLayout fills it, margins on the layout, and a fillWidth spacer
// between the clusters, so a group moves by moving one block. The workspace
// numerals are a sibling anchored to the centre. History: docs/BAR-CHANGES.md.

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

    onPluggedInChanged: chargeLimit.reload()

    // ---- caffeine (owned by AppState so the System page stays in sync) ----
    readonly property bool caffeine: AppState.caffeine
    IdleInhibitor { window: root; enabled: AppState.caffeine }

    // ---- workspaces ----
    // Occupancy, focus and the transient numerals reveal live in
    // WorkspaceState; the numerals themselves are in the LAYOUT section.
    WorkspaceState {
        id: workspace
        maxWorkspaces: root.maxWorkspaces
        wsCount: root.wsCount
        wsHoldMs: root.wsHoldMs

        // The shield and the hold glyph both depend on limitOn, and sysfs has
        // no change notification, so re-read when focus moves (cheap,
        // non-blocking).
        onFocusedIdChanged: chargeLimit.reload()
    }

    // ---- window tile model ----
    // Fed by Hyprland raw events: the class cannot be read from the object
    // graph on this build. See WindowTileState.qml for the measurements.
    WindowTileState {
        id: tile
        specialName: workspace.specialName
        showTitle: root.winTileShowTitle
    }

    // ---- charge limit (conservation mode) ----
    // One sysfs read, one toggle command; the shield and the hold glyph are
    // the only readers. See ChargeLimit.qml.
    ChargeLimit {
        id: chargeLimit
        conservationPath: root.conservationPath
        chargeLimitCmd: root.chargeLimitCmd
    }
    readonly property bool limitOn: chargeLimit.limitOn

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
    //  CLOCK
    // =====================================================================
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
                text: tile.tileText
                // Dimmer than the labels; the placeholder reads dimmer still.
                color: tile.tileIsDesktop ? root.fg
                     : tile.tileText === "" ? root.fgDim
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
                        chargeLimit.set(!chargeLimit.limitOn)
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
        opacity: workspace.wsVisible ? 1 : 0
        visible: opacity > 0
        z: 1

        // Fade direction follows the state that triggered it: appearing uses the
        // short reveal, disappearing the longer fade, so leaving the workspace
        // never snaps the numerals away.
        Behavior on opacity {
            NumberAnimation {
                duration: workspace.wsVisible ? root.wsRevealMs : root.wsFadeMs
            }
        }

        Repeater {
            model: root.maxWorkspaces

            delegate: Item {
                id: slot
                required property int index

                readonly property int wsId: index + 1
                readonly property int pos: wsId - workspace.startId
                readonly property bool inWindow: pos >= 0 && pos < root.wsCount
                readonly property bool active: workspace.focusedId === wsId
                readonly property bool busy: workspace.occupied.has(wsId)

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
