pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Services.Notifications

Singleton {
    id: root

    property bool centerOpen: false

    property alias activeNotifications: server.trackedNotifications
    property alias historyModel: notifsHistory

    NotificationServer {
        id: server
        actionsSupported: true
        bodySupported: true

        onNotification: notification => {
            notification.tracked = true;

            notifsHistory.insert(0, {
                "summary": notification.summary,
                "body": notification.body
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
