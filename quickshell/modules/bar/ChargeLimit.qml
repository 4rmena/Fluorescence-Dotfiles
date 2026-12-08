import QtQuick
import Quickshell
import Quickshell.Io

// Charge limit (ideapad conservation mode), split out of Bar.qml.
//
// sysfs has no change notification and FileView.watchChanges does not fire for
// it, so the value is re-read on plug/unplug, on focus change, and after a
// toggle — the owner wires those three events to reload()/set(). The lock must
// never run this (no sudo there), which is why it lives with the bar and is
// passed around as a plain boolean.
Scope {
    id: root

    property string conservationPath:
        "/sys/bus/platform/drivers/ideapad_acpi/VPC2004:00/conservation_mode"
    property var chargeLimitCmd: ["sudo", "-n", "/usr/local/bin/charge-limit"]

    // False means "show percentage only", never a wrong charge state.
    property bool limitOn: false

    function reload() {
        limitFile.reload()
    }

    // `on` is the state to reach, not the current one.
    function set(on) {
        limitSet.command = root.chargeLimitCmd.concat(on ? "on" : "off")
        limitSet.running = true
    }

    FileView {
        id: limitFile
        path: root.conservationPath
        onLoaded: root.limitOn = text().trim() === "1"
    }

    Process {
        id: limitSet
        onExited: limitFile.reload()
    }
}
