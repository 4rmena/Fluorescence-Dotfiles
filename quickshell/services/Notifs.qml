pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Services.Notifications
import Quickshell.Services.UPower

Singleton {
    id: root

    readonly property var bat: UPower.displayDevice
    readonly property int percent: Math.round(bat.percentage * 100)
    readonly property int minutesLeft: Math.round(bat.timeToEmpty / 60)
    readonly property int lowLimit: 15
    readonly property bool batteryLow: bat.ready && UPower.onBattery && percent <= lowLimit
    readonly property string lowMessage: minutesLeft > 0 ? minutesLeft + " min left" : percent + "% remaining"

    onBatteryLowChanged: {
        if (batteryLow) {
            Quickshell.execDetached(["notify-send", "-u", "critical", "-i", "battery-caution", "Low on Charge", lowMessage]);
        }
    }

    property bool centerOpen: false

    property alias activeNotifications: server.trackedNotifications
    property alias historyModel: notifsHistory

    NotificationServer {
        id: server
        actionsSupported: true
        bodySupported: true
        imageSupported: true

        onNotification: notification => {
            notification.tracked = true;

            notifsHistory.insert(0, {
                "summary": notification.summary,
                "body": notification.body,
                "appIcon": notification.appIcon ?? "",
                "image": notification.image ?? ""
            });

            const soundDir = Quickshell.env("HOME") + "/.config/quickshell/assets/sounds/";
            const soundFile = notification.urgency === NotificationUrgency.Critical ? soundDir + "critical.mp3" : soundDir + "normal.mp3";

            Quickshell.execDetached(["pw-play", soundFile]);
        }
    }

    ListModel {
        id: notifsHistory
    }
}
