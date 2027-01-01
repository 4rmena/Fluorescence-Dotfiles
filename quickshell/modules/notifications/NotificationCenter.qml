pragma ComponentBehavior: Bound

import Quickshell
import Quickshell.Io
import QtQuick

import "../../services/"

Scope {
    id: root

    property bool showing: false

    IpcHandler {
        target: "notificationCenter"

        function toggle(): void {
            root.showing = !root.showing;
        }

        function setShowing(state: bool): void {
            root.showing = state;
        }
    }

    PanelWindow {
        visible: root.showing

        anchors {
            top: true
            right: true
            bottom: true
        }

        // Floats Panel Over my Workspace
        exclusiveZone: 0
        implicitWidth: 406

        margins.right: 20
        margins.top: 10
        margins.bottom: 20

        color: "transparent"

        Rectangle {
            anchors.fill: parent

            color: "transparent"
            border.width: 1
            border.color: Colors.fg

            ListView {
                id: notifsList
                anchors.fill: parent
                anchors.margins: 8

                model: Notifs.historyModel

                spacing: 8

                delegate: Rectangle {
                    id: notifsCard
                    required property string summary
                    required property string body

                    width: notifsList.width
                    height: 86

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
                            text: summary
                            color: Colors.fg
                            font.pixelSize: 20
                        }

                        Text {
                            width: parent.width

                            font {
                                family: "Satoshi"
                            }

                            elide: Text.ElideRight
                            text: body
                            color: Colors.fgMid
                        }
                    }
                }
            }
        }
    }
}
