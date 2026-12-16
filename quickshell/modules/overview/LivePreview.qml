import QtQuick
import Quickshell.Wayland

// Live content for a single window, fitted into whatever rect it is given.
//
// The capture source must be the Wayland toplevel (Hyprland.toplevels[n]
// .wayland), not Hyprland's own toplevel object: the latter is rejected with
// "Capture source set to non captureable object" and paints black. Windows on
// hidden workspaces and on special workspaces capture correctly, which is the
// point of having this at all.
//
// Toplevels always capture at their native size and ScreencopyView stretches
// that texture to fill its item, so the view is sized to the source's aspect
// and centred; the rect it sits in clips, which letterboxes rather than
// squeezing a maximised window.
//
// **Downscaling goes through a mipmapped layer.** A ScreencopyView draws its
// capture with a single bilinear tap (`QSGTexture::Linear` in
// quickshell's view.cpp, and a dmabuf texture cannot take mipmaps of its own),
// so a capture drawn smaller than itself is point-sampled and text turns to
// jaggies. The centre tile is close to 1:1 now (a 1880 px window at 1436 px),
// but the strip draws the same capture at about a ninth of its width, and a
// floating window can be small. Rendering the capture into an offscreen layer
// at whole multiples of the drawn rect and letting the scene graph minify *that*
// makes
// the GPU average instead: `layer.mipmap` gives the layer a mip chain, and one
// mip step down is an exact 2x2 box average. `layer.smooth` must be set too -
// it defaults to false, which is nearest filtering.
//
// The layer is rendered at the capture's native size, capped at 4x the drawn
// rect.
// A layer is a real texture: above 4x the extra texels only cost memory and
// bandwidth, and below 1x the layer would upscale with nothing to gain. Why the
// cap is what it is, and why live and static share it, is measured under
// `detail` below.
//
// `live: false` stops the capture after the first frame and measures 0% CPU, so
// a preview that is not the selected one costs nothing to keep on screen.
// Frames arrive when the view is created, so the previews are destroyed and
// rebuilt each time the overview opens (see Overview.qml) rather than kept
// alive while hidden.
// `fit` picks how the capture meets its rect: "contain" letterboxes (right for
// the normal previews, whose rects are the windows' own aspect), "cover" fills
// and crops (right for the short special row, where letterboxing would leave a
// narrow strip and two dead bars).
Item {
    id: root

    property var source: null
    property bool live: false
    property string fit: "contain"
    // A capture is the window's own surface, which is always fully opaque, while
    // Hyprland draws every window at 70% over the wallpaper (the rule in
    // hypr/modules/rules.lua). Without this the overview would show a solid
    // window where the desktop shows a translucent one. The caller supplies the
    // window opacity so one value covers the tiles, the strip and the flight.
    property real contentOpacity: 1
    // The morph ghosts need the first frame to appear on the exact frame it
    // arrives, not a 140 ms fade later: at the start of a flight the ghost sits
    // on top of the real window, so a fade would read as a flicker.
    property bool fadeIn: true

    // Set by the compositor once a frame has actually arrived. Until then the
    // caller's placeholder shows through, which is also what happens if a
    // window cannot be captured at all.
    property bool hasFrame: false

    // True once the first frame has been drawn into the offscreen layer. The
    // layer must not be cached before that: a static preview whose capture
    // stops after its first frame goes blank if `layer.live` drops in the same
    // frame the frame arrives, because the cached texture is the empty layer
    // and nothing repaints it afterwards. So the layer stays live until the
    // frame has been on screen for one fade, then it is cached.
    property bool painted: false

    readonly property real sourceAspect:
        view.sourceSize && view.sourceSize.height > 0
            ? view.sourceSize.width / view.sourceSize.height
            : 16 / 9
    readonly property real fitWidth: root.fit === "cover"
        ? Math.max(width, height * sourceAspect)
        : Math.min(width, Math.max(1, height * sourceAspect))
    readonly property real fitHeight: fitWidth / sourceAspect

    // How many capture pixels per drawn pixel the layer is rendered at, capped.
    // Above 4 the extra texels only cost memory and bandwidth; below 1 the
    // layer would have to upscale and there is nothing to gain.
    //
    // Live and static share the cap because measuring found no difference in
    // cost: 2x (4.5 MB a layer) and the capture's full 1880x1012 (7.6 MB) both
    // cost 16-17% of a core with four live previews on screen, while 4x is
    // visibly crisper. The per-frame work is the offscreen pass, not the
    // pixels; the bandwidth is not the limit here.
    readonly property real detail: {
        if (!(root.sourceAspect > 0) || !(root.fitWidth > 1))
            return 1
        const native = view.sourceSize && view.sourceSize.width > 0
            ? view.sourceSize.width / root.fitWidth
            : 2
        return Math.max(1, Math.min(native, 4))
    }

    clip: true

    onSourceChanged: {
        hasFrame = false
        painted = false
    }

    // The settle timer, not the frame signal, is what stops the layer being
    // live: `hasFrame` arrives on the frame the capture lands, which is a frame
    // *before* that capture has been drawn into the layer.
    Timer {
        id: settle

        interval: root.fadeIn ? 200 : 40
        running: root.hasFrame && !root.live
        onTriggered: root.painted = true
    }

    // The capture, drawn at its layer resolution and scaled down to the cell by
    // the transform on this item. The scale is what the mip chain answers.
    Item {
        id: plate

        anchors.centerIn: parent
        width: Math.max(1, Math.round(root.fitWidth * root.detail))
        height: Math.max(1, Math.round(root.fitHeight * root.detail))
        transformOrigin: Item.Center
        scale: width > 0 ? root.fitWidth / width : 1
        opacity: root.contentOpacity

        layer.enabled: true
        layer.smooth: true
        layer.mipmap: true
        // A cached layer is the whole point of this for a static preview; it
        // stays live until the first frame has actually been painted (see
        // `painted`), or it caches the empty state and the preview stays blank.
        layer.live: root.live || !root.hasFrame || !root.painted

        ScreencopyView {
            id: view

            anchors.fill: parent
            opacity: root.hasFrame ? 1 : 0

            captureSource: root.source
            live: root.live
            paintCursor: false

            Behavior on opacity {
                NumberAnimation {
                    // `fadeIn` was declared but never read here, so every
                    // preview ramped its first frame in over 140 ms. On a ghost
                    // that is wrong twice: it sits on top of the identical real
                    // window at the start of a flight, so the ramp reads as the
                    // copy being translucent exactly when it should be
                    // indistinguishable from what it covers.
                    duration: root.fadeIn ? 140 : 0
                    easing.type: Easing.OutCubic
                }
            }

            onHasContentChanged: {
                if (hasContent)
                    root.hasFrame = true
            }
        }
    }
}
