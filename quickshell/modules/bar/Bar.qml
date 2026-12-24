import Quickshell
import Quickshell.Wayland
import QtQuick
import QtQuick.Layouts
import "../../services"

// The bar: one RowLayout fills it, margins on the layout, and a fillWidth spacer
// between the clusters, so a group moves by moving one block. The workspace
// numerals are a sibling anchored to the centre. History: docs/BAR-CHANGES.md.

PanelWindow {
    id: root

    // =====================================================================
    //  CONFIG — the knobs worth touching
    // =====================================================================

    // ---- look ----
    // The sizes themselves live in services/Look.qml; this is the one knob the
    // bar still owns, and everything in the strip reads it.
    readonly property string fontFamily: "Archivo"
    readonly property int    fontSize:   Look.barText
    readonly property int    fontWeight: 500
    // Three rungs, one definition: services/Colors.qml. The lock reads the same
    // file through lock/shared/.
    readonly property color  fg:    Colors.fg      // active / on
    readonly property color  fgMid: Colors.fgMid   // occupied / idle
    readonly property color  fgDim: Colors.fgDim   // off / empty

    // ---- layout ----
    readonly property int barHeight:  38
    readonly property int edgeMargin: 25        // clock distance from right edge
    readonly property int itemGap:    ShellSettings.barItemGap
    readonly property int wsCount:    3

    // vertical nudges (px) so glyphs line up optically. Applied as one offset
    // relative to the logo, so the whole row keeps its rhythm.
    readonly property int yDefault:    3
    readonly property int yLogo:       1
    readonly property int yWorkspaces: 3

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

    // Text style shared by the special-workspace labels and the window tile.
    // Size, family and weight are the bar's own, so they read exactly like the
    // clock and date; there is no separate label size any more.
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
    readonly property string logoGlyph:   "\uf303"   // cachyOS
    readonly property string shieldGlyph: "\uf132"   // fa-shield

    // =====================================================================
    //  WINDOW
    // =====================================================================
    anchors { top: true; left: true; right: true }
    implicitHeight: barHeight
    color: "transparent"

    // =====================================================================
    //  STATE
    // =====================================================================

    // Battery, wifi and bluetooth state live in the right cluster's
    // StatusCluster so the lock can read the same values. The bar keeps only
    // what is bar-specific: the charge-limit flag (the lock must never run
    // sudo) and the sysfs reload it triggers.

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
        LeftCluster {
            fg:            root.fg
            fgDim:         root.fgDim
            fontFamily:    root.fontFamily
            fontSize:      root.fontSize
            fontWeight:    root.fontWeight

            itemGap:       root.itemGap
            yLogo:         root.yLogo
            yWorkspaces:   root.yWorkspaces
            wsSlotH:       root.wsSlotH
            specialGap:    root.specialGap

            logoGlyph:     root.logoGlyph
            specialToggleModule: root.specialToggleModule
            specials:      root.specials

            winTileW:      root.winTileW
            winTileText:   tile.tileText
        }

        // ---- spacer: pushes the right cluster to the far edge ----
        Item { Layout.fillWidth: true }

        // ---- right cluster ----
        RightCluster {
            id: rightCluster
            fg:       root.fg
            fgMid:    root.fgMid
            fgDim:    root.fgDim
            fontFamily: root.fontFamily
            fontSize: root.fontSize
            fontWeight: root.fontWeight

            itemGap:  root.itemGap
            yDefault: root.yDefault

            shieldGlyph: root.shieldGlyph
            limitOn:  root.limitOn
            caffeine: root.caffeine

            onChargeLimitClicked: chargeLimit.set(!chargeLimit.limitOn)
            onCaffeineClicked:    AppState.toggleCaffeine()
            onPluggedInChanged:   chargeLimit.reload()
        }
    }

    // ---- centre: numeral workspaces, shown only just after a switch ----
    WorkspaceNumerals {
        wsVisible: workspace.wsVisible
        wsRevealMs: root.wsRevealMs
        wsFadeMs:   root.wsFadeMs

        wsSlotW:   root.wsSlotW
        wsSlotH:   root.wsSlotH
        wsCount:   root.wsCount
        maxWorkspaces: root.maxWorkspaces

        startId:   workspace.startId
        focusedId: workspace.focusedId
        occupied:  workspace.occupied

        yWorkspaces: root.yWorkspaces
        fg:       root.fg
        fgMid:    root.fgMid
        fgDim:    root.fgDim
        fontFamily: root.fontFamily
        fontSize:   root.fontSize
        fontWeight: root.fontWeight
    }
}
