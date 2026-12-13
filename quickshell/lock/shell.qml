import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import "shared" as Shared

// Session-lock entry point.
//
// The lock is deliberately dumb about where things come from: it resolves the
// wallpaper path, the charge-limit flag and one compositor option exactly once,
// at start, and hands the results to LockSurface as plain inputs. No polling
// loop, no watcher, no sudo.
ShellRoot {
    id: root

    // What the wallpaper chain resolved to (the real image on disk).
    property string source: ""

    // What LockSurface actually renders: the cache when it is fresh, otherwise
    // the source. "" means nothing could be resolved -> black surface.
    property string wallpaper: ""

    // The escaped image URL. Built here rather than in LockSurface so the
    // pre-decode below and the surface request exactly the same string; see
    // shared/WallpaperUrl.qml.
    readonly property string wallpaperUrl: Shared.WallpaperUrl.url(root.wallpaper)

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
                if (root.source !== "") {
                    cacheDecision.running = true
                } else {
                    // Nothing found: the chain is over, and there is no image to
                    // wait for.
                    root.resolutionDone = true
                }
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
            onStreamFinished: {
                root.wallpaper = text.trim()
                root.resolutionDone = true
            }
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

    // ---- live backdrop ---------------------------------------------------------
    // misc:session_lock_xray keeps the compositor drawing the desktop under the
    // lock surface. Without it there is nothing behind a translucent surface but
    // black, so the crossfade in LockSurface would fade in from black instead of
    // from the desktop. Read once, and only a literal true enables it: any other
    // answer, a missing hyprctl, or a different compositor leaves the lock on the
    // opaque path it used before.
    property bool xrayOn: false
    property bool xrayDone: false

    Process {
        id: xrayQuery
        command: ["hyprctl", "getoption", "misc:session_lock_xray", "-j"]
        running: true

        stdout: StdioCollector {
            onStreamFinished: {
                // {"option": "...", "bool": false, "set": false}
                root.xrayOn = text.indexOf('"bool":true') >= 0
                             || text.indexOf('"bool": true') >= 0
                root.xrayDone = true
            }
        }
    }

    // hyprctl missing or hung must not delay the lock: after 400 ms the answer
    // counts as "no", which is the opaque path.
    Timer {
        interval: 400
        repeat: false
        running: true
        onTriggered: root.xrayDone = true
    }

    // Release sequencing: entrance bookkeeping, the exit fade window and the
    // 1200 ms watchdog. Kept in LockFlow so preview.qml runs the same code.
    LockFlow {
        id: flow
        onReleaseRequested: {
            lock.locked = false
            Qt.quit()
        }
    }

    LockContext {
        id: ctx
        // Begin the fade, not the release: the surface reports back when its
        // content has actually finished leaving, and the watchdog bounds it.
        onUnlocked: flow.beginExit()
    }

    // A visible surface that never reports secure must still show its content;
    // otherwise a semantic change upstream would leave a blank wallpaper-only
    // lock. 150 ms gives the secure signal time to arrive first.
    //
    // surfaceVisible, not `lockSurface.visible`: the surface is declared inside
    // WlSessionLock's default property, which is a Component, so its id is not
    // visible out here. Referencing it threw "ReferenceError: lockSurface is not
    // defined" and left this fallback dead — the entrance then depended entirely
    // on secure arriving.
    property bool surfaceVisible: false
    // Set once, by a handler: secure, the visible fallback, or the post-engage
    // backstop. Never bind this to `.visible` — that property is backed by
    // QWindow::isVisible, and reading it inside a binding re-enters while the
    // window is being shown. Measured: it recursed until the stack overflowed
    // (SIGSEGV with QWindow::isVisible at the top of the trace), qs exited, and
    // lock.sh fell back to samaritan.
    property bool surfacePresented: false
    Timer {
        interval: 150
        repeat: false
        running: root.surfaceVisible && flow.phase === "mapped"
        onTriggered: {
            root.surfacePresented = true
            flow.beginEntrance()
        }
    }

    // Last resort so the crossfade can never be missed: if neither secure nor
    // the visible fallback arrives, start it anyway a beat after engaging. A
    // crossfade that begins slightly late is invisible; one that never begins
    // would leave the lock showing the live desktop.
    Timer {
        id: presentedBackstop
        interval: 600
        repeat: false
        running: false
        onTriggered: root.surfacePresented = true
    }

    WlSessionLock {
        // Engagement is set imperatively; see onEngageLockChanged at the end of
        // this file, which is also where the comment explains why it lives there
        // and not in this block.
        id: lock

        // The spec's trigger. secureStateChanged is this build's notify signal,
        // and the compositor sends it only after every output has rendered a
        // lock frame — so this is also the moment the lock is first on screen,
        // which is when the crossfade must begin.
        onSecureStateChanged: {
            if (!lock.secure)
                return
            root.surfacePresented = true
            flow.beginEntrance()
        }

        WlSessionLockSurface {
            id: lockSurface
            // Latch, never a binding: `visible` is backed by QWindow::isVisible,
            // and reading it from inside a property binding re-enters while the
            // window is being shown. Measured: `presented: lockSurface.visible`
            // recursed until the stack overflowed (SIGSEGV in
            // QQmlBoundSignalExpression::evaluate with QWindow::isVisible at the
            // top), which made qs exit and lock.sh fall back to samaritan. A
            // handler is called once per change and does not re-enter; the
            // surfaceVisible assignment here ran in the lock that engaged.
            onVisibleChanged: {
                root.surfaceVisible = visible
                if (visible)
                    root.surfacePresented = true
            }

            // The window's clear colour, separate from LockSurface's own. It
            // defaults to white, and during a crossfade the QML root is
            // translucent all the way down — so leaving this alone would put the
            // white back on screen, exactly the flash that the root's black was
            // fixing. Transparent only when the desktop is genuinely behind it;
            // black otherwise, so nothing can show through a lock that has no
            // wallpaper.
            color: root.liveBackdrop ? "transparent" : "#000000"

            LockSurface {
                anchors.fill: parent
                entering: flow.phase === "entering"
                exiting:  flow.phase === "unlocking"
                context: ctx
                wallpaper: root.wallpaper
                limitOn: root.limitOn
                liveBackdrop: root.liveBackdrop
                // Starts the crossfade. Never read `.visible` here; see the
                // latch above. startBackdrop in LockSurface.qml explains the
                // measurement behind the timing.
                presented: root.surfacePresented
                onEntranceFinished: flow.finishEntrance()
                onExitFadeFinished: flow.finishExit()
            }
        }
    }

    // ---- wallpaper pre-decode -------------------------------------------------
    // Same URL and same sourceSize as LockSurface, so this warms the engine's
    // pixmap cache and the surface's own Image is a cache hit. An Image decodes
    // without being in a window (measured: status Ready with no window).
    Image {
        id: preload
        source: root.wallpaperUrl
        sourceSize: Qt.size(root.cacheWidth, root.cacheHeight)
        asynchronous: false
        cache: true
        visible: false
        // Ready and Error are both "done", but they mean different things to the
        // crossfade: only a decoded image can be faded in over the desktop. An
        // error still engages the lock (a wallpaper that cannot load must not hold
        // it open), with the opaque path.
        //
        // wallReady first: setting wallDecoded is what flips engageLock, and
        // onEngageLockChanged reads both synchronously — measured with the order
        // reversed, liveBackdrop came out false on every lock.
        onStatusChanged: {
            if (status !== Image.Ready && status !== Image.Error)
                return
            root.wallReady = status === Image.Ready
            root.wallDecoded = true
        }
    }

    // Never wait on the image indefinitely: an authenticated lock that refuses
    // to engage is far worse than a visible cut. Also engages once resolution
    // finished and found nothing, where waiting could never help.
    //
    // resolutionDone, not "wallpaper is empty": at startup `wallpaper` is ""
    // like any other failure case, and the query and the cache decision are two
    // separate processes. Testing the empty string alone engaged the lock at
    // 6 ms with nothing to show, in the gap before the path arrived at 75 ms
    // (measured). Only the end of the whole chain means "there is no wallpaper".
    //
    // xrayDone is a conjunct so the crossfade decision is never made on a
    // half-answered question — it is a 10 ms subprocess and a 400 ms backstop —
    // but engageTimeout overrides even that, because engaging must not depend on
    // hyprctl answering at all.
    readonly property bool engageLock:
        (root.wallDecoded
         || (root.resolutionDone && root.wallpaper === "")
         || root.engageTimeout)
        && (root.xrayDone || root.engageTimeout)

    // Engage only once the wallpaper can be painted in the first frame, and
    // decide the crossfade in the same breath.
    //
    // Why the gate: the surface is mapped before its Image has decoded, and
    // until it does the compositor shows the surface's own background.
    // Measured on the real startup path: surface created at 0 ms with an empty
    // path, the path resolved at 41 ms, and the 1920x1080 PNG still decoding at
    // 178 ms — so locking immediately showed ~200 ms of flat background between
    // the desktop and the wallpaper. That was the visible cut. With the gate the
    // desktop stays up a little longer and the lock's first painted frame is the
    // wallpaper itself. The cost is time to cover, not safety: the screen is
    // still covered by the compositor's lock as soon as this flips.
    //
    // Imperative rather than `locked: root.engageLock`, because liveBackdrop has
    // to be decided before any surface exists: the window's own colour depends
    // on it, and QQuickWindow asks for an alpha buffer when that colour is
    // translucent. A surface that changed its mind afterwards would be
    // reconfiguring a live window.
    //
    // This handler must stay on the root. Written inside WlSessionLock it is
    // attached to WlSessionLock instead, which has no such signal — the config
    // then fails to load with "Cannot assign to non-existent property
    // onEngageLockChanged", qs exits 255, and lock.sh falls back to samaritan.
    // That is not hypothetical: it happened on 2026-12-13, and the log line is
    // in /run/user/1000/quickshell/by-id/<id>/log.qslog.
    onEngageLockChanged: {
        if (!root.engageLock)
            return
        root.liveBackdrop = root.xrayOn && root.wallReady
        lock.locked = true
        presentedBackstop.start()
    }

    property bool wallDecoded: false
    // Ready, not just "decoded something". Drives liveBackdrop only.
    property bool wallReady: false
    // Decided once, before the lock engages; see onEngageLockChanged.
    property bool liveBackdrop: false
    property bool resolutionDone: false
    property bool engageTimeout: false
    Timer {
        interval: 900
        running: true
        repeat: false
        onTriggered: root.engageTimeout = true
    }
}
