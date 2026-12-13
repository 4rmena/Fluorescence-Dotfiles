pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland

QtObject {
    id: root

    readonly property var specialNames: ["music", "communication", "sysmon"]
    readonly property var specialLabels: ({
        music: "Music",
        communication: "Communication",
        sysmon: "System"
    })

    property var winRecords: ({})
    property string focusedAddress: ""
    property int normalFocusedId: 1
    property string normalFocusedName: "1"
    property string activeSpecialName: ""

    readonly property var occupiedNormal: {
        const out = new Set()
        for (const address in winRecords) {
            const record = winRecords[address]
            if (!record || !record.ws || record.ws.startsWith("special:"))
                continue
            out.add(record.ws)
        }
        return out
    }

    readonly property var occupiedSpecial: {
        const out = new Set()
        for (const address in winRecords) {
            const record = winRecords[address]
            if (!record || !record.ws)
                continue
            for (const name of specialNames) {
                if (record.ws === "special:" + name)
                    out.add(name)
            }
        }
        return out
    }

    function recordOf(address) {
        return address !== "" && winRecords[address]
            ? winRecords[address]
            : null
    }

    function windowsOn(workspaceName) {
        const out = []
        for (const address in winRecords) {
            const record = winRecords[address]
            if (record && record.ws === workspaceName)
                out.push(address)
        }
        return out
    }

    function seedWindowRecords(json) {
        let list = []
        try {
            list = JSON.parse(json)
        } catch (error) {
            console.warn("HyprState: could not seed clients: " + error)
            return
        }

        const next = Object.assign({}, winRecords)
        for (const client of list) {
            if (!client || !client.address)
                continue
            const address = String(client.address).replace(/^0x/, "")
            if (next[address])
                continue

            const workspace = client.workspace || {}
            next[address] = {
                cls: client.class || "",
                title: String(client.title || ""),
                ws: String(workspace.name || workspace.id || "")
            }
        }
        winRecords = next
    }

    function putWindowRecord(address, workspace, cls, title) {
        const next = Object.assign({}, winRecords)
        next[address] = {
            cls: cls || "",
            title: title || "",
            ws: String(workspace)
        }
        winRecords = next
    }

    function dropWindowRecord(address) {
        if (!winRecords[address])
            return
        const next = Object.assign({}, winRecords)
        delete next[address]
        winRecords = next
    }

    function moveWindowRecord(address, workspace) {
        const record = winRecords[address]
        if (!record)
            return
        const next = Object.assign({}, winRecords)
        next[address] = {
            cls: record.cls,
            title: record.title,
            ws: String(workspace)
        }
        winRecords = next
    }

    function updateWindowTitle(address, title) {
        const record = winRecords[address]
        if (!record)
            return
        const next = Object.assign({}, winRecords)
        next[address] = {
            cls: record.cls,
            title: String(title),
            ws: record.ws
        }
        winRecords = next
    }

    function syncFocusedWorkspace() {
        const workspace = Hyprland.focusedWorkspace
        if (!workspace)
            return
        if (workspace.id > 0)
            normalFocusedId = workspace.id
        normalFocusedName = workspace.name
            ? String(workspace.name)
            : String(workspace.id)
    }

    Connections {
        id: hyprConnections
        target: Hyprland

        function onRawEvent(event) {
            if (event.name === "activespecial") {
                const comma = event.data.indexOf(",")
                activeSpecialName = comma < 0
                    ? event.data.trim()
                    : event.data.slice(0, comma).trim()
                return
            }

            if (event.name === "workspace" || event.name === "workspacev2") {
                syncFocusedWorkspace()
                return
            }

            if (event.name === "activewindowv2") {
                focusedAddress = event.data.trim()
                return
            }

            if (event.name === "activewindow") {
                if (event.data.startsWith(","))
                    focusedAddress = ""
                return
            }

            if (event.name === "openwindow") {
                const parts = event.data.split(",")
                if (parts.length < 4)
                    return
                putWindowRecord(
                    parts[0].trim(),
                    parts[1].trim(),
                    parts[2].trim(),
                    parts.slice(3).join(","))
                return
            }

            if (event.name === "closewindow") {
                dropWindowRecord(event.data.trim())
                return
            }

            if (event.name === "movewindow" || event.name === "movewindowv2") {
                const parts = event.data.split(",")
                if (parts.length >= 2)
                    moveWindowRecord(parts[0].trim(), parts[parts.length - 1].trim())
                return
            }

            if (event.name === "windowtitlev2") {
                const comma = event.data.indexOf(",")
                if (comma > 0)
                    updateWindowTitle(
                        event.data.slice(0, comma).trim(),
                        event.data.slice(comma + 1))
            }
        }
    }

    Component.onCompleted: {
        const workspace = Hyprland.focusedWorkspace
        if (workspace) {
            if (workspace.id > 0)
                normalFocusedId = workspace.id
            normalFocusedName = workspace.name
                ? String(workspace.name)
                : String(workspace.id)
        }

        const monitor = Hyprland.focusedMonitor
        const special = monitor && monitor.lastIpcObject
            ? (monitor.lastIpcObject.specialWorkspace || {})
            : {}
        activeSpecialName = special.name || ""
    }

    property Process clientsSeed: Process {
        command: ["hyprctl", "clients", "-j"]
        running: true
        stdout: StdioCollector {
            onStreamFinished: root.seedWindowRecords(text)
        }
    }
}
