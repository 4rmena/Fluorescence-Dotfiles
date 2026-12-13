// Now-playing card for the lock screen. Click the album art to morph
// between the large layout and the compact one.

import QtQuick
import QtQuick.Effects
import Quickshell.Services.Mpris

Item {
    id: card
    property color fg: "white"

    // Every white in this card is `fg` at some opacity, so the card follows the
    // surface's palette instead of hardcoding white. Written as a helper because
    // Qt.rgba needs components, not a colour.
    function alpha(a) { return Qt.rgba(card.fg.r, card.fg.g, card.fg.b, a) }

    // Type scale. Named roles rather than scattered literals, but kept local:
    // the lock is its own Quickshell config root and cannot reach
    // services/Look.qml (see the note in LockSurface.qml).
    property int titleSize:    17
    property int artistSize:   14
    property int timeSize:     11
    // The controls use one family for all four glyphs. Without it, ⏮/⏭ and ▶/⏸
    // resolve through font fallback to different faces, which measured as three
    // different weights and heights in one row (24x16, 23x21, 24x16 on screen).
    property int controlsSize: 20
    property string controlsFamily: "Font Awesome 7 Free Solid"

    property bool expanded: false          // start compact; click the art to toggle
    property real p: expanded ? 1 : 0     // morph progress, 0 = compact, 1 = expanded
    Behavior on p { NumberAnimation { duration: 380; easing.type: Easing.OutCubic } }

    function lerp(a, b) { return a + (b - a) * p; }

    // Prefer a playing player, else any that has a track.
    readonly property var player: {
        const list = Mpris.players.values ?? [];
        return list.find(p => p.isPlaying) ?? list.find(p => p.trackTitle) ?? null;
    }
    readonly property real ratio:
        player && player.length > 0 ? Math.min(1, player.position / player.length) : 0

    // Clamped, and only meaningful for a finite track. Streams report length 0,
    // and a finished track leaves 0 too; both used to render "-0:00" because the
    // "-" was concatenated unconditionally.
    readonly property bool hasDuration: player !== null && player.length > 0
    readonly property real remaining:
        hasDuration ? Math.max(0, player.length - player.position) : 0
    readonly property string remainingText:
        !hasDuration ? ""
                     : (remaining >= 1 ? "-" + fmt(remaining) : fmt(0))

    function fmt(s) {
        s = Math.max(0, Math.floor(s));
        return Math.floor(s / 60) + ":" + String(s % 60).padStart(2, "0");
    }

    // layout numbers
    readonly property real artMax:    400
    readonly property real artSize:   lerp(72, artMax)
    readonly property real artRadius: 1
    readonly property real infoH:     titleText.height + 2 + artistText.height
    readonly property real barY:      lerp(72 + 14, artMax + 14 + infoH + 16)

    // Vertical placement, read by the caller's anchors.verticalCenterOffset.
    //
    // The card is anchored centre, so a short card puts its text far higher on
    // screen than the tall one does. Moving the whole card down by this much
    // while it is compact keeps the title, artist and bar on the rows they
    // occupy when expanded, without changing the layout inside the card.
    //
    // The value is the expanded art's half-height plus the 7 px difference in
    // padding: the compact text is centred on the small art, the expanded text
    // sits just below the big one, and none of the other terms survive the
    // subtraction. It is derived rather than hardcoded so it follows artMax.
    property real yOffsetExpanded: 75
    readonly property real yOffset: lerp(yOffsetExpanded + artMax / 2 + 7,
                                         yOffsetExpanded)

    visible: player !== null
    width: 400
    height: barY + 28 + 44

    // album art, rounded; click toggles the layout
    Item {
        id: art
        width: card.artSize; height: card.artSize

        // Shown only when the player supplied no artwork.
        Rectangle { anchors.fill: parent; radius: card.artRadius; color: card.alpha(0.06) }

        Rectangle { id: artMask; anchors.fill: parent; radius: card.artRadius; visible: false; layer.enabled: true }
        Image {
            anchors.fill: parent
            source: card.player ? card.player.trackArtUrl : ""
            fillMode: Image.PreserveAspectCrop
            // Decode at the size the art can ever be drawn. Covers are often
            // full-resolution; without this a 3000px cover becomes a 36MB
            // texture behind a 400px card. artMax, not artSize: artSize animates
            // during the morph and would re-decode every frame.
            sourceSize: Qt.size(card.artMax, card.artMax)
            layer.enabled: true
            layer.effect: MultiEffect { maskEnabled: true; maskSource: artMask }
        }
        MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onClicked: card.expanded = !card.expanded
        }
    }

    // title: left of the art when compact, centered under it when expanded
    Text {
        id: titleText
        readonly property real avail: card.lerp(card.width - 86, card.width)
        width: Math.min(implicitWidth, avail)
        x: card.lerp(86, (card.width - width) / 2)
        y: card.lerp((72 - card.infoH) / 2, card.artMax + 14)
        elide: Text.ElideRight
        text: card.player ? card.player.trackTitle : ""
        color: card.fg
        font { family: "Inter"; pixelSize: card.titleSize; weight: Font.DemiBold }
    }
    Text {
        id: artistText
        readonly property real avail: card.lerp(card.width - 86, card.width)
        width: Math.min(implicitWidth, avail)
        x: card.lerp(86, (card.width - width) / 2)
        y: titleText.y + titleText.height + 2
        elide: Text.ElideRight
        text: card.player ? card.player.trackArtist : ""
        color: card.alpha(0.6)
        font { family: "Inter"; pixelSize: card.artistSize }
    }

    // elapsed | progress bar | remaining
    Item {
        y: card.barY
        width: parent.width; height: 14

        Text {
            id: tLeft
            anchors { left: parent.left; verticalCenter: parent.verticalCenter }
            text: card.player ? card.fmt(card.player.position) : ""
            color: card.alpha(0.55); font { family: "Inter"; pixelSize: card.timeSize }
        }
        Text {
            id: tRight
            anchors { right: parent.right; verticalCenter: parent.verticalCenter }
            text: card.remainingText
            color: card.alpha(0.55); font { family: "Inter"; pixelSize: card.timeSize }
        }
        Item {
            anchors {
                left: tLeft.right; leftMargin: 12
                right: tRight.left; rightMargin: 12
                verticalCenter: parent.verticalCenter
            }
            height: 12
            Rectangle { y: 4; width: parent.width; height: 4; radius: 2; color: card.alpha(0.25) }
            Rectangle { y: 4; width: parent.width * card.ratio; height: 4; radius: 2; color: card.fg }
            MouseArea {
                anchors.fill: parent
                enabled: card.player && card.player.canSeek && card.player.length > 0
                onClicked: m => card.player.position = (m.x / width) * card.player.length
            }
        }
    }

    // controls
    Item {
        y: card.barY + 28
        width: parent.width; height: 44
        Row {
            anchors.centerIn: parent
            spacing: 48
            Repeater {
                model: [
                    { g: "⏮", act: () => card.player.previous(),       ok: card.player && card.player.canGoPrevious },
                    { g: card.player && card.player.isPlaying ? "⏸" : "▶",
                                  act: () => card.player.togglePlaying(), ok: card.player && card.player.canTogglePlaying },
                    { g: "⏭", act: () => card.player.next(),           ok: card.player && card.player.canGoNext }
                ]
                delegate: Text {
                    text: modelData.g
                    color: card.fg
                    opacity: modelData.ok ? 1 : 0.35
                    font {
                        family: card.controlsFamily
                        pixelSize: card.controlsSize
                    }
                    MouseArea { anchors.fill: parent; anchors.margins: -10; enabled: modelData.ok; onClicked: modelData.act() }
                }
            }
        }
    }
}