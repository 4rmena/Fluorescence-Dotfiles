pragma Singleton

import QtQuick
import Quickshell.Hyprland
import Quickshell.Io

// Hyprland's own animation timing, read at runtime.
//
// The overview's window flight is meant to feel like the rest of the desktop,
// so its duration and curve are not chosen here: they come from the animation
// Hyprland is actually running. `hyprctl -j animations` answers with the
// resolved config - the two arrays are the leaves and the bezier definitions -
// which is why nothing parses hypr/modules/animations.lua. Re-reading on
// Hyprland's `configreloaded` event means editing that file and reloading
// updates the shell without a restart.
//
// Two facts about the values, both measured rather than assumed:
//
//  * speed is deciseconds. hyprutils computes progress as
//    (elapsed_ms / 100) / speed, so a speed of 3.5 is 350 ms, not 3.5 ms.
//  * a bezier here is a CSS cubic-bezier: the curve runs from (0,0) through
//    the two configured control points to (1,1).
//
// QML spells that as Easing.BezierSpline with a SIX number list - control 1,
// control 2, endpoint - and the endpoint must be 1,1. Four numbers is not an
// error: it loads, lints and silently runs linear, which is why curve() always
// appends the endpoint and why the length is checked before returning.
//
// Leaves that are not configured report overridden: false with speed 0 and an
// empty bezier, and inherit from their parent in Hyprland's tree, so resolve()
// walks leaf -> parent -> global instead of trusting one entry.
QtObject {
    id: root

    // Used only when Hyprland cannot be read at all (no compositor, IPC
    // failure, a future JSON shape). These are the numbers the overview flew
    // with before this file existed, so the failure mode is the old look
    // rather than an instant cut or a guess.
    readonly property int fallbackDuration: 240
    readonly property var fallbackCurve: [0.215, 0.61, 0.355, 1.0, 1.0, 1.0] // OutCubic

    property var leaves: ({})
    property var beziers: ({})
    // False until the first successful read, so callers can tell "no data yet"
    // from "Hyprland says zero".
    property bool available: false

    // The animation tree from Hyprland's own AnimationTree; anything not listed
    // hangs directly off global.
    readonly property var parents: ({
        windowsIn: "windows",
        windowsOut: "windows",
        windowsMove: "windows",
        layersIn: "layers",
        layersOut: "layers",
        fadeIn: "fade",
        fadeOut: "fade",
        fadeSwitch: "fade",
        fadeShadow: "fade",
        fadeGlow: "fade",
        fadeDim: "fade",
        fadeLayers: "fade",
        fadeLayersIn: "fadeLayers",
        fadeLayersOut: "fadeLayers",
        fadePopups: "fade",
        fadePopupsIn: "fadePopups",
        fadePopupsOut: "fadePopups",
        fadeDpms: "fade",
        workspacesIn: "workspaces",
        workspacesOut: "workspaces",
        specialWorkspaceIn: "specialWorkspace",
        specialWorkspaceOut: "specialWorkspace",
        specialWorkspace: "workspaces"
    })

    // The override that applies to a leaf: its own if it was configured, else
    // the nearest ancestor that was. Global is always configured in practice,
    // but the loop stops rather than trusting that.
    function resolve(name) {
        let current = String(name)
        for (let depth = 0; depth < 8 && current !== ""; ++depth) {
            const leaf = leaves[current]
            if (leaf && leaf.overridden)
                return leaf
            current = parents[current] || (current === "global" ? "" : "global")
        }
        return leaves["global"] || null
    }

    // Milliseconds. A disabled animation is 0, not the fallback: Hyprland would
    // not animate at all, and matching that is the point.
    function duration(name) {
        const leaf = resolve(name)
        if (!leaf)
            return fallbackDuration
        if (leaf.enabled === 0 || leaf.enabled === false)
            return 0
        if (!(leaf.speed > 0))
            return fallbackDuration
        return Math.round(leaf.speed * 100)
    }

    // Six numbers for Easing.BezierSpline, or the fallback curve when the leaf
    // names a bezier this build does not know.
    function curve(name) {
        const leaf = resolve(name)
        const points = leaf && leaf.bezier ? beziers[String(leaf.bezier)] : null
        if (!points || !(points.length === 4))
            return fallbackCurve
        return [points[0], points[1], points[2], points[3], 1.0, 1.0]
    }

    function refresh() {
        if (query.running)
            return
        query.running = true
    }

    function apply(json) {
        let data
        try {
            data = JSON.parse(json)
        } catch (error) {
            console.warn("Motion: unable to parse Hyprland animations: " + error)
            return
        }
        if (!Array.isArray(data) || data.length < 2 || !Array.isArray(data[0])
                || !Array.isArray(data[1])) {
            console.warn("Motion: unexpected Hyprland animations payload")
            return
        }

        const nextLeaves = ({})
        for (const leaf of data[0]) {
            if (!leaf || !leaf.name)
                continue
            nextLeaves[String(leaf.name)] = {
                overridden: leaf.overridden === true || leaf.overridden === 1,
                enabled: leaf.enabled === true || leaf.enabled === 1,
                speed: Number(leaf.speed) || 0,
                bezier: String(leaf.bezier || "")
            }
        }

        const nextBeziers = ({})
        for (const bezier of data[1]) {
            if (!bezier || !bezier.name)
                continue
            nextBeziers[String(bezier.name)] = [
                Number(bezier.X0) || 0,
                Number(bezier.Y0) || 0,
                Number(bezier.X1) || 0,
                Number(bezier.Y1) || 0
            ]
        }

        leaves = nextLeaves
        beziers = nextBeziers
        available = true
    }

    property Process query: Process {
        command: ["hyprctl", "-j", "animations"]
        running: true
        stdout: StdioCollector {
            onStreamFinished: root.apply(text)
        }
    }

    // Hyprland rewrites its animation state on every reload, including the
    // automatic ones a config edit triggers.
    property Connections hyprlandEvents: Connections {
        target: Hyprland

        function onRawEvent(event) {
            if (event.name === "configreloaded")
                root.refresh()
        }
    }
}
