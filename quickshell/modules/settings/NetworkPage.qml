pragma ComponentBehavior: Bound

import Quickshell
import Quickshell.Networking
import QtQuick
import "../../services"

Item {
    id: root

    readonly property var wifiDevice: Networking.devices.values.find(d => d.type === DeviceType.Wifi) ?? null

    readonly property var activeNetwork: wifiDevice?.networks.values.find(n => n.connected) ?? null

    function formatSignal(strength) {
        if (strength === undefined || strength === null || isNaN(strength))
            return "--%";
        return `${Math.round(Math.max(0, Math.min(1, strength)) * 100)}%`;
    }

    property var pendingNetwork: null
    onPendingNetworkChanged: {
        passwordInput.text = "";
        if (pendingNetwork !== null) {
            passwordInput.forceActiveFocus();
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
            if (reason === ConnectionFailReason.NoSecrets) {
                root.errorMessage = "Wrong Password";
                root.pendingNetwork = root.attemptedNetwork;
            } else {
                root.errorMessage = "Couldn't Connect";
            }
        }

        function onConnectedChanged() {
            if (root.attemptedNetwork.connected) {
                root.errorMessage = "";
                root.pendingNetwork = null;
            }
        }
    }

    Column {
        anchors.fill: parent
        spacing: 12

        PageHeader {
            header: "Network"

            width: parent.width
        }

        // WiFi ON/OFF Toggle
        Toggle {
            checked: Networking.wifiEnabled
            enabled: Networking.wifiHardwareEnabled && root.wifiDevice !== null

            label: "NETWORK"

            width: parent.width

            onToggled: wanted => {
                Networking.wifiEnabled = wanted;
            }
        }

        Rectangle {
            height: 54
            width: root.width

            color: root.activeNetwork !== null ? "#1AFFFFFF" : "transparent"

            border.width: 1
            border.color: root.activeNetwork !== null ? Colors.fg : Colors.fgMid

            // Wifi Icon
            Text {
                id: wifiIcon

                anchors.left: parent.left
                anchors.leftMargin: 12
                anchors.verticalCenter: parent.verticalCenter

                font.pixelSize: 28
                text: root.activeNetwork?.connected ? "\udb82\udd28" : "\udb82\udd2f"
                color: Colors.fg
            }

            Column {
                anchors.left: wifiIcon.right
                anchors.leftMargin: wifiIcon.anchors.leftMargin
                anchors.verticalCenter: parent.verticalCenter

                spacing: 4

                Text {
                    id: textStyle

                    font {
                        pixelSize: 14
                        family: "Satoshi Medium"
                        weight: Font.DemiBold
                        letterSpacing: 2.0
                    }

                    text: root.activeNetwork?.name ?? "Disconnected"
                    color: Colors.fg
                }

                Row {
                    visible: root.activeNetwork?.connected ? true : false
                    spacing: 10

                    Text {
                        font {
                            pixelSize: 10
                            family: textStyle.font.family
                            weight: Font.Thin
                            letterSpacing: textStyle.font.letterSpacing
                        }

                        text: root.formatSignal(root.activeNetwork?.signalStrength)
                        color: root.activeNetwork?.connected ? Colors.fg : Colors.fgMid
                    }

                    Text {
                        font {
                            pixelSize: 10
                            family: textStyle.font.family
                            weight: Font.Thin
                            letterSpacing: textStyle.font.letterSpacing
                        }

                        text: root.activeNetwork ? WifiSecurityType.toString(root.activeNetwork.security) : ""
                        color: Colors.fg
                    }
                }
            }

            // Disconnect Button
            Text {
                anchors.right: parent.right
                anchors.rightMargin: 12
                anchors.verticalCenter: parent.verticalCenter
                font {
                    pixelSize: 14
                    family: textStyle.font.family
                    weight: Font.Normal
                    letterSpacing: textStyle.font.letterSpacing
                }

                text: root.activeNetwork?.connected ? "DISCONNECT" : ""
                color: Colors.fg

                TapHandler {
                    onTapped: root.activeNetwork?.disconnect()
                }
            }
        }

        // Password Text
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
                    text = "";
                    forceActiveFocus();
                }
            }

            onAccepted: {
                if (root.pendingNetwork && text.length >= 8) {
                    root.attemptedNetwork = root.pendingNetwork;
                    root.errorMessage = "";
                    root.pendingNetwork.connectWithPsk(text);
                    text = "";
                    root.pendingNetwork = null;
                }
            }

            Keys.onEscapePressed: {
                text = "";
                root.pendingNetwork = null;
                root.errorMessage = "";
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

            model: ScriptModel {
                objectProp: "name"
                values: root.wifiDevice?.networks.values.filter(net => !net.connected) ?? []
            }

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
                                root.pendingNetwork = null;
                                root.attemptedNetwork = networkRow.modelData;
                                root.errorMessage = "";
                                networkRow.modelData.connect();
                            } else {
                                root.pendingNetwork = networkRow.modelData;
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
