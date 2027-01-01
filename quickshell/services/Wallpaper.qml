pragma Singleton
import QtQuick
import Quickshell.Io

// The image the compositor is actually displaying, resolved once.
//
// The overview needs it because a preview draws each window's capture at the
// opacity Hyprland draws the real window (70%, from the rule in
// hypr/modules/rules.lua). A capture is fully opaque, so that 70% composites
// over whatever the preview puts behind it - and a flat tile colour is not what
// the desktop composites over. With the wallpaper behind the windows the two
// match without special-casing anything.
//
// `awww query` is preferred over any configured path because it reports the
// image really on screen, so a wallpaper switched by a keybind is picked up
// without this having to know who switched it. `state.json` is the fallback for
// when the daemon is not answering; both empty means "" and the previews keep
// their plain background.
//
// One query, no polling: the overview re-reads nothing at open, because the
// wallpaper is a single image that a surface cannot change behind us. A switch
// that happens while the overview is closed is picked up by the next start.
QtObject {
    id: root

    // Path on disk, without a URL scheme. "" until the query answers.
    property string path: ""

    // Named `url` because that is what callers hand to an Image; the conversion
    // helper below is `toUrl` rather than `url`, since a property and a function
    // cannot share a name - the property wins and the call fails with
    // "Property 'url' ... is not a function" (measured).
    readonly property string url: root.path === "" ? "" : root.toUrl(root.path)

    // A keybind can change the wallpaper while the shell runs. `awww` has no
    // event stream we can subscribe to, so this asks again whenever the
    // overview opens - one short-lived process per open, which is the same
    // order as the `hyprctl clients` query the flight already makes.
    function refresh() {
        if (!query.running)
            query.running = true
    }

    Component.onCompleted: refresh()

    // The ';' separators are load-bearing: without them adjacent string
    // concatenation produces a shell syntax error, and the Process then
    // succeeds with empty output - silently the no-wallpaper case.
    property Process query: Process {
        command: ["sh", "-c",
            "p=$(awww query 2>/dev/null | sed -n 's/.*image: //p' | head -1); " +
            "if [ -z \"$p\" ] || [ ! -r \"$p\" ]; then " +
            "s=\"${XDG_STATE_HOME:-$HOME/.local/state}/43pr/state.json\"; " +
            "[ -r \"$s\" ] && p=$(jq -r '.wallpaper // empty' \"$s\" 2>/dev/null); " +
            "fi; " +
            "[ -n \"$p\" ] && [ -r \"$p\" ] && printf '%s' \"$p\""]
        running: true

        stdout: StdioCollector {
            onStreamFinished: {
                const found = text.trim()
                if (found !== "")
                    root.path = found
            }
        }
    }

    // Path -> image URL. The lock's shared/WallpaperUrl does the same job and
    // documents the reasoning; both callers need the identical string, because
    // Qt's pixmap cache is keyed on it, and "#", "?" and "%" in a filename each
    // make the image fail to load silently without this. Percent first, or the
    // %23 inserted for "#" would be escaped again. Qt.resolvedUrl and encodeURI
    // both leave these characters untouched (measured).
    function toUrl(imagePath) {
        return "file://" + imagePath
            .replace(/%/g, "%25")
            .replace(/#/g, "%23")
            .replace(/\?/g, "%3F")
    }
}
