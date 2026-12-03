pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// Shell-wide settings owned by the Quickshell page.
//
// Persists to state/shell-settings.json (load on start, save 200 ms after any
// change). A missing or malformed file is not an error: the defaults below are
// used and one warning is logged. Everything here has a clamped setter, so a
// hand-edited file cannot put the bar into an impossible state.
//
// `editor` is resolved once at startup, never at click time: a missing editor
// should not be discovered only when someone presses VIEW CONFIGURATION.
QtObject {
    id: root

    // ---- defaults (the single source of truth for a fresh install) ----
    readonly property int defaultBarItemGap: 25
    readonly property string defaultBarDateFormat: "ddd d MMM"
    readonly property int defaultBarWorkspaceCount: 3
    readonly property int defaultDashboardKeepAliveMs: 20000

    // ---- values ----
    property int barItemGap: defaultBarItemGap
    property string barDateFormat: defaultBarDateFormat
    property int barWorkspaceCount: defaultBarWorkspaceCount

    // Which special-workspace labels the bar renders. The four names here must
    // match the `specials` array in Mybar.qml (music/notion/sysmon/communication).
    readonly property var specialNames: ["music", "notion", "sysmon", "communication"]
    property var barSpecials: specialNames.slice()

    property int dashboardKeepAliveMs: defaultDashboardKeepAliveMs

    // ---- editor (resolved from PATH at startup) ----
    property string editor: "xdg-open"

    property bool loaded: false

    // ---- clamps ----
    function clampGap(v)      { return Math.round(Math.max(10, Math.min(40, v))) }
    function clampWsCount(v)  { return v >= 5 ? 5 : 3 }
    function clampAlive(v)    { return Math.round(Math.max(5000, Math.min(120000, v))) }

    // `ddd d MMM` / `d MMM` / `dd/MM`; anything else falls back to the default
    readonly property var dateFormats: ["ddd d MMM", "d MMM", "dd/MM"]
    function clampFormat(s) {
        return root.dateFormats.indexOf(s) >= 0 ? s : root.defaultBarDateFormat
    }

    function setSpecial(name, on) {
        if (root.specialNames.indexOf(name) < 0) return
        const next = root.barSpecials.filter(n => n !== name)
        if (on) next.push(name)
        // keep the canonical order regardless of toggle order
        root.barSpecials = root.specialNames.filter(n => next.indexOf(n) >= 0)
        root.scheduleSave()
    }

    function isSpecialOn(name) {
        return root.barSpecials.indexOf(name) >= 0
    }

    function resetAll() {
        root.barItemGap = root.defaultBarItemGap
        root.barDateFormat = root.defaultBarDateFormat
        root.barWorkspaceCount = root.defaultBarWorkspaceCount
        root.barSpecials = root.specialNames.slice()
        root.dashboardKeepAliveMs = root.defaultDashboardKeepAliveMs
        root.scheduleSave()
    }

    // ---- persistence ----
    function scheduleSave() {
        if (!root.loaded) return
        saveTimer.restart()
    }

    function save() {
        if (!root.dirsReady) return
        settingsFile.setText(JSON.stringify({
            barItemGap: root.barItemGap,
            barDateFormat: root.barDateFormat,
            barWorkspaceCount: root.barWorkspaceCount,
            barSpecials: root.barSpecials,
            dashboardKeepAliveMs: root.dashboardKeepAliveMs
        }, null, 2))
    }

    property bool dirsReady: false

    // Writes use temp+rename, which needs the directory to exist. Create it
    // first; writes before this finishes are dropped and re-run on load.
    property Process mkdir: Process {
        command: ["mkdir", "-p", Quickshell.env("HOME") + "/.config/quickshell/state"]
        running: true
        onExited: {
            root.dirsReady = true
            if (root.loaded) root.scheduleSave()
        }
    }

    property Timer saveTimer: Timer {
        interval: 200
        onTriggered: root.save()
    }

    property FileView settingsFile: FileView {
        path: Quickshell.env("HOME") + "/.config/quickshell/state/shell-settings.json"
        printErrors: false
        blockWrites: true
        onSaveFailed: function (error) { console.warn("ShellSettings: could not save: " + error) }
        onLoaded: root.apply(text())
        onLoadFailed: {
            // no file yet: defaults are already in place
            root.loaded = true
            root.scheduleSave()
        }
    }

    function apply(txt) {
        let warned = false
        try {
            const s = JSON.parse(txt)
            if (typeof s.barItemGap === "number") root.barItemGap = root.clampGap(s.barItemGap)
            if (typeof s.barDateFormat === "string") root.barDateFormat = root.clampFormat(s.barDateFormat)
            if (typeof s.barWorkspaceCount === "number") root.barWorkspaceCount = root.clampWsCount(s.barWorkspaceCount)
            if (Array.isArray(s.barSpecials))
                root.barSpecials = root.specialNames.filter(n => s.barSpecials.indexOf(n) >= 0)
            if (typeof s.dashboardKeepAliveMs === "number") root.dashboardKeepAliveMs = root.clampAlive(s.dashboardKeepAliveMs)
        } catch (e) {
            warned = true
            console.warn("ShellSettings: malformed shell-settings.json, using defaults: " + e)
        }
        root.loaded = true
        // A bad file is silently replaced with a valid one, so the warning above
        // is only ever seen once.
        if (warned) root.scheduleSave()
    }

    // ---- editor resolution ----
    // One pass over the candidates; prints the first one on PATH, else xdg-open.
    // The script never sees user text, so there is nothing to quote.
    property Process editorProbe: Process {
        command: ["sh", "-c",
            "for c in code-oss code codium; do " +
            "command -v \"$c\" >/dev/null 2>&1 && { printf %s \"$c\"; exit 0; }; " +
            "done; printf %s xdg-open"]
        running: true
        stdout: StdioCollector {
            onStreamFinished: {
                const v = text.trim()
                if (v !== "") root.editor = v
            }
        }
    }
}
