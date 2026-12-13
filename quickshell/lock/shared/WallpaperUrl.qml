pragma Singleton
import QtQuick

// Path -> image URL, in one place.
//
// "file://" + path is a URL, not a filename: # and ? start a fragment and a
// query, and a literal % starts a percent-escape. All three make the image fail
// to load SILENTLY (measured: # and ? both give a black surface with only a WARN
// scene line). Percent must be escaped FIRST, otherwise the %23 we just inserted
// would be escaped again into %2523. Qt.resolvedUrl and encodeURI do not help —
// both leave these characters untouched (measured). Space, parens, & and + are
// already safe.
//
// Two callers need this identical string: LockSurface renders it, and shell.qml
// pre-decodes it before the lock engages. Identical matters, because Qt's pixmap
// cache is keyed on the source string.
QtObject {
    function url(path) {
        if (path === "" || path === undefined || path === null)
            return ""
        return "file://" + path
            .replace(/%/g, "%25")
            .replace(/#/g, "%23")
            .replace(/\?/g, "%3F")
    }
}
