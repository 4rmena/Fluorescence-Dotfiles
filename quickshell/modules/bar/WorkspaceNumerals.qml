import QtQuick
import "../../services"

// The centre workspace numerals, shown only just after a switch.
//
// A sibling of the bar's RowLayout, anchored to the bar's centre, so it never
// participates in left/right layout and cannot shift anything when it appears
// or when the window slides. Split out of Bar.qml; the reveal state comes from
// WorkspaceState as plain inputs.
Item {
    id: root

    property bool wsVisible: false
    property int  wsRevealMs: 150
    property int  wsFadeMs:   150

    property int wsSlotW: 36
    property int wsSlotH: 22

    required property int maxWorkspaces
    required property int wsCount

    property int startId:   1
    property int focusedId: 1
    property var occupied: new Set()

    property int yWorkspaces: -1

    property color  fg:    "#ffffff"
    property color  fgMid: "#b5b5b5"
    property color  fgDim: "#707070"
    property string fontFamily: "Archivo"
    property int    fontSize: Look.barText
    property int    fontWeight: 500

    anchors.centerIn: parent
    anchors.verticalCenterOffset: root.yWorkspaces
    width: root.wsSlotW * root.wsCount
    height: root.wsSlotH
    clip: true
    opacity: root.wsVisible ? 1 : 0
    visible: opacity > 0
    z: 1

    component Glyph: Text {
        color: root.fg
        font.family: root.fontFamily
        font.pixelSize: root.fontSize
        font.weight: root.fontWeight
    }

    function roman(n) {
        const map = [[10, "X"], [9, "IX"], [5, "V"], [4, "IV"], [1, "I"]]
        let s = ""
        for (const [v, r] of map)
            while (n >= v) { s += r; n -= v }
        return s
    }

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
                font.family: "Noto Sans"     // intentional: roman numerals
                // Same size and weight as the clock and date, so the bar has one
                // type voice. Emphasis comes from colour only; there is no
                // weight bump on the focused slot.
                color: slot.active ? root.fg
                     : slot.busy   ? root.fgMid
                     :               root.fgDim
            }
        }
    }
}
