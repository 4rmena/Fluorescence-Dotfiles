pragma ComponentBehavior: Bound

import Quickshell
import Quickshell.Wayland
import Quickshell.Services.Notifications
import QtQuick
import QtQuick.Effects

import "../../services/"

Scope {
    id: root

    PanelWindow {
        visible: Notifs.activeNotifications.values.length > 0 && !Notifs.centerOpen

        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.namespace: "notification"

        anchors {
            top: true
            right: true
        }

        margins {
            top: 10
            right: 20
        }

        implicitWidth: 380
        implicitHeight: stack.implicitHeight
        color: "transparent"

        Column {
            id: stack

            spacing: 8

            Repeater {
                model: Notifs.activeNotifications

                Rectangle {
                    id: card

                    required property var modelData

                    width: 380
                    height: 86

                    color: "#80000000"
                    border.color: "#FFFFFF"
                    border.width: 1

                    Component.onCompleted: console.log("appIcon:", modelData.appIcon, "image:", modelData.image, "desktopEntry:", modelData.desktopEntry)

                    Timer {
                        running: card.modelData !== null && card.modelData.urgency !== NotificationUrgency.Critical && !mouseArea.containsMouse
                        interval: 5000
                        onTriggered: {
                            if (card.modelData !== null)
                                card.modelData.expire();
                        }
                    }

                    Image {
                        id: icon
                        anchors.left: parent.left
                        anchors.leftMargin: 20
                        anchors.verticalCenter: parent.verticalCenter
                        width: 32
                        height: 32
                        sourceSize: Qt.size(32, 32)

                        readonly property string rawIcon: card.modelData.appIcon !== "" ? card.modelData.appIcon : card.modelData.image

                        source: {
                            if (rawIcon === "")
                                return "";
                            if (rawIcon.startsWith("/") || rawIcon.startsWith("file://") || rawIcon.startsWith("image://"))
                                return rawIcon;
                            return Quickshell.iconPath(rawIcon, "dialog-information");
                        }

                        visible: status === Image.Ready
                        onStatusChanged: if (status === Image.Error)
                            console.log("ICON ERROR:", source, errorString)
                    }

                    MultiEffect {
                        anchors.fill: icon
                        source: icon
                        colorization: 1.0
                        colorizationColor: Colors.fg // Tints all non-transparent pixels to Colors.fg
                        visible: icon.status === Image.Ready
                    }

                    Column {
                        anchors.fill: parent
                        anchors.margins: 20
                        anchors.leftMargin: icon.visible ? (20 + icon.width + 16) : 20
                        spacing: 2

                        Text {
                            width: parent.width

                            font {
                                family: "Satoshi Medium"
                            }

                            elide: Text.ElideRight
                            text: card.modelData.summary
                            color: Colors.fg
                            font.pixelSize: 20
                        }

                        Text {
                            width: parent.width

                            font {
                                family: "Satoshi"
                            }

                            elide: Text.ElideRight
                            text: card.modelData.body
                            color: Colors.fgMid
                        }
                    }

                    MouseArea {
                        id: mouseArea

                        anchors.fill: parent
                        hoverEnabled: true
                        onClicked: card.modelData.dismiss()
                    }
                }
            }
        }
    }
}
