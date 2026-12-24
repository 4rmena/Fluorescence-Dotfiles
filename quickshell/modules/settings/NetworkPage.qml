import Quickshell
import Quickshell.Networking
import QtQuick
import "../../services"

Item {
    id: root

    readonly property var wifiDevice:
        Networking.devices.values.find(d => d.type === DeviceType.Wifi) ?? null

    readonly property var activeNetwork:
        wifiDevice?.networks.values.find(n => n.connected) ?? null

    readonly property int networkCount:
        wifiDevice?.networks.values.length ?? 0

    function formatSignal(strength) {
        if (strength === undefined || strength === null || isNaN(strength))
            return "--%"
        return `${Math.round(Math.max(0, Math.min(1, strength)) * 100)}%`
    }

    property var pendingNetwork: null
    onPendingNetworkChanged: {
        passwordInput.text = ""
        if (pendingNetwork !== null) {
            passwordInput.forceActiveFocus()
        }
    }

    property var attemptedNetwork: null
    property var errorMessage: ""

    Binding {
        target: root.wifiDevice
        property: "scannerEnabled"
        value: root.visible
        when: root.wifiDevice !== null
    }

    Connections {
        target: root.attemptedNetwork

        function onConnectionFailed(reason) {
            if ( reason === ConnectionFailReason.NoSecrets) {
                root.errorMessage = "Wrong Password"
                root.pendingNetwork = root.attemptedNetwork
            } else {
                root.errorMessage = "Couldn't Connect"
            }
        }

        function onConnectedChanged() {
            if ( root.attemptedNetwork.connected) {
                errorMessage = ""
                root.pendingNetwork = null
            }
        }

    }

    Column {
        anchors.fill: parent

        // WiFi ON/OFF Toggle
        Toggle {
            checked: Networking.wifiEnabled
            enabled: Networking.wifiHardwareEnabled && root.wifiDevice !== null

            onToggled: (wanted) => {
                Networking.wifiEnabled = wanted
            }
        }

        // Connected WiFi
        Text {
            text: root.activeNetwork
                ? `${root.activeNetwork.name}, ${root.networkCount} available`
                : `Disconnected, ${root.networkCount} available`
            color: Colors.fg
        }

        Text {
            visible: root.pendingNetwork !== null
            text: `Password for ${root.pendingNetwork?.name ?? ""}`
            color: Colors.fg
        }

        // Password Input
        TextInput {
            id: passwordInput
            width: parent.width
            visible: root.pendingNetwork !== null
            color: Colors.fg
            echoMode: TextInput.Password

            onVisibleChanged: {
                if (visible) {
                    text = ""
                    forceActiveFocus()
                }
            }

            onAccepted: {
                if (root.pendingNetwork && text.length >= 8) {
                    root.attemptedNetwork = root.pendingNetwork
                    errorMessage = ""
                    root.pendingNetwork.connectWithPsk(text)
                    text = ""
                    root.pendingNetwork = null
                }
            }

            Keys.onEscapePressed: {
                text = ""
                root.pendingNetwork = null
                errorMessage = ""
            }
        }

        // Error Message
        Text {
            visible: root.errorMessage !== ""
            text: root.errorMessage
            color: Colors.fg
        }

        ListView {
            width: 200
            height: 100
            clip: true

            model: root.wifiDevice?.networks ?? null

            delegate: Row {
                id: networkRow

                required property var modelData

                width: ListView.view.width
                spacing: 8

                // Makes the list Cliclkable
                TapHandler {
                    onTapped: {
                        if (!networkRow.modelData.connected) {
                            if (networkRow.modelData.known || networkRow.modelData.security === WifiSecurityType.Open) {
                                root.pendingNetwork = null
                                root.attemptedNetwork = networkRow.modelData
                                errorMessage = ""
                                networkRow.modelData.connect()
                            } else {
                                root.pendingNetwork = networkRow.modelData
                            }
                        }
                    }
                }

                // WiFi List
                Text {
                    width: networkRow.width - signal.width - networkRow.spacing

                    text: networkRow.modelData.name
                    color: networkRow.modelData.connected ? Colors.fg : Colors.fgMid

                    elide: Text.ElideRight
                }

                // WiFi Signal
                Text {
                    id: signal

                    width: 50
                    horizontalAlignment: Text.AlignRight

                    text: root.formatSignal(networkRow.modelData.signalStrength)
                    color: networkRow.modelData.connected ? Colors.fg : Colors.fgMid
                }
            }
        }
    }
}
