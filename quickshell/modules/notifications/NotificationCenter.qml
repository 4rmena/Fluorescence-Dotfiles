pragma ComponentBehavior: Bound

import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import QtQuick
import QtQuick.Controls
import QtQuick.Effects

import "../../services/"

Scope {
    id: root

    property bool showing: false

    onShowingChanged: {
        Notifs.centerOpen = showing;

        if (showing)
            root.resetToToday();
    }

    // Calendar Properties
    property int currentMonth: new Date().getMonth()
    property int currentYear: new Date().getFullYear()
    property date selectedDate: new Date()

    // Calendar Function
    function previousMonth() {
        if (currentMonth === Calendar.January) {
            currentMonth = Calendar.December;
            currentYear--;
        } else {
            currentMonth--;
        }
    }

    function resetToToday() {
        const now = new Date();
        currentMonth = now.getMonth();
        currentYear = now.getFullYear();
        selectedDate = new Date();
    }

    function nextMonth() {
        if (currentMonth === Calendar.December) {
            currentMonth = Calendar.January;
            currentYear++;
        } else {
            currentMonth++;
        }
    }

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

        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.namespace: "notificationCenter"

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

            color: "#80000000"
            border.width: 1
            border.color: Colors.fg

            Item {
                id: listHeader

                anchors.top: parent.top
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.topMargin: 8
                anchors.bottomMargin: 6
                anchors.leftMargin: 12
                anchors.rightMargin: 12

                height: 20

                Text {
                    id: textHeader

                    text: "Notifications"
                    color: Colors.fg
                    font.family: "Satoshi"
                    font.pixelSize: 18
                    font.weight: Font.Medium
                }

                Text {
                    anchors.right: parent.right

                    text: "\uf1f8"
                    color: textHeader.color
                    font.pixelSize: 16

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor

                        onClicked: Notifs.historyModel.clear()
                    }
                }
            }

            ListView {
                id: notifsList
                anchors.top: listHeader.bottom
                anchors.bottom: calendarBox.top
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.margins: 8

                model: Notifs.historyModel
                clip: true

                spacing: 8

                delegate: Rectangle {
                    id: notifsCard
                    required property string summary
                    required property string body
                    required property string appIcon
                    required property string image

                    width: notifsList.width
                    height: 86

                    color: "transparent"
                    border.color: "#FFFFFF"
                    border.width: 1

                    Image {
                        id: icon
                        anchors.left: parent.left
                        anchors.leftMargin: 20
                        anchors.verticalCenter: parent.verticalCenter
                        width: 32
                        height: 32
                        sourceSize: Qt.size(32, 32)
                        visible: false

                        readonly property string rawIcon: notifsCard.appIcon !== "" ? notifsCard.appIcon : notifsCard.image

                        source: {
                            if (rawIcon === "")
                                return "";
                            if (rawIcon.startsWith("/") || rawIcon.startsWith("file://") || rawIcon.startsWith("image://"))
                                return rawIcon;
                            return Quickshell.iconPath(rawIcon, "dialog-information");
                        }
                    }

                    MultiEffect {
                        anchors.fill: icon
                        source: icon
                        colorization: 1.0
                        colorizationColor: Colors.fg
                        visible: icon.status === Image.Ready
                    }

                    Column {
                        anchors.fill: parent
                        anchors.margins: 20
                        anchors.leftMargin: icon.status === Image.Ready ? (20 + icon.width + 16) : 20
                        spacing: 2

                        Text {
                            width: parent.width
                            elide: Text.ElideRight
                            text: notifsCard.summary
                            color: Colors.fg
                            font.pixelSize: 20
                            font.family: "Satoshi Medium"
                        }

                        Text {
                            width: parent.width
                            elide: Text.ElideRight
                            text: notifsCard.body
                            color: Colors.fgMid
                            font.family: "Satoshi"
                        }
                    }
                }
            }

            // Calendar
            Rectangle {
                id: calendarBox
                anchors.bottom: parent.bottom
                anchors.left: parent.left
                anchors.right: parent.right

                height: 300

                color: "transparent"
                border.width: 1
                border.color: Colors.fg

                Item {
                    id: calHeader
                    anchors.top: parent.top
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.margins: 12
                    height: 28

                    Text {
                        anchors.left: parent.left
                        anchors.verticalCenter: parent.verticalCenter
                        text: "<"
                        color: Colors.fg
                        font.family: "Satoshi Medium"
                        font.pixelSize: 16
                        padding: 4

                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.previousMonth()
                        }
                    }

                    Text {
                        anchors.centerIn: parent
                        text: Qt.locale("en_US").monthName(root.currentMonth, Locale.LongFormat) + " " + root.currentYear
                        color: Colors.fg
                        font.family: "Satoshi Medium"
                        font.pixelSize: 16
                    }

                    Text {
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        text: ">"
                        color: Colors.fg
                        font.family: "Satoshi Medium"
                        font.pixelSize: 16
                        padding: 4

                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.nextMonth()
                        }
                    }
                }

                DayOfWeekRow {
                    id: weekRow
                    anchors.top: calHeader.bottom
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.topMargin: 8
                    anchors.leftMargin: 12
                    anchors.rightMargin: 12
                    height: 22

                    locale: monthGrid.locale

                    delegate: Text {
                        required property string shortName
                        text: shortName
                        color: Colors.fgMid
                        font.family: "Satoshi"
                        font.pixelSize: 12
                        horizontalAlignment: Text.AlignHCenter
                        verticalAlignment: Text.AlignVCenter
                    }
                }

                MonthGrid {
                    id: monthGrid
                    anchors.top: weekRow.bottom
                    anchors.bottom: parent.bottom
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.margins: 12
                    anchors.topMargin: 4

                    month: root.currentMonth
                    year: root.currentYear
                    locale: Qt.locale("en_US")

                    delegate: Rectangle {
                        required property var model
                        readonly property bool isSelected: model.date.getDate() === root.selectedDate.getDate() && model.date.getMonth() === root.selectedDate.getMonth() && model.date.getFullYear() === root.selectedDate.getFullYear()

                        color: isSelected ? Colors.fg : "transparent"
                        border.width: model.today && !isSelected ? 1 : 0
                        border.color: Colors.fg

                        Text {
                            anchors.centerIn: parent
                            text: model.day
                            color: parent.isSelected ? "#000000" : Colors.fg
                            opacity: model.month === monthGrid.month ? 1.0 : 0.35
                            font.family: model.today || parent.isSelected ? "Satoshi Medium" : "Satoshi"
                            font.pixelSize: 13
                        }
                    }

                    onClicked: date => {
                        root.selectedDate = date;
                        root.currentMonth = date.getMonth();
                        root.currentYear = date.getFullYear();
                    }
                }
            }
        }
    }
}
