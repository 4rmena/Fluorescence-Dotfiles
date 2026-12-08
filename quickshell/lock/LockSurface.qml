import QtQuick
import Quickshell
import Quickshell.Services.Pam
import QtQuick.Effects

// Lock surface: the wallpaper undimmed, a status strip that matches the bar, a
// glass clock with the date above it, and the password field at the bottom.
//
// Everything the strip shows comes from ../StatusCluster.qml — the same file the
// bar uses — so charge state, the hold glyph and the wifi strength ladder cannot
// drift between the locked and unlocked desktop.
Rectangle {
    id: root

    required property LockContext context

    // Supplied by the caller: the session-lock wrapper reads it once at start,
    // the preview harness hardcodes it. Kept as an input so this file never
    // grows a state-file dependency of its own.
    property string wallpaper: ""

    // Charge-limit flag. Read-only input: the lock must never run sudo, so the
    // bar owns the sysfs plumbing and passes the answer in. False simply means
    // "show charging/percentage only", never a wrong state.
    property bool limitOn: false

    // ---- bar look, so the strip reads as the same bar ----
    readonly property string fontFamily: "Archivo"
    readonly property int    fontSize:   16
    readonly property int    fontWeight: 500
    readonly property color  fg:    "#ffffff"
    readonly property color  fgMid: "#b5b5b5"
    readonly property color  fgDim: "#707070"

    readonly property int barHeight:  42
    readonly property int edgeMargin: 25
    readonly property int itemGap:    25
    readonly property int yDefault:   -1
    readonly property int yLogo:      -3

    readonly property string logoGlyph: "\uf385"   // cachyOS, same as the bar

    // ---- the clock's glass material ----
    // Knobs for shaders/glass.frag. `band` is the one that matters: it is the
    // width of the refracting rim, and it has to stay under roughly a quarter
    // of the digit stroke (about 45 px at clockSize 400, Bold). Wider than that
    // and no flat interior is left, so the glyph stops reading as glass and
    // starts reading as a blurred fill.
    readonly property bool glassEnabled:    true
    readonly property int  clockSize:       400
    readonly property int  glassPad:        12      // room around the glyph to sample
    readonly property real glassBand:       8
    readonly property real glassRefract:    12
    readonly property real glassDispersion: 0.06
    readonly property real glassRim:        0.85
    readonly property real glassTint:       0.05

    // Both glass textures are live:false so a lock left on screen for hours is
    // not re-rendering them every frame. Everything that changes their content
    // has to ask for a redraw by hand: the wallpaper arriving, and the clock's
    // text changing once a minute.
    function refreshGlass() {
        // The wallpaper's status can arrive while the textures below are still
        // being built; a throw here would leave the clock blank on a lock
        // screen, so bail out quietly and let Component.onCompleted catch it.
        if (!glassBackdropTex || !glassMaskTex || !glassBandTex) return
        glassBackdropTex.scheduleUpdate()
        glassMaskTex.scheduleUpdate()
        glassBandTex.scheduleUpdate()
    }

    Component.onCompleted: refreshGlass()

    color: "black"

    // ---- wallpaper ----
    // sourceSize asks Qt to hand us a screen-sized texture instead of the full
    // 5376x3072. It is a request, not a guarantee: for a PNG the decoder still
    // has to inflate the whole image before it can scale, so this saves GPU
    // memory and sampling cost, not the decode itself. Kept because the memory
    // saving is real and the cost is one frame at lock time.
    // "file://" + path is a URL, not a filename: # and ? start a fragment and a
    // query, and a literal % starts a percent-escape. All three make the image
    // fail to load SILENTLY (measured: # and ? both give a black surface with
    // only a WARN scene line). Percent must be escaped FIRST, otherwise the
    // %23 we just inserted would be escaped again into %2523.
    // Qt.resolvedUrl and encodeURI do not help — both leave these characters
    // untouched (measured). Space, parens, & and + are already safe.
    readonly property string wallpaperUrl: root.wallpaper === "" ? "" :
        "file://" + root.wallpaper
            .replace(/%/g, "%25")
            .replace(/#/g, "%23")
            .replace(/\?/g, "%3F")

    Image {
        id: wallpaperImage
        anchors.fill: parent
        source: root.wallpaperUrl
        fillMode: Image.PreserveAspectCrop
        asynchronous: true
        cache: false
        sourceSize: Qt.size(root.width, root.height)
        smooth: true
        onStatusChanged: root.refreshGlass()
    }

    // Blurred copy of the same wallpaper: what the glass refracts. Blurring a
    // display-sized texture rather than the 5376x3072 source keeps it cheap.
    MultiEffect {
        id: wallpaperBlur
        anchors.fill: parent
        source: wallpaperImage
        blurEnabled: true
        blur: 0.75
        blurMax: 64
        visible: false
    }

    ShaderEffectSource {
        id: glassBackdropTex
        sourceItem: wallpaperBlur
        live: false             // captured once, not every frame
        smooth: true
    }

    // ---- top strip: logo left, shared status items right ----
    Item {
        id: strip
        anchors { top: parent.top; left: parent.left; right: parent.right }
        height: root.barHeight

        Text {
            id: logo
            anchors {
                left: parent.left; leftMargin: root.edgeMargin
                verticalCenter: parent.verticalCenter
                verticalCenterOffset: root.yLogo
            }
            text: root.logoGlyph
            color: root.fg
            font { family: "Noto Sans Mono"; pixelSize: 24 }
        }

        StatusCluster {
            anchors {
                right: parent.right; rightMargin: root.edgeMargin
                verticalCenter: parent.verticalCenter
            }

            fg:         root.fg
            fgMid:      root.fgMid
            fgDim:      root.fgDim
            gap:        root.itemGap
            yDefault:   root.yDefault
            fontFamily: root.fontFamily
            fontWeight: root.fontWeight
            limitOn:    root.limitOn

            // interactive stays false: a lock screen must not toggle radios.
        }
    }

    // ---- date above the clock ----
    Column {
        id: clockBlock
        anchors {
            horizontalCenter: parent.horizontalCenter
            verticalCenter: parent.verticalCenter
            verticalCenterOffset: -root.height * 0.06
        }
        spacing: 6

        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            text: Qt.formatDateTime(clock.date, "dddd, d MMMM yyyy").toUpperCase()
            color: root.fgMid
            font {
                family: root.fontFamily
                pixelSize: 20
                weight: root.fontWeight
                letterSpacing: 6
            }
        }

        // ---- the clock, as glass ----
        // Not white paint: shaders/glass.frag refracts the wallpaper through
        // the glyphs and catches a highlight on the rim, the way the Hyprland
        // glass plugins treat a panel. The Text below is only a mask — it is
        // rendered offscreen and never shown. An OpacityMask would instead give
        // an evenly frosted fill with no edge, which reads as a smudge.
        Item {
            id: clockGlass
            anchors.horizontalCenter: parent.horizontalCenter
            implicitWidth:  root.glassEnabled ? glassMask.implicitWidth  + 2 * root.glassPad
                                              : plainClock.implicitWidth
            implicitHeight: root.glassEnabled ? glassMask.implicitHeight + 2 * root.glassPad
                                              : plainClock.implicitHeight

            // Fallback. A missing or stale .qsb draws nothing at all, and an
            // invisible clock is a worse failure than a plain white one.
            Text {
                id: plainClock
                anchors.centerIn: parent
                visible: !root.glassEnabled
                text: Qt.formatDateTime(clock.date, "HH:mm")
                color: root.fg
                font { family: root.fontFamily; pixelSize: root.clockSize; weight: Font.Bold }
            }

            // Mask source: the glyphs at full opacity, hidden from the screen by
            // hideSource below and used only as a texture.
            Item {
                id: glassMaskSource
                anchors.fill: parent

                Text {
                    id: glassMask
                    anchors.centerIn: parent
                    text: Qt.formatDateTime(clock.date, "HH:mm")
                    color: "#ffffff"
                    horizontalAlignment: Text.AlignHCenter
                    font { family: root.fontFamily; pixelSize: root.clockSize; weight: Font.Bold }
                    onTextChanged: root.refreshGlass()
                }
            }

            // A wide blur of the same glyph. Its value is 0.5 exactly on the
            // contour, which is the smooth field the shader uses as a distance
            // proxy; sampling the sharp mask instead leaves the rim mottled.
            MultiEffect {
                id: glassBandSource
                anchors.fill: glassMaskSource
                source: glassMaskSource
                blurEnabled: true
                blur: 0.5
                blurMax: 32
                visible: false
            }

            ShaderEffectSource {
                id: glassMaskTex
                sourceItem: glassMaskSource
                hideSource: true
                live: false
            }
            ShaderEffectSource {
                id: glassBandTex
                sourceItem: glassBandSource
                hideSource: true
                live: false
            }

            ShaderEffect {
                anchors.fill: parent
                visible: root.glassEnabled
                fragmentShader: "shaders/glass.frag.qsb"

                property var maskSource: glassMaskTex
                property var bandSource: glassBandTex
                property var bgSource:   glassBackdropTex

                property vector2d size:       Qt.vector2d(width, height)
                property vector2d screenSize: Qt.vector2d(root.width, root.height)
                // Where this item sits in the backdrop, so the shader samples
                // the wallpaper under the glyph rather than the top-left
                // corner. Written as arithmetic on x/y on purpose: mapToItem()
                // is not a reactive dependency, so binding through it left
                // origin at (0,0) and the glass showed the wrong part of the
                // wallpaper (measured: offset by exactly the clock's corner).
                property vector2d origin: Qt.vector2d(clockBlock.x + clockGlass.x,
                                                     clockBlock.y + clockGlass.y)

                property real band:       root.glassBand
                property real refract:    root.glassRefract
                property real dispersion: root.glassDispersion
                property real rim:        root.glassRim
                property real tint:       root.glassTint
                property real damp:       1.0     // no scrim over the wallpaper
                property vector2d lightDir: Qt.vector2d(-0.55, -0.84)
            }
        }
    }

    // ---- password at the bottom ----
    Column {
        anchors {
            bottom: parent.bottom; bottomMargin: 72
            horizontalCenter: parent.horizontalCenter
        }
        spacing: 12

        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            // Only the state that matters right now; an always-visible label
            // would compete with the clock for attention.
            text: root.context.showFailure
                  ? "INCORRECT PASSWORD"
                  : (root.context.unlockInProgress ? "CHECKING…" : "")
            color: root.fg
            font {
                family: root.fontFamily
                pixelSize: 13
                weight: root.fontWeight
                letterSpacing: 3
            }
        }

        Item {
            anchors.horizontalCenter: parent.horizontalCenter
            implicitWidth: 320
            implicitHeight: 40

            TextInput {
                id: pw
                anchors.fill: parent
                focus: true
                enabled: !root.context.unlockInProgress
                echoMode: TextInput.Password
                passwordCharacter: "•"
                horizontalAlignment: TextInput.AlignHCenter
                verticalAlignment: TextInput.AlignVCenter
                color: root.fg
                font { family: root.fontFamily; pixelSize: 22 }
                onTextChanged: root.context.currentText = text
                onAccepted: root.context.tryUnlock()

                // The context is the source of truth: if anything else clears or
                // restores the buffer, the field follows instead of drifting.
                Connections {
                    target: root.context
                    function onCurrentTextChanged() {
                        if (pw.text !== root.context.currentText)
                            pw.text = root.context.currentText
                    }
                }

                Component.onCompleted: forceActiveFocus()
            }

            Text {
                anchors.centerIn: parent
                visible: pw.text.length === 0
                text: "PASSWORD"
                color: root.fgDim
                font {
                    family: root.fontFamily
                    pixelSize: 14
                    weight: root.fontWeight
                    letterSpacing: 4
                }
            }

            Rectangle {
                anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
                height: 1
                color: pw.activeFocus ? root.fg : root.fgDim
            }
        }
    }

    SystemClock { id: clock; precision: SystemClock.Minutes }
}
