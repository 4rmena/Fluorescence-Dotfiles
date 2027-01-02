pragma ComponentBehavior: Bound

import Quickshell
import Quickshell.Services.Notifications
import QtQuick
import "../../services/"

Scope {
    id: root

    PanelWindow {
        visible: Notifs.activeNotifications.values.length > 0 && !Notifs.centerOpen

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

                    Timer {
                        running: card.modelData !== null && card.modelData.urgency !== NotificationUrgency.Critical && !mouseArea.containsMouse
                        interval: 5000
                        onTriggered: {
                            if (card.modelData !== null)
                                card.modelData.expire();
                        }
                    }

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
