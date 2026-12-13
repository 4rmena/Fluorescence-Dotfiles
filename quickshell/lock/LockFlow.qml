import QtQuick

// Release sequencing for the lock: the state machine, the exit window, and the
// watchdog that guarantees an authenticated unlock still releases.
//
// This lives outside shell.qml so the preview harness can drive the exact same
// code without a WlSessionLock. Anything that ran only in shell.qml could not
// be observed until a real lock, and the guardrails forbid automating one.
//
//   mapped -> entering -> ready -> unlocking -> released
//                  ^        |         |
//                  |        v         |   wrong password: text swap, stays ready
//                  +--- (input never blocked)
Item {
    id: flow

    // mapped: surface up, nothing shown yet
    // entering: staged entrance running, input already accepted
    // ready: idle, waiting for a password
    // unlocking: exit fade running, watchdog armed
    // released: session released, process exits
    property string phase: "mapped"

    // From docs/LOCK-MORPH.md. An authenticated unlock always wins: if the
    // animation has not finished by then, release anyway. A skipped animation is
    // a cosmetic loss; a lock stuck on screen is not.
    property int watchdogMs: 1200

    signal entranceStarted()
    signal exitStarted()
    signal releaseRequested()

    function beginEntrance() {
        if (phase !== "mapped")
            return
        phase = "entering"
        entranceStarted()
    }

    // Safe from entering or ready, and safe to call twice: PAM can finish while
    // the entrance is still running (spec open check 4).
    function beginExit() {
        if (phase === "unlocking" || phase === "released")
            return
        phase = "unlocking"
        exitStarted()
        // restart, not start: a second call must not extend the deadline
        watchdog.restart()
    }

    // The only normal route out. Called when the visual fade ends.
    function finishExit() {
        if (phase === "unlocking")
            release()
    }

    // Entrance is over; the lock is idle and waiting. Nothing is blocked in
    // entering, so this is bookkeeping rather than a gate.
    function finishEntrance() {
        if (phase === "entering")
            phase = "ready"
    }

    function release() {
        if (phase === "released")
            return
        phase = "released"
        watchdog.stop()
        releaseRequested()
    }

    Timer {
        id: watchdog
        interval: flow.watchdogMs
        repeat: false
        onTriggered: flow.release()
    }
}
