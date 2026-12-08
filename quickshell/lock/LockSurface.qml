import QtQuick
import Quickshell
import Quickshell.Services.Pam

// Lock surface: dimmed wallpaper, a status strip that matches the bar, the date
// over a large clock, and the password field at the bottom.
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

    // 0 = untouched, 1 = black. Enough to make white text comfortable over a
    // bright photo without hiding what the wallpaper is.
    // Writable so the preview can judge a value and the wrapper can override it
    // for an unusually bright or dark wallpaper without editing this file.
    // Only the overlay below reads it.
    property real dim: 0.55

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
        anchors.fill: parent
        source: root.wallpaperUrl
        fillMode: Image.PreserveAspectCrop
        asynchronous: true
        cache: false
        sourceSize: Qt.size(root.width, root.height)
        smooth: true
    }

    // ---- dim ----
    Rectangle {
        anchors.fill: parent
        color: "#000000"
        opacity: root.dim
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

        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            text: Qt.formatDateTime(clock.date, "HH:mm")
            color: root.fg
            font { family: root.fontFamily; pixelSize: 180; weight: Font.Light }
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
