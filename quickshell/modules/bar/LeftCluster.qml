import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Hyprland
import "../../services"

// Left cluster: logo, the enabled special-workspace labels, and the focused
// window tile. Split out of Bar.qml; everything it needs is injected, so the
// bar keeps ownership of the knobs and the tile model.
//
// One Row: logo, then the specials block, then the tile. Margins live on the
// parent layout, not here, so RowLayout only has to place this cluster and the
// right one and cannot round the inner items independently.
Row {
    id: root

    property color  fg:      "#ffffff"
    property color  fgDim:   "#707070"
    property string fontFamily: "Archivo"
    property int    fontSize:   16
    property int    fontWeight: 500

    property int itemGap:      25
    property int yLogo:        -3
    property int yWorkspaces:  -1
    property int wsLabelSize:  17
    property int wsSlotH:      22
    property int specialGap:   20

    property string logoGlyph: ""
    property string specialToggleModule: ""
    property var    specials: []

    property int    winTileW: 260
    property string winTileText: ""
    property bool   winTileIsDesktop: false

    // Fill the bar's height so "centre" means the bar's centre. A Row only
    // sizes to its tallest child (27px here), and centring that lands on a
    // half pixel and rounds the whole cluster 1px low.
    Layout.fillHeight: true
    Layout.alignment: Qt.AlignVCenter
    spacing: root.itemGap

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
                // Height + vertical centring keep the ink position tied to the
                // slot rather than to the font's line spacing, which is what
                // made the labels move when the family changed.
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

    // focused window, as a fixed-width elided tile so a long name can never
    // move the special labels or the gap to them.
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
             :                           root.fg
    }
}
