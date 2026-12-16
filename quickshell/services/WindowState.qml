pragma Singleton

import QtQuick
import Quickshell.Io
import Quickshell.Hyprland

QtObject {
    id: root

    readonly property var specialNames: ["music", "sysmon", "communication"]
    readonly property var specialLabels: ({
        music: "Music",
        sysmon: "System",
        communication: "Communication"
    })

    property var records: ({})
    // True once the startup `hyprctl clients -j` has been applied. Until then an
    // empty workspace and an empty list are indistinguishable, and the overview
    // would read "no windows" from data that has not arrived.
    property bool seeded: false
    property string focusedAddress: ""
    property string activeSpecialName: ""

    readonly property string focusedWorkspaceName: {
        const workspace = Hyprland.focusedWorkspace
        if (!workspace)
            return ""
        return workspace.name ? String(workspace.name) : String(workspace.id)
    }

    readonly property var occupiedNormal: {
        const names = new Set()
        for (const address in records) {
            const record = records[address]
            if (record && record.ws && !record.ws.startsWith("special:"))
                names.add(record.ws)
        }
        return Array.from(names)
    }

    readonly property var occupiedSpecial: {
        const names = new Set()
        for (const address in records) {
            const record = records[address]
            if (!record || !record.ws)
                continue
            for (const name of specialNames) {
                if (record.ws === "special:" + name)
                    names.add(name)
            }
        }
        return Array.from(names)
    }

    function recordOf(address) {
        return address !== "" && records[address] ? records[address] : null
    }

    function windowsOn(workspaceName) {
        const addresses = []
        for (const address in records) {
            const record = records[address]
            if (record && record.ws === workspaceName)
                addresses.push(address)
        }
        return addresses
    }

    function putRecord(address, workspace, cls, title) {
        const next = Object.assign({}, records)
        next[address] = {
            cls: cls || "",
            title: title || "",
            ws: String(workspace)
        }
        records = next
        seeded = true
    }

    function dropRecord(address) {
        if (!records[address])
            return
        const next = Object.assign({}, records)
        delete next[address]
        records = next
    }

    function moveRecord(address, workspace) {
        const record = records[address]
        if (!record || String(workspace) === record.ws)
            return
        const next = Object.assign({}, records)
        next[address] = {
            cls: record.cls,
            title: record.title,
            ws: String(workspace)
        }
        records = next
    }

    function updateTitle(address, title) {
        const record = records[address]
        if (!record)
            return
        const next = Object.assign({}, records)
        next[address] = {
            cls: record.cls,
            title: String(title),
            ws: record.ws
        }
        records = next
    }

    function seedFromClients(json) {
        let clients
        try {
            clients = JSON.parse(json)
        } catch (error) {
            console.warn("WindowState: unable to parse Hyprland clients: " + error)
            // Nothing will arrive to fix this, so release the wait rather than
            // leaving a caller blocked on a seed that failed.
            seeded = true
            return
        }

        const next = Object.assign({}, records)
        for (const client of clients) {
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
        records = next
    }

    property Connections hyprlandEvents: Connections {
        target: Hyprland

        function onRawEvent(event) {
            if (event.name === "activespecial") {
                const comma = event.data.indexOf(",")
                root.activeSpecialName = comma < 0
                    ? event.data.trim()
                    : event.data.slice(0, comma).trim()
            } else if (event.name === "activewindowv2") {
                root.focusedAddress = event.data.trim()
            } else if (event.name === "activewindow") {
                if (event.data.startsWith(","))
                    root.focusedAddress = ""
            } else if (event.name === "openwindow") {
                const parts = event.data.split(",")
                if (parts.length >= 4) {
                    root.putRecord(
                        parts[0].trim(),
                        parts[1].trim(),
                        parts[2].trim(),
                        parts.slice(3).join(","))
                }
            } else if (event.name === "closewindow") {
                root.dropRecord(event.data.trim())
            } else if (event.name === "movewindow" ||
                       event.name === "movewindowv2") {
                const parts = event.data.split(",")
                if (parts.length >= 2)
                    root.moveRecord(parts[0].trim(), parts[parts.length - 1].trim())
            } else if (event.name === "windowtitlev2") {
                const comma = event.data.indexOf(",")
                if (comma > 0) {
                    root.updateTitle(
                        event.data.slice(0, comma).trim(),
                        event.data.slice(comma + 1))
                }
            }
        }
    }

    // Which special is showing is seeded by a query, not by the cached monitor
    // object. `lastIpcObject` is a snapshot taken on a monitor event and it is
    // empty this early in startup, so a shell that started while a special was
    // already open believed no special was showing - and the overview drew the
    // current workspace without the windows that were on screen above it. The
    // event below covers every later toggle; this covers the state at launch.
    property Process specialSeed: Process {
        command: ["hyprctl", "monitors", "-j"]
        running: true
        stdout: StdioCollector {
            onStreamFinished: root.seedActiveSpecial(text)
        }
    }

    function seedActiveSpecial(json) {
        let monitors
        try {
            monitors = JSON.parse(json)
        } catch (error) {
            console.warn("WindowState: unable to parse Hyprland monitors: " + error)
            return
        }
        for (const monitor of monitors) {
            const special = monitor && monitor.specialWorkspace
                ? monitor.specialWorkspace
                : {}
            const name = String(special.name || "")
            // A name is "special:music"; the event carries the same form.
            activeSpecialName = name
            if (name !== "")
                return
        }
    }

    property Process clientsSeed: Process {
        command: ["hyprctl", "clients", "-j"]
        running: true
        stdout: StdioCollector {
            onStreamFinished: root.seedFromClients(text)
        }
    }
}
