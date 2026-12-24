import QtQuick
import Quickshell
import "modules"
import "modules/bar"
import "modules/overview"
import "modules/settings"

ShellRoot {
    Bar {}
    Overview {}
    WallpaperPicker {}
    Settings {}
}
