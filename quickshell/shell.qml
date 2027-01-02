//@ pragma IconTheme Papirus-Dark

import QtQuick
import Quickshell
import "modules"
import "modules/bar"
import "modules/overview"
import "modules/settings"
import "modules/notifications"

ShellRoot {
    Bar {}
    Overview {}
    WallpaperPicker {}
    Settings {}
    Notifications {}
    NotificationCenter {}
}
