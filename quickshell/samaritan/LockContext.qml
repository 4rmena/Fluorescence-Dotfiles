import Quickshell
import Quickshell.Services.Pam

Scope {
    id: root

    signal unlocked()
    signal unlockAnimationRequested()
    signal unlockAnimationFinished()

    property string currentText: ""
    property bool unlockInProgress: false
    property bool showFailure: false

    onCurrentTextChanged: showFailure = false

    function tryUnlock() {
        if (currentText.length === 0 || unlockInProgress)
            return

        unlockInProgress = true
        
	if (!pam.start()) {
		unlockInProgress = false
		showFailure = true
	}
    }

    PamContext {
        id: pam

        // This service file is shipped in ./pam/password.conf.
        configDirectory: "pam"
        config: "password.conf"

        onPamMessage: {
            if (pam.responseRequired)
                pam.respond(root.currentText)
        }

        onCompleted: result => {
            if (result == PamResult.Success) {
                root.unlockAnimationRequested()
            } else {
                root.currentText = ""
                root.showFailure = true
            }

            root.unlockInProgress = false
        }
    }
}
