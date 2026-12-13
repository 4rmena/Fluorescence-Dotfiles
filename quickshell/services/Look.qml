pragma Singleton
import QtQuick

// One owner for the bar's type sizes.
//
// Sizes are named for the role they play, never derived arithmetically from
// another one ("icon = text + 2"). That kind of expression hides a decision
// inside an operator and breaks silently when the base moves: raising the bar
// from 16 to 18 would produce a 20px icon that nobody chose. At scale 1.0 this
// reproduces the values that used to be scattered across Bar, LeftCluster,
// RightCluster, StatusCluster and WorkspaceNumerals.
//
// To make the bar bigger or smaller, change barScale. Nothing else.
//
// The lock and the now-playing card deliberately do NOT read this file. The
// lock is launched as its own Quickshell config root (lock/shell.qml), and
// Quickshell maps a root's directory into a virtual qs:@/qs/ tree, so a
// relative import that climbs above that root (../services) does not resolve
// there. Those surfaces keep a small named type block of their own instead;
// see LockSurface.qml. Measured, not guessed: importing this from the lock
// produced "ReferenceError: Look is not defined" for every use.
QtObject {
    property real barScale: 0.95

    readonly property int barText:  Math.round(16 * barScale)   // body text
    readonly property int barIcon:  Math.round(18 * barScale)   // wifi, shield
    readonly property int barSmall: Math.round(14 * barScale)   // battery percentage
    readonly property int barLogo:  Math.round(24 * barScale)   // nerd-font logo

    // The bolt and hold glyphs inside the battery cell are sized to that cell's
    // geometry rather than to type, so they live in StatusCluster and do not
    // follow barScale.
}
