import QtQuick
import Quickshell
import Quickshell.Networking
import "../"
import "../hud"
import "network"

// Network page: only layout. The logic is in network/NetworkModel.qml.
Item {
    id: page

    property real marginRight: 10
    property bool detailsOpen: false
 
    NetworkModel { id: netm }

    Column {
        anchors { fill: parent; rightMargin: page.marginRight }
        spacing: 12

        // ── title + status ──────────────────────────────────────
        HudHero {
            title: "Network"
            value: netm.current ? netm.netText
                 : Networking.wifiEnabled ? "Disconnected" : "Offline"
            kind: netm.current ? netm.netKind : "idle"
            onClicked: netm.pokeNet()   // click the status to re-check

            refreshing: netm.rescanning
            refreshEnabled: Networking.wifiEnabled
            scanning: netm.scanning
            onRefresh: netm.rescan()

            // opens this page's source file in the editor
            actionLabel: "Config"
            onAction: Quickshell.execDetached(["sh", "-c",
                'f="$HOME/.config/quickshell/SettingsPages/NetworkPage.qml"; code "$f" 2>/dev/null || xdg-open "$f"'])
        }

        // ── on / off ────────────────────────────────────────────
        HudBar {
            label: "Wi-Fi"
            value: !Networking.wifiHardwareEnabled ? "Blocked by hardware switch"
                 : Networking.wifiEnabled ? "On" : "Off"
            active: Networking.wifiEnabled
            error: !Networking.wifiHardwareEnabled
            opacity: Networking.wifiHardwareEnabled ? 1.0 : 0.5
            onClicked: if (Networking.wifiHardwareEnabled) Networking.wifiEnabled = !Networking.wifiEnabled
        }

        // ── Ethernet note + scan line ───────────────────────────
        Column {
            visible: netm.ethernet.device !== "" && !Networking.wifiEnabled
            width: parent.width
            spacing: 6

            EmptyNote {
                visible: netm.ethernet.device !== "" && !Networking.wifiEnabled
                property bool up: netm.ethernet.state === "connected"
                edge: up ? Hud.accent : Hud.faint
                headColor: up ? Hud.fg : Hud.dim
                head: "ETHERNET"
                tail: up ? netm.ethernet.connection
                    : netm.ethernet.state === "unavailable" ? "NO CABLE"
                    : netm.ethernet.state === "connecting" ? "CONNECTING…"
                    : "DISCONNECTED"
            }
        }

        // ── connected network + details ─────────────────────────
        ConnectedPanel {
            visible: netm.current !== null && Networking.wifiEnabled
            nm: netm
            open: page.detailsOpen
            detailsMax: Math.max(200, page.height - 320)
            onToggled: page.detailsOpen = !page.detailsOpen
        }

        // ── empty states ────────────────────────────────────────
        EmptyNote {
            visible: !netm.wifiDev || !Networking.wifiEnabled
            head: !netm.wifiDev ? "NO ADAPTER" : "WI-FI OFF"
            tail: !netm.wifiDev ? "NONE DETECTED" : "TURN IT ON ABOVE"
        }

        // ── network list ────────────────────────────────────────
        Item {
            width: parent.width
            height: parent.height - y

            ListView {
                id: list
                anchors.fill: parent
                visible: Networking.wifiEnabled && netm.wifiDev !== null
                clip: true
                spacing: 6
                model: netm.list
                boundsBehavior: Flickable.StopAtBounds

                delegate: NetworkRow { nm: netm }
            }
        }
    }
}
