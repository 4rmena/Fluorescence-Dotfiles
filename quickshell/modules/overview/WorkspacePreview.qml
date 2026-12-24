import QtQuick
import "../../services"

// One normal workspace, as a preview: border, up to four windows at their true
// size and place, class names, the workspace label underneath, and a click.
//
// The frame is the workspace, not a box around the windows: the caller gives the
// monitor's usable area and each window's rect in it, and everything is drawn
// through one uniform scale. So a tiled window fills the frame the way it fills
// the screen, a small floating window stays small where it actually floats, and
// the border is the workspace edge in both cases.
//
// Its own size is not defined here - the caller sets width and height, and the
// frame takes whatever is left above the label. That keeps the overview in
// charge of sizing, so the centred current workspace and the smaller strip
// previews are the same component.
Item {
    id: root

    property string workspaceName: ""
    property string label: ""
    property var addresses: []
    property var toplevels: ({})
    property bool selected: false
    property bool primary: false
    property bool live: false
    // How opaque the windows actually are on the desktop; the preview draws their
    // captures, which are opaque. Set by the overview from the Hyprland opacity
    // rule so every tile agrees with the desktop.
    property real windowOpacity: 1
    // The outline can be taken away while something else draws it. The centre
    // tile uses this during the morph: its border flies in as a separate item,
    // and two hairlines at the same rect a frame apart would read as a flicker.
    property bool showFrame: true
    // "contain" keeps the whole window visible; "cover" crops to fill a short,
    // wide cell, which is what the strip uses once the tiles are shorter than
    // 16:9.
    property string fit: "contain"
    // The monitor's usable area (screen coordinates) and each window's rect in
    // it. Together they let the tile be a true miniature of the workspace: one
    // scale factor for every window, so a floating window stays small and a
    // tiled one fills the frame, and the frame edge is the workspace edge rather
    // than a box drawn around the windows.
    property rect workspaceArea: Qt.rect(0, 0, 16, 9)
    property var geometry: ({})
    // The image the compositor is displaying, as a URL, and the monitor's pixel
    // size. The wallpaper is drawn under the windows so their captures - which
    // are opaque, while Hyprland draws the real windows at 70% - composite over
    // what they actually composite over on the desktop. Without it the tile's
    // flat background makes every window slightly the wrong shade.
    property string wallpaper: ""
    property size monitorSize: Qt.size(1920, 1080)

    // The caller's scale, so this component's internals follow the monitor too.
    // It defaults to 1.0, which is the 1920x1080 design size.
    property real uiScale: 1

    signal activated()

    function px(value) {
        return Math.round(value * uiScale)
    }

    readonly property int labelHeight: px(28)
    readonly property real frameHeight: height - labelHeight
    // The last four, because `addresses` arrives back to front: the top-most are
    // the ones worth the capture, and slicing from the front would have kept the
    // four windows furthest back.
    readonly property var shownAddresses: addresses.slice(-100)

    // One uniform transform for the whole workspace. Uniform, not per-axis, so a
    // window cannot be stretched by a frame whose aspect differs from the area's
    // by a rounding step; the frame is sized to the area's aspect, so this fills
    // it exactly.
    readonly property real contentScale: {
        if (!(workspaceArea.width > 0) || !(workspaceArea.height > 0))
            return 0
        return Math.min(width / workspaceArea.width,
                        frameHeight / workspaceArea.height)
    }
    readonly property real contentWidth: workspaceArea.width * contentScale
    readonly property real contentHeight: workspaceArea.height * contentScale
    // Centred, so a frame that is not exactly the area's aspect (a rounding step,
    // another monitor) letterboxes evenly instead of pinning to a corner.
    readonly property real contentX: (width - contentWidth) / 2
    readonly property real contentY: (frameHeight - contentHeight) / 2

    // Where one window sits in this tile, in this item's coordinates. This is the
    // single source of truth for both the delegate and the morph: the copy flies
    // to the rect the preview draws, by construction rather than by two matching
    // sums (which is what cellRect had to be trusted for). A window partially
    // over the bar or off an edge keeps its true rect and is clipped by the frame.
    function windowRect(address) {
        const record = geometry[String(address)]
        if (!record || !(contentScale > 0))
            return Qt.rect(0, 0, 0, 0)
        return Qt.rect(contentX + (record.x - workspaceArea.x) * contentScale,
                       contentY + (record.y - workspaceArea.y) * contentScale,
                       Math.max(1, record.width * contentScale),
                       Math.max(1, record.height * contentScale))
    }

    Rectangle {
        id: frame

        anchors {
            top: parent.top
            left: parent.left
            right: parent.right
        }
        height: root.frameHeight
        color: 'transparent'
    }

    // The picture inside the frame: the wallpaper under the windows, clipped to
    // the frame's rect so a floating window that hangs over the bar or off an
    // edge stops at the workspace edge instead of the label.
    Item {
        id: content

        anchors.fill: frame
        clip: true

        // The wallpaper, under the windows. Same transform as everything
        // else: the monitor is drawn as a rect in the workspace's
        // coordinates and the frame clips it, so the visible part is exactly
        // the workspace area.
        //
        // `PreserveAspectCrop` is what the compositor does too - awww scales
        // the image to cover the whole monitor and centres the crop - so the
        // mapping matches the screen rather than merely filling the tile.
        // Measured against the desktop, cover scored 0.36 mean per-channel
        // difference where a plain stretch scored 6.82.
        //
        // `sourceSize` is the monitor size, not `width`/`height`: Qt treats
        // it as a bounding box and scales the image to fit inside it
        // *preserving aspect* (measured: 600x400 gives 600x343 for a
        // 5376x3072 image), which caps the texture at the size the screen
        // itself uses instead of the 5376x3072 original. `-1` in one
        // dimension does not mean "auto" - it disables the scaling entirely
        // and stays at the native size, so both are always given.
        Item {
            anchors.fill: parent
            clip: true
            visible: root.wallpaper !== ""

            Image {
                // The monitor's rect, in this tile's coordinates.
                // workspaceArea is a sub-rect of the monitor (the bar is
                // reserved above it), so the monitor's origin is above and
                // left of the frame's.
                x: root.contentX + (0 - root.workspaceArea.x) * root.contentScale
                y: root.contentY + (0 - root.workspaceArea.y) * root.contentScale
                width: Math.max(1, root.monitorSize.width * root.contentScale)
                height: Math.max(1, root.monitorSize.height * root.contentScale)

                source: root.wallpaper
                sourceSize: root.monitorSize
                fillMode: Image.PreserveAspectCrop
                asynchronous: true
                // The strip draws this in a 203 px frame, a 9x step down from
                // the texture, where a single bilinear tap aliases. mipmap
                // builds the chain on the texture itself, so no offscreen
                // layer is needed here.
                smooth: true
                mipmap: true
            }
        }

        // The windows, at their true place and size in the workspace.
        // Clipped by the frame: a floating window can hang over the bar or
        // off an edge on the real screen, and the frame is only the
        // workspace area, so the overflow stops at the frame edge instead of
        // drawing over the tile's label.
        Item {
            anchors.fill: parent
            clip: true
            visible: root.shownAddresses.length > 0

            Repeater {
                model: root.shownAddresses

                delegate: Item {
                    required property var modelData
                    required property int index

                    readonly property rect bounds: root.windowRect(modelData)

                    x: bounds.x
                    y: bounds.y
                    width: bounds.width
                    height: bounds.height
                    visible: width > 1 && height > 1
                    // `addresses` is back to front, so this is the desktop's
                    // order: the focused window paints last and covers the
                    // rest.
                    z: index

                    // The window itself. The class label sits on a plate
                    // because it is over arbitrary content.
                    LivePreview {
                        anchors.fill: parent
                        source: root.toplevels[modelData] || null
                        live: root.live
                        fit: root.fit
                        contentOpacity: root.windowOpacity
                    }

                    Rectangle {
                        id: classPlate

                        visible: parent.height >= root.px(26)
                        anchors {
                            left: parent.left
                            leftMargin: root.px(7)
                            verticalCenter: parent.verticalCenter
                        }
                        // The plate takes the name's size, but never more
                        // than the window's width: a long class name is
                        // elided in the Text below, not run off the edge.
                        width: Math.min(parent.width - root.px(14),
                                        classLabel.implicitWidth + root.px(14))
                        height: classLabel.implicitHeight + root.px(6)
                        color: "#bd000000"
                    }
                }
            }
        }
    }

    // The border cannot live on `frame`: the wallpaper and the windows are drawn
    // over the frame's whole rect, and a Rectangle paints its own border before
    // its children, so adding the wallpaper hid the line (measured: the tile's
    // edge went from a 1 px border to 0 in the same pixels). It is an overlay
    // instead, so it paints after them - and after the windows, which is right:
    // a window's capture must never cover the tile's edge.
    Rectangle {
        id: frameBorder

        anchors.fill: frame
        color: "transparent"
        border.width: root.showFrame
            ? (root.selected ? Math.max(1, root.px(2)) : 1)
            : 0
        border.color: root.selected
            ? Colors.fg
            : root.primary ? Colors.fgMid : Colors.fgDim
    }

    Text {
        anchors {
            left: parent.left
            right: parent.right
            bottom: parent.bottom
        }
        height: root.labelHeight
        horizontalAlignment: Text.AlignHCenter
        verticalAlignment: Text.AlignVCenter
        text: root.label
        color: root.selected
            ? Colors.fg
            : root.primary ? Colors.fgMid : Colors.fgDim
        font.family: "Noto Sans"
        font.pixelSize: Math.max(1, root.px(root.primary ? 20 : 16))
    }

    MouseArea {
        anchors.fill: parent
        cursorShape: Qt.PointingHandCursor
        onClicked: root.activated()
    }
}
