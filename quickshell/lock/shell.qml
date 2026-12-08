import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland

// Session-lock entry point.
//
// The lock is deliberately dumb about where things come from: it resolves the
// wallpaper path and the charge-limit flag exactly once, at start, and hands
// both to LockSurface as plain inputs. No polling loop, no watcher, no sudo.
ShellRoot {
    id: root

    // What the wallpaper chain resolved to (the real image on disk).
    property string source: ""

    // What LockSurface actually renders: the cache when it is fresh, otherwise
    // the source. "" means nothing could be resolved -> black surface.
    property string wallpaper: ""

    // Charge limit. Read once from the ideapad driver; see conservationQuery.
    // False means "show percentage only", never a wrong charge state.
    property bool limitOn: false

    // Cache size. The cache filename encodes WxH, so a panel of a different
    // size simply finds no cache and uses the source instead of being served a
    // wrong-sized image. screens is populated by the time Component.onCompleted
    // runs (measured), and this is only read when the query finishes later.
    readonly property int cacheWidth: Quickshell.screens.length > 0
                                      ? Math.round(Quickshell.screens[0].width) : 1920
    readonly property int cacheHeight: Quickshell.screens.length > 0
                                       ? Math.round(Quickshell.screens[0].height) : 1080

    // Regenerator lives next to this file. resolvedUrl turns the relative name
    // into an absolute path, and the file:// prefix is stripped so the shell
    // receives a plain path. It is passed as an argv entry, never spliced into
    // a shell string.
    readonly property string regenScript:
        Qt.resolvedUrl("make-lock-wallpaper.sh").toString().replace(/^file:\/\//, "")

    // Decide cache-vs-source. Args are positional ($1..$4), so no path ever
    // crosses into the script text. Prints the path to use; spawns the
    // regenerator detached when the cache is absent or older than the source.
    // Paths here are real filesystem paths; LockSurface does the URL escaping.
    readonly property string cacheScript:
        "src=$1; w=$2; h=$3; regen=$4; " +
        "[ -r \"$src\" ] || exit 0; " +
        "d=\"${XDG_CACHE_HOME:-$HOME/.cache}/quickshell/lock\"; " +
        "k=$(printf '%s' \"$src\" | sha1sum | cut -c1-12); " +
        "c=\"$d/wallpaper-${k}-${w}x${h}.jpg\"; " +
        "if [ -s \"$c\" ] && [ \"$c\" -nt \"$src\" ]; then " +
        "  printf '%s' \"$c\"; " +
        "else " +
        "  printf '%s' \"$src\"; " +
        "  [ -x \"$regen\" ] && setsid \"$regen\" \"$src\" \"$w\" \"$h\" >/dev/null 2>&1 & " +
        "fi; " +
        "exit 0"

    // ---- wallpaper: what is actually on screen, then what was configured ----
    // awww query is preferred because it reports the image really displayed,
    // not the preference in a state file, so a manual switch is picked up
    // without the lock needing to know who made it. state.json is the fallback
    // for when the daemon is not answering. Both empty -> "" -> black surface.
    Process {
        id: wallpaperQuery
        // The ';' separators are load-bearing: without them adjacent string
        // concatenation produces a shell syntax error, and the Process then
        // succeeds with empty output — silently the black-screen case.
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
                root.source = text.trim()
                // Only ask about a cache when there is a real image to compare.
                if (root.source !== "")
                    cacheDecision.running = true
            }
        }
    }

    // One extra short-lived process, not a loop: it answers once and exits.
    Process {
        id: cacheDecision
        command: ["sh", "-c", root.cacheScript, "sh", root.source,
                  String(root.cacheWidth), String(root.cacheHeight),
                  root.regenScript]
        running: false

        stdout: StdioCollector {
            onStreamFinished: root.wallpaper = text.trim()
        }
    }

    // ---- charge limit: one read, no watcher ----
    // Globbed under the driver rather than hardcoding VPC2004:00, so this
    // survives a firmware rename. The */conservation_mode suffix also skips the
    // sibling module/ directory that lives in the same driver folder. If the
    // file is absent (non-Lenovo, module not loaded) this prints nothing and
    // limitOn stays false.
    Process {
        id: conservationQuery
        command: ["sh", "-c",
            "for f in /sys/bus/platform/drivers/ideapad_acpi/*/conservation_mode; do " +
            "[ -r \"$f\" ] && { cat \"$f\"; break; }; done"]
        running: true

        stdout: StdioCollector {
            onStreamFinished: root.limitOn = text.trim() === "1"
        }
    }

    LockContext {
        id: ctx
        onUnlocked: {
            lock.locked = false
            Qt.quit()
        }
    }

    WlSessionLock {
        id: lock
        locked: true

        WlSessionLockSurface {
            LockSurface {
                anchors.fill: parent
                context: ctx
                wallpaper: root.wallpaper
                limitOn: root.limitOn
            }
        }
    }
}
