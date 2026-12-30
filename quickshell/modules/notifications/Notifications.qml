import Quickshell
import Quickshell.Services.Notifications
import QtQuick
import "../../services/"

Scope {
    id: root

    property var latest: null

    NotificationServer {
        id: server
        actionsSupported: true
        bodySupported: true

        // Note the exact spelling: onNotification
        onNotification: notification => {
            notification.tracked = true;
            root.latest = notification;
            hideTimer.restart();
        }
    }

    Timer {
        id: hideTimer
        interval: 5000
        onTriggered: {
            if (root.latest !== null)
                root.latest.expire();
            root.latest = null;
        }
    }

    PanelWindow {
        visible: root.latest !== null
        anchors {
            top: true
            right: true
        }

        implicitWidth: 360
        implicitHeight: 86
        color: "transparent"

        Rectangle {
            anchors.fill: parent
            color: "#80000000"
            border.color: "#FFFFFF"
            border.width: 1

            Column {
                anchors.fill: parent
                anchors.margins: 20
                spacing: 2

                Text {
                    width: parent.width

                    font {
                        family: "Satoshi Medium"
                    }

                    elide: Text.ElideRight
                    text: root.latest ? root.latest.summary : "No notifications"
                    color: Colors.fg
                    font.pixelSize: 20
                }

                Text {
                    width: parent.width

                    font {
                        family: "Satoshi"
                    }

                    elide: Text.ElideRight
                    text: root.latest ? root.latest.body : ""
                    color: Colors.fgMid
                }
            }
        }
    }
}
