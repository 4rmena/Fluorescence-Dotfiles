import QtQuick
import Quickshell
import Quickshell.Services.Pam

Scope {
    id: root

    signal unlocked()

    property string currentText: ""
    property bool unlockInProgress: false
    property bool showFailure: false

    // Overridable so a test harness can point at a throwaway PAM config
    // without touching the real one. Production always uses ./pam.
    property string pamDir: "pam"
    property string pamFile: "password.conf"

    // Any edit clears the red state, so the user sees a fresh attempt.
    onCurrentTextChanged: showFailure = false

    function tryUnlock() {
        if (currentText.length === 0 || unlockInProgress)
            return

        unlockInProgress = true

        // start() returns false when PAM cannot even begin. Without this the
        // field would stay disabled and the screen would look frozen.
        if (!pam.start()) {
            unlockInProgress = false
            showFailure = true
        }
    }

    PamContext {
        id: pam
        configDirectory: root.pamDir
        config: root.pamFile

        onPamMessage: {
            if (pam.responseRequired)
                pam.respond(root.currentText)
        }

        onCompleted: result => {
            if (result == PamResult.Success) {
                root.unlocked()
            } else {
                root.currentText = ""
                root.showFailure = true
            }
            root.unlockInProgress = false
        }
    }
}
