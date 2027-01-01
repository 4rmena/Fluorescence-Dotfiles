import QtQuick
import Quickshell
import Quickshell.Io
import "../"
import "../components"
import "../hud"
import "system"

// System page. Layout only; data comes from SystemService, chrome from hud/ and
// components/, and the two local pieces from SettingsPages/system/.
//
// Keys are forwarded in by Dashboard.qml (the backdrop owns the keyboard) so this
// page never fights the sidebar search for focus:
//   h / l   move the SESSION selection
//   Y / N   confirm / cancel the selected action
Item {
    id: page

    readonly property bool active: visible

    // failedUnits is [] normally but undefined before the first poll lands
    readonly property int failedCount: SystemService.failedUnits ? SystemService.failedUnits.length : 0

    Component.onCompleted: SystemService.active = true
    Component.onDestruction: SystemService.active = false
    onVisibleChanged: SystemService.active = visible

    // ---- SESSION ----
    readonly property var sessionActions: [
        { id: "lock",     label: "Lock" },
        { id: "suspend",  label: "Suspend" },
        { id: "reboot",   label: "Reboot" },
        { id: "poweroff", label: "Power Off" }
    ]
    property int sessionIndex: -1

    function fireSession(i) {
        if (i < 0 || i >= sessionActions.length) return
        const id = sessionActions[i].id
        if (id === "lock") {
            Quickshell.execDetached(["sh", "-c", "$HOME/.config/hypr/scripts/lock.sh"])
            page.sessionIndex = -1
        } else if (id === "suspend") {
            // lock first so the machine comes back to the lock screen
            Quickshell.execDetached(["sh", "-c",
                "$HOME/.config/hypr/scripts/lock.sh; sleep 0.3; systemctl suspend"])
            page.sessionIndex = -1
        } else if (id === "reboot") {
            Quickshell.execDetached(["systemctl", "reboot"])
        } else if (id === "poweroff") {
            Quickshell.execDetached(["systemctl", "poweroff"])
        }
    }

    // Called by Dashboard.qml for every key it doesn't use itself.
    function handleKey(event) {
        const k = event.key
        if (k === Qt.Key_H) { session.move(-1); return true }
        if (k === Qt.Key_L) { session.move(1); return true }
        if (k === Qt.Key_Y) {
            if (sessionIndex >= 0) fireSession(sessionIndex)
            return true
        }
        if (k === Qt.Key_N) {
            if (sessionIndex >= 0) page.sessionIndex = -1
            return true
        }
        return false
    }

    Item {
        id: flick
        anchors.fill: parent
        clip: true

        // SESSION is pinned 24 px above the bottom edge; the rest is centred in
        // the space above it, as in the reference.
        readonly property real bottomGap: 24
        readonly property real topMargin: 2
        readonly property real sessionH: sessionBlock.height

        // Natural height of the upper block, before scaling.
        // leave a gap above SESSION so the two blocks never touch on short cards
        readonly property real blockGap: 28
        readonly property real avail: Math.max(0, height - sessionH - bottomGap - blockGap)
        // On short cards the reference spacing does not fit. Scaling the whole
        // block keeps the proportions instead of letting it run into SESSION.
        readonly property real fitScale: Math.min(1, avail / Math.max(1, header.implicitHeight))

        Item {
            id: headerWrap
            width: flick.width
            height: Math.round(header.implicitHeight * flick.fitScale)
            // fixed top margin, as in the reference; only centres when the block
            // is genuinely smaller than the space above SESSION
            y: Math.max(0, Math.min(flick.topMargin, (flick.avail - height) / 2))

        Column {
            id: header
            width: flick.width
            transformOrigin: Item.TopLeft
            scale: flick.fitScale

            // ═══ header row ═══════════════════════════════════════
            Item {
                width: parent.width
                height: 20

                // Explicit Texts (not a Repeater): a Row of Repeater children has
                // no implicitWidth, which broke the tag's width calculation.
                Row {
                    id: statusRow
                    anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                    spacing: 12

                    Text {
                        text: "STATUS"
                        color: Hud.faint
                        font.family: Fonts.mono
                        font.pixelSize: Hud.sizeSmall
                        font.letterSpacing: Hud.trackMid
                    }
                    Text {
                        text: SystemService.profileLabel
                        color: Hud.fg
                        font.family: Fonts.mono
                        font.pixelSize: Hud.sizeSmall
                        font.letterSpacing: Hud.trackMid
                    }
                    Text {
                        text: "·"
                        color: Hud.faint
                        font.family: Fonts.mono
                        font.pixelSize: Hud.sizeSmall
                    }
                    Text {
                        text: SystemService.statusText
                        color: SystemService.issues > 0 ? Hud.error : Hud.fg
                        font.family: Fonts.mono
                        font.pixelSize: Hud.sizeSmall
                        font.letterSpacing: Hud.trackMid
                    }
                }

                HudTag {
                    id: tag
                    anchors.verticalCenter: parent.verticalCenter
                    label: "SYS.CNSL"
                    sub: "ZNL"
                    // leave the status block its own room; hide rather than squash
                    visible: parent.width - statusRow.implicitWidth > 170
                    width: Math.max(0, parent.width - statusRow.implicitWidth - 24)
                }
            }

            Item { width: 1; height: 4 }

            // ═══ script title ═════════════════════════════════════
            // Scales down on narrow cards so it can never reach the header text.
            // Pinyon draws its ink 7.7% of the size below the box top and the ink
            // is 80% of the size, so the box is exactly the ink height.
            Item {
                id: titleBox
                width: parent.width
                readonly property real base: 70
                readonly property real inkTop: base * 0.077
                readonly property real inkH: base * 0.80
                height: Math.round(inkH * scale)

                readonly property real fit: width - 14
                readonly property real scale: Math.min(1, fit / Math.max(1, scriptTitle.implicitWidth))

                Text {
                    id: scriptTitle
                    x: -8
                    y: -Math.round(titleBox.inkTop * titleBox.scale)
                    text: "Fluorescence"
                    color: Hud.fg
                    font.family: Hud.scriptFont
                    font.pixelSize: titleBox.base
                    transformOrigin: Item.TopLeft
                    scale: titleBox.scale
                }

                Rectangle {
                    x: -8 + scriptTitle.implicitWidth * titleBox.scale - 2
                    y: 0
                    width: 4
                    height: 4
                    radius: 2
                    color: Hud.accent
                }
            }

            Item { width: 1; height: 6 }

            // ═══ identity line ════════════════════════════════════
            // The text sits *on* the rule: the hairline starts where the text ends
            // and runs to the right edge, at the text's vertical centre.
            Item {
                width: parent.width
                height: 18

                Text {
                    id: identity
                    anchors.verticalCenter: parent.verticalCenter
                    text: SystemService.osName.toUpperCase() + "   ·   "
                        + SystemService.host + "@" + SystemService.user
                    color: Hud.dim
                    font.family: Fonts.mono
                    font.pixelSize: Hud.sizeTag
                    font.letterSpacing: Hud.trackTight
                }

                Rectangle {
                    anchors {
                        left: identity.right; leftMargin: 16
                        right: parent.right
                        verticalCenter: parent.verticalCenter
                    }
                    height: 1
                    color: Theme.alpha(Hud.faint, 0.7)
                }
            }

            // the link sits on its own row *below* the hairline, right aligned
            Item {
                width: parent.width
                height: 24

                Text {
                    id: viewCfg
                    anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                    text: "▸ VIEW CONFIGURATION"
                    color: viewCfgMa.containsMouse ? Hud.accent : Hud.dim
                    font.family: Fonts.mono
                    font.pixelSize: Hud.sizeSmall
                    font.letterSpacing: Hud.trackMid

                    MouseArea {
                        id: viewCfgMa
                        anchors { fill: parent; margins: -6 }
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: Quickshell.execDetached(["sh", "-c",
                            'f="$HOME/.config/quickshell/SettingsPages/SystemPage.qml"; '
                            + 'code "$f" 2>/dev/null || xdg-open "$f"'])
                    }
                }
            }

            Item { width: 1; height: 8 }

            // ═══ chips ════════════════════════════════════════════
            Row {
                spacing: 8

                Chip { text: ("KERNEL " + SystemService.kernel).toUpperCase() }

                // reserved for the scheduler: stays an empty box on plain EEVDF
                Chip {
                    readonly property bool plain: SystemService.scheduler === "EEVDF"
                    text: plain ? "" : SystemService.scheduler
                    outline: plain
                    minWidth: 46
                }
            }

            Item { width: 1; height: 27 }

            // ═══ HW.PROFILE + SVC.HEALTH ══════════════════════════
            // mockup: HW 417 / gap 32 / SVC 343, with a 12 px margin on the right
            Row {
                width: parent.width - 12
                spacing: 32

                // ---- left: hardware rows (46 px pitch, as in the reference) ----
                Column {
                    width: Math.round(parent.width * 0.5278)

                    HudTag { label: "HW.PROFILE"; sub: "CHWD" }
                    Item { width: 1; height: 11 }

                    Column {
                        width: parent.width
                        spacing: 22

                        ThinBar {
                            width: parent.width
                            height: 36
                            label: "CPU"
                            value: SystemService.cpuModel
                            fraction: SystemService.cpuFrac
                        }
                        ThinBar {
                            width: parent.width
                            height: 36
                            label: "MEM"
                            value: SystemService.memText
                            fraction: SystemService.memFrac
                        }
                        ThinBar {
                            width: parent.width
                            height: 36
                            label: "DISK"
                            value: SystemService.diskText
                            fraction: SystemService.diskFrac
                        }
                        ThinBar {
                            width: parent.width
                            height: 36
                            label: "iGPU"
                            value: SystemService.igpuText
                            fraction: SystemService.igpuFrac
                        }
                        ThinBar {
                            width: parent.width
                            height: 36
                            label: "dGPU"
                            value: SystemService.dgpuText
                            fraction: SystemService.dgpuFrac
                        }
                    }
                }

                // ---- right: service health ----
                Column {
                    width: parent.width - 32 - Math.round(parent.width * 0.5278)

                    HudTag { label: "SVC.HEALTH" }
                    Item { width: 1; height: 8 }

                    Grid {
                        width: parent.width
                        columns: 2
                        rowSpacing: 10
                        columnSpacing: 13

                        readonly property int cellW: Math.floor((width - columnSpacing) / 2)

                        ServiceTile {
                            width: parent.cellW
                            title: "PPD"
                            sub: "profiles daemon"
                            up: SystemService.ppdUp
                        }
                        ServiceTile {
                            width: parent.cellW
                            title: "LPMD"
                            sub: "intel low-power"
                            up: SystemService.lpmdUp
                        }
                        ServiceTile {
                            width: parent.cellW
                            title: "IDLE"
                            sub: "hypridle"
                            up: SystemService.idleUp
                        }
                        ServiceTile {
                            width: parent.cellW
                            title: "NVSUS"
                            sub: "nvidia suspend"
                            up: SystemService.nvsusUp
                        }
                        ServiceTile {
                            width: parent.cellW
                            title: "POSTURE"
                            sub: "idle inhibitor"
                            up: AppState.caffeine
                            value: AppState.caffeine ? "ON" : "OFF"
                            clickable: true
                            onClicked: AppState.toggleCaffeine()
                        }
                        ServiceTile {
                            width: parent.cellW
                            title: "FAILED"
                            sub: "systemd units"
                            up: page.failedCount === 0
                            error: page.failedCount > 0
                            value: String(page.failedCount)
                        }
                    }
                }
            }
        }
        }

        // ═══ SESSION: pinned above the bottom edge ═════════════════
        Column {
            id: sessionBlock
            width: flick.width
            anchors.bottom: parent.bottom
            anchors.bottomMargin: flick.bottomGap

            Item {
                width: parent.width
                height: 18

                HudTag { anchors.verticalCenter: parent.verticalCenter; label: "SESSION" }

                Text {
                    anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                    text: "UP  " + SystemService.uptimeText
                    color: Hud.faint
                    font.family: Fonts.mono
                    font.pixelSize: Hud.sizeSmall
                    font.letterSpacing: Hud.trackMid
                }
            }

            Item { width: 1; height: 21 }

            SessionBar {
                id: session
                width: parent.width
                actions: page.sessionActions
                current: page.sessionIndex
                onChosen: i => page.sessionIndex = i
                onConfirmed: i => page.fireSession(i)
                onCancelled: page.sessionIndex = -1
            }
        }
    }
}
