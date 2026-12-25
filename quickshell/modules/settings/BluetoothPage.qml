import Quickshell
import Quickshell.Bluetooth
import QtQuick
import "../../services"

Item {
    id: root

    Component.onCompleted: scanDelay.restart()

    Component.onDestruction: {
        if (Bluetooth.defaultAdapter && Bluetooth.defaultAdapter.enabled) {
            Bluetooth.defaultAdapter.discovering = false;
        }
    }

    function startScan() {
        if (Bluetooth.defaultAdapter && Bluetooth.defaultAdapter.enabled) {
            Bluetooth.defaultAdapter.discovering = true;
            bluetoothTimer.restart();
        }
    }

    Connections {
        target: Bluetooth.defaultAdapter

        function onEnabledChanged() {
            scanDelay.restart();
        }
    }

    Column {
        anchors.fill: parent

        PageHeader {
            header: "Bluetooth"

            width: parent.width
        }

        // Bluetooth ON/OFF Toggle
        Toggle {
            checked: Bluetooth.defaultAdapter?.enabled ?? false

            label: "BLUETOOTH"

            width: parent.width

            onToggled: wanted => {
                if (Bluetooth.defaultAdapter) {
                    Bluetooth.defaultAdapter.enabled = wanted;
                }
            }
        }

        Rectangle {
            width: 50
            height: 50

            TapHandler {
                onTapped: root.startScan()
            }
            Text {
                anchors.centerIn: parent
                color: "#000000"
                text: "RESCAN"
            }
        }

        Timer {
            id: scanDelay
            interval: 1000
            onTriggered: root.startScan()
        }

        Timer {
            id: bluetoothTimer
            interval: 10000
            onTriggered: {
                if (Bluetooth.defaultAdapter && Bluetooth.defaultAdapter.enabled) {
                    Bluetooth.defaultAdapter.discovering = false;
                }
            }
        }

        ListView {
            width: 200
            height: 100
            clip: true

            model: Bluetooth.defaultAdapter?.devices ?? null

            delegate: Row {
                id: bluetoothRow

                required property var modelData

                TapHandler {
                    onTapped: {
                        if (bluetoothRow.modelData.connected) {
                            bluetoothRow.modelData.disconnect();
                        } else if (bluetoothRow.modelData.paired) {
                            bluetoothRow.modelData.connect();
                        } else {
                            bluetoothRow.modelData.pair();
                        }
                    }
                }

                Connections {
                    target: bluetoothRow.modelData

                    function onPairedChanged() {
                        if (bluetoothRow.modelData.paired) {
                            bluetoothRow.modelData.connect();
                        }
                    }
                }

                // Bluetooth Device List
                Text {
                    text: bluetoothRow.modelData.name
                    color: bluetoothRow.modelData.connected ? Colors.fg : Colors.fgMid
                }
            }
        }
    }
}
