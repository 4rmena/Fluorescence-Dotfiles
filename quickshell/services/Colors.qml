pragma Singleton
import QtQuick

// One owner for the shell's text colours.
//
// The bar reads this through services/qmldir as `Colors`. The name matters:
// `Palette` is a reserved QML value type and silently shadows a singleton of
// that name (measured: every property read back undefined), so a prettier name
// than this one is not free — check for a collision first.
//
// The lock is launched as its own Quickshell config root, and a root's parent
// directory is outside the virtual qs:@/qs/ tree, so `import "../services"`
// there resolves but every property reads undefined (measured). It therefore
// reaches this file through lock/shared/: a symlink back here plus a one-line
// qmldir, imported as `Shared`. Two things that do NOT work, both measured:
//
//   * a qmldir in lock/ itself — it disables implicit type resolution, and
//     LockContext stops existing ("LockContext is not a type");
//   * a plain relative import of this directory — silently undefined.
//
// The subdirectory is safe because its qmldir governs only the files inside it.
QtObject {
    readonly property color fg:    "#ffffff"   // active / on
    readonly property color fgMid: "#b5b5b5"   // occupied / idle / placeholder
    readonly property color fgDim: "#707070"   // off / empty
}
