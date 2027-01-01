import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Services.Pam
import "shared" as Shared

// Lock surface: the wallpaper, a status strip that matches the bar, the date
// over a large clock, and the password field at the bottom.
//
// Everything the strip shows comes from ../StatusCluster.qml — the same file the
// bar uses — so charge state, the hold glyph and the wifi strength ladder cannot
// drift between the locked and unlocked desktop.
Rectangle {
    id: root

    required property LockContext context

    // Transparent when the caller says the compositor is showing the desktop
    // underneath (liveBackdrop), so this surface can fade the wallpaper in over
    // it. Black otherwise: a Rectangle with no colour paints opaque white, and
    // that is what the surface showed before the wallpaper existed — measured at
    // 5 ms as 100% pure white, a full-screen flash on every lock. When fading,
    // the caller sets the window's own colour transparent too; if this is
    // transparent and that is not, the window's white is what shows.
    color: root.liveBackdrop ? "transparent" : "#000000"

    // ---- crossfade in from the desktop ----
    // Set by the caller once, before this surface is created: the compositor is
    // drawing the desktop under the lock (misc:session_lock_xray) and the
    // wallpaper has already decoded. Both must be true for a fade to mean
    // anything — with either missing there is nothing behind this surface but
    // black, and the opaque path below is the honest rendering.
    //
    // Effect: the windows are not replaced, they are blended away. At 0 the
    // surface is a window onto the live desktop, so the first frame of the lock
    // is indistinguishable from the frame before it; by the end the wallpaper is
    // solid, exactly where the staged entrance picks up at 250 ms.
    property bool liveBackdrop: false
    property int backdropMs: 240

    // Plain 1, never a binding. The start has to write 0 and then 1 to animate,
    // and an imperative write to a bound property either breaks the binding or
    // gets overwritten by it, depending on evaluation order — measured: one run
    // logged the whole ramp, the next logged nothing and stayed opaque.
    property real backdropOpacity: 1
    property bool backdropArmed: false
    Behavior on backdropOpacity {
        enabled: root.backdropArmed
        NumberAnimation {
            duration: root.exiting ? root.exitFadeMs : root.backdropMs
            easing.type: root.exiting ? Easing.InCubic : Easing.OutCubic
        }
    }

    // Driven by presentation, not by creation and not by `entering`.
    //
    // Measured: an animation started while the surface's window is still hidden
    // runs to completion anyway — 400 ms before the window was shown, a 1200 ms
    // backdrop fade already read opacity 1.00. In production the surface is
    // created before the lock is requested and shown, so starting here would
    // hand the compositor an already-opaque wallpaper: no crossfade at all,
    // which is exactly how it looked. `presented` is wired to the surface's
    // window visibility by the caller, so the fade begins on the frame the lock
    // first paints.
    //
    // Two triggers because the two facts can arrive in either order: the window
    // can be shown before the caller settles liveBackdrop, or after. Whichever
    // comes second starts it; only a real start counts.
    property bool presented: false
    property bool backdropStarted: false

    function startBackdrop() {
        if (backdropStarted || !root.liveBackdrop || !root.presented)
            return
        backdropStarted = true
        root.backdropOpacity = 0     // arming has not happened yet: this snaps
        root.backdropArmed = true
        root.backdropOpacity = 1     // and this is the fade
    }

    // Keep it clear while the surface is created but not yet shown, so the first
    // painted frame is the desktop and not a solid wallpaper.
    Component.onCompleted: if (root.liveBackdrop) root.backdropOpacity = 0
    onPresentedChanged: startBackdrop()
    onLiveBackdropChanged: {
        if (root.liveBackdrop && !root.backdropStarted)
            root.backdropOpacity = 0
        startBackdrop()
    }

    // The lock must never be left showing a live desktop, so a surface that is
    // never told it was presented still becomes opaque. No animation: this fires
    // only when every trigger has failed, where the priority is the right final
    // image rather than the transition.
    //
    // 2000 ms, not 700: the caller has its own backstop that starts the fade
    // properly at 600 ms after engaging, and measured under load a 700 ms timer
    // fired late enough to beat a simulated secure. This is the net under the
    // net, not a timing source.
    Timer {
        interval: 2000
        repeat: false
        running: root.liveBackdrop && !root.backdropStarted
        onTriggered: {
            if (root.backdropStarted)
                return
            root.backdropStarted = true
            root.backdropOpacity = 1
        }
    }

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
    readonly property int    fontWeight: 500
    // services/Colors.qml, reached through lock/shared/ (a symlink plus a
    // one-line qmldir). The indirection is the only way across config roots;
    // see the comment in that file for the two approaches that fail.
    readonly property color  fg:    Shared.Colors.fg
    readonly property color  fgMid: Shared.Colors.fgMid
    readonly property color  fgDim: Shared.Colors.fgDim

    // ---- type ----
    // The lock cannot import services/Look.qml: Quickshell treats lock/ as its
    // own config root, so relative imports cannot climb to ../services, and a
    // local qmldir is not an option either (measured: it disables implicit type
    // resolution, and LockContext stops existing). These three therefore mirror
    // Look's bar roles, using the same formula and the same scale, so keeping
    // them in step is one number rather than three. barScale must equal
    // Look.barScale.
    readonly property real barScale: 0.95
    readonly property int stripText:    Math.round(16 * barScale)   // == Look.barText
    readonly property int stripIcon:    Math.round(18 * barScale)   // == Look.barIcon
    readonly property int stripPercent: Math.round(14 * barScale)   // == Look.barSmall

    readonly property int logoSize:     24
    readonly property int dateSize:     20
    readonly property int clockSize:    125
    readonly property int noticeSize:   13   // INCORRECT PASSWORD / CHECKING…
    readonly property int passwordSize: 20
    readonly property int placeholderSize: 12

    readonly property int barHeight:  38
    readonly property int edgeMargin: 25
    readonly property int itemGap:    25
    readonly property int yDefault:   3
    readonly property int yLogo:      1

    readonly property string logoGlyph: "\uf303"   // cachyOS, same as the bar

    // ---- entrance / exit (docs/LOCK-MORPH.md) ----
    // The spec's starting timings. They animate the surface, so they live beside
    // it rather than in the caller, and the caller only flips the two bools.
    readonly property int enterMs:      450
    readonly property int risePx:       8      // each stage rises into place
    readonly property int stripDelay:   250
    readonly property int clockDelay:   400
    readonly property int pwDelay:      550    // also gates entranceFinished
    readonly property int exitFadeMs:   250    // shorter than the entrance, by design

    // Set by the caller: lock/shell.qml in production, lock/preview.qml in the
    // harness. Animations stay here so both get the same behaviour.
    property bool entering: false
    property bool exiting: false

    signal entranceFinished()
    signal exitFadeFinished()

    // Which stage has arrived. At startup all three are false, so the lock shows
    // only the wallpaper until the caller starts the entrance.
    property bool stripIn: false
    property bool clockIn: false
    property bool pwIn: false

    // One place for both directions: the fade is longer and eased on the way in,
    // shorter and accelerated on the way out.
    readonly property int fadeMs: exiting ? exitFadeMs : enterMs
    readonly property int fadeEasing: exiting ? Easing.InCubic : Easing.OutCubic

    // Staged, per the spec: strip, then date + clock, then the password. Input is
    // never blocked; the password field is present (just transparent) from the
    // first frame, so typing during the entrance is not lost.
    onEnteringChanged: {
        if (!entering || exiting)
            return
        stripTimer.restart()
        clockTimer.restart()
        pwTimer.restart()
        entranceTimer.restart()
    }

    // Every stage leaves together. Reading the flags after `exiting` is already
    // true is what makes the Behavior pick the shorter duration.
    //
    // The backdrop leaves with them when it arrived from the desktop: it is the
    // only way the release is not a cut from wallpaper to windows. With no live
    // desktop behind, the wallpaper has to stay — fading it would show black.
    onExitingChanged: {
        if (!exiting)
            return
        if (liveBackdrop) {
            backdropArmed = true
            backdropOpacity = 0
        }
        stripIn = false
        clockIn = false
        pwIn = false
        exitTimer.restart()
    }

    Timer { id: stripTimer;    interval: root.stripDelay;                repeat: false; onTriggered: root.stripIn = true }
    Timer { id: clockTimer;    interval: root.clockDelay;                repeat: false; onTriggered: root.clockIn = true }
    Timer { id: pwTimer;       interval: root.pwDelay;                   repeat: false; onTriggered: root.pwIn = true }
    Timer { id: entranceTimer; interval: root.pwDelay + root.enterMs;    repeat: false; onTriggered: root.entranceFinished() }
    Timer { id: exitTimer;     interval: root.exitFadeMs;                repeat: false; onTriggered: root.exitFadeFinished() }

    // ---- wallpaper ----

    // sourceSize asks Qt to hand us a screen-sized texture instead of the full
    // 5376x3072. It is a request, not a guarantee: for a PNG the decoder still
    // has to inflate the whole image before it can scale, so this saves GPU
    // memory and sampling cost, not the decode itself. Kept because the memory
    // saving is real and the cost is one frame at lock time.
    //
    // The escaping lives in shared/WallpaperUrl.qml because shell.qml has to
    // build the identical string to pre-decode it; see the comment there.
    readonly property string wallpaperUrl:
        Shared.WallpaperUrl.url(root.wallpaper)

    // ---- backdrop: wallpaper + scrim ----
    // One group so they crossfade together. Fading them separately would darken
    // the bottom of the screen first, because the scrim would reach full
    // strength while the image was still translucent. The staged content above
    // is deliberately outside this group: it has its own beats.
    Item {
        id: backdrop
        anchors.fill: parent
        opacity: root.backdropOpacity

        Image {
            anchors.fill: parent
            source: root.wallpaperUrl
            fillMode: Image.PreserveAspectCrop
            // Synchronous on purpose. Asynchronous loading leaves a gap
            // between the surface being mapped and the image being decoded,
            // and that gap used to be the root Rectangle's white: a
            // full-screen flash on every lock. Measured: a cached 1920x1080
            // JPEG reports status 1 (Ready) at 1 ms when synchronous, status 2
            // (Loading) at 1 ms when async, and it cost nothing to turn the
            // page either way. The image is a single decoded frame, so this is
            // one blocking read per lock, not per frame.
            asynchronous: false
            // cache:true so the pre-decode in shell.qml (identical URL and
            // sourceSize) is a hit rather than a second 180 ms decode, and a
            // re-lock is instant. One screen-sized frame, not a growing set.
            cache: true
            sourceSize: Qt.size(root.width, root.height)
            smooth: true
        }

        // ---- bottom scrim ----
        // The password field and its 1px underline are the only controls
        // drawn straight onto the wallpaper, and over a bright image both the
        // placeholder and the idle underline wash out. A full-width gradient
        // rather than a panel behind the field: it has no visible side edges,
        // so it reads as the wallpaper falling into shadow instead of a box.
        // It sits above the image and below every other element, so nothing
        // else is dimmed.
        Rectangle {
            anchors {
                left: parent.left; right: parent.right
                bottom: parent.bottom
            }
            height: 300
            // Rides with the password stage: it exists to serve that field, and
            // a dark band on an otherwise untouched wallpaper would look like
            // damage.
            opacity: root.pwIn ? 1 : 0
            Behavior on opacity {
                NumberAnimation {
                    duration: root.fadeMs; easing.type: root.fadeEasing
                }
            }
            // Ramps fast, then flattens. The field sits in the bottom fifth of
            // this band, so a straight ramp only reaches about half its maximum
            // where the text is (measured: 0.50 at the placeholder over white,
            // which gave 1.87:1 against #b5b5b5). Flattening the top of the
            // curve puts the strength where it is needed without darkening the
            // whole screen.
            gradient: Gradient {
                GradientStop { position: 0.0; color: "transparent" }
                GradientStop { position: 0.5; color: Qt.rgba(0, 0, 0, 0.64) }
                GradientStop { position: 1.0; color: Qt.rgba(0, 0, 0, 0.80) }
            }
        }
    }

    // ---- top strip: logo left, shared status items right ----
    Item {
        id: strip
        anchors { top: parent.top; left: parent.left; right: parent.right }
        height: root.barHeight

        // Stage 1 of the entrance; see the timing block at the top.
        opacity: root.stripIn ? 1 : 0
        Behavior on opacity {
            NumberAnimation { duration: root.fadeMs; easing.type: root.fadeEasing }
        }
        transform: Translate {
            y: root.stripIn ? 0 : root.risePx
            Behavior on y {
                NumberAnimation { duration: root.fadeMs; easing.type: root.fadeEasing }
            }
        }

        Text {
            id: logo
            anchors {
                left: parent.left; leftMargin: root.edgeMargin
                verticalCenter: parent.verticalCenter
                verticalCenterOffset: root.yLogo
            }
            text: root.logoGlyph
            color: root.fg
            font { family: "Noto Sans Mono"; pixelSize: root.logoSize }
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
            // The strip's sizes mirror the bar's; see the type block at the top
            // of this file for why they are declared here. `scale` covers the
            // drawn parts (bluetooth rune, battery cell, bolt): without it those
            // would stay at their authored size while the text shrank.
            fontSize:   root.stripText
            iconSize:   root.stripIcon
            percentSize: root.stripPercent
            scale:      root.barScale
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
            verticalCenterOffset: -root.height * 0.32
        }
        spacing: -8

        // Stage 2 of the entrance.
        opacity: root.clockIn ? 1 : 0
        Behavior on opacity {
            NumberAnimation { duration: root.fadeMs; easing.type: root.fadeEasing }
        }
        transform: Translate {
            y: root.clockIn ? 0 : root.risePx
            Behavior on y {
                NumberAnimation { duration: root.fadeMs; easing.type: root.fadeEasing }
            }
        }

        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            text: Qt.formatDateTime(clock.date, "ddd, MMMM d").toUpperCase()
            color: root.fgMid
            font {
                family: root.fontFamily
                pixelSize: root.dateSize
                weight: Font.Medium
                letterSpacing: 2
            }

            layer.enabled: true
            layer.effect: MultiEffect {
                shadowEnabled: true
                shadowColor: "#55000000"
                shadowBlur: 0.6
                shadowVerticalOffset: 2
            }

        }

        Text {
            id: timeText
            anchors.horizontalCenter: parent.horizontalCenter
            text: Qt.formatDateTime(clock.date, "HH:mm")
            color: root.fgMid
            renderType: Text.CurveRendering
            font {
                family: "Inter"; pixelSize: root.clockSize; weight: Font.Bold; letterSpacing: -3
                // Tabular figures. Proportional ones make this 242 px at 11:11
                // and 364 px at 00:00, and the text is horizontally centred, so
                // the glyphs slid ~61 px per side as minutes advanced. Measured
                // with tnum: a flat 342 px at every string, at this letterSpacing.
                features: { "tnum": 1 }
            }

            layer.enabled: true
            layer.effect: MultiEffect {
                shadowEnabled: true
                shadowColor: "#55000000"
                shadowBlur: 0.6
                shadowVerticalOffset: 2
            }
        }
    }

    // ---- now playing, centre slot ----
    // Centred on the screen, then nudged by the card's own yOffset so the text
    // rows sit identically in both morph states. The clock sits high (-0.32 h)
    // and the password low, so the middle is the one free slot. Hides itself
    // when no player has a track.

    MediaCard {
        id: mediaCard
        anchors.centerIn: parent
        // Tracks the morph: the compact card is shifted down so its text and
        // bar land where they sit when expanded. Set yOffsetExpanded inside
        // MediaCard to move both states together.
        anchors.verticalCenterOffset: mediaCard.yOffset
        fg: root.fg

        // The spec predates this card, so it joins the clock's stage rather than
        // inventing a fourth beat: both are the centre of the screen.
        opacity: root.clockIn ? 1 : 0
        Behavior on opacity {
            NumberAnimation { duration: root.fadeMs; easing.type: root.fadeEasing }
        }
        transform: Translate {
            y: root.clockIn ? 0 : root.risePx
            Behavior on y {
                NumberAnimation { duration: root.fadeMs; easing.type: root.fadeEasing }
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

        // Stage 3 of the entrance.
        opacity: root.pwIn ? 1 : 0
        Behavior on opacity {
            NumberAnimation { duration: root.fadeMs; easing.type: root.fadeEasing }
        }
        transform: Translate {
            y: root.pwIn ? 0 : root.risePx
            Behavior on y {
                NumberAnimation { duration: root.fadeMs; easing.type: root.fadeEasing }
            }
        }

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
                pixelSize: root.noticeSize
                weight: root.fontWeight
                letterSpacing: 3
            }
        }

        Item {
            anchors.horizontalCenter: parent.horizontalCenter
            implicitWidth: 250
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
                font { family: root.fontFamily; pixelSize: root.passwordSize }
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
                // fgMid, not fgDim: measured against this scrim, #707070 lands at
                // 1.76:1 over a white wallpaper, while #b5b5b5 reaches 3.75:1.
                // The scrim darkens the background towards fgDim, so the text has
                // to move the other way.
                color: root.fgMid
                font {
                    family: root.fontFamily
                    pixelSize: root.placeholderSize
                    weight: root.fontWeight
                    letterSpacing: 2
                }
            }

            Rectangle {
                anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
                height: 1
                // Idle rung is fgMid for the same reason as the placeholder.
                color: pw.activeFocus ? root.fg : root.fgMid
            }
        }
    }

    SystemClock { id: clock; precision: SystemClock.Minutes }
}
