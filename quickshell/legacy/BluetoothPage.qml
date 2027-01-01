import QtQuick
import Quickshell
import Quickshell.Bluetooth
import "../"

// Bluetooth page (Quickshell.Bluetooth). Same structure as WifiPage.qml.
// Connected devices are square panels, details open in a drawer under the grid.
// Only Theme tokens are used, so the HUD redesign restyles it.
Item {
    id: page

    property string monoFont: "Noto Sans Mono"

    property real marginLeft: 0
    property real marginRight: 10
    property real marginTop: 0
    property real marginBottom: 0

    // ── Data ───────────────────────────────────────────────────────
    readonly property var adapter: Bluetooth.defaultAdapter
    readonly property bool on: adapter !== null && adapter.enabled

    readonly property var allDevices: adapter ? adapter.devices.values : []
    readonly property var connectedDevs: allDevices.filter(d => d.connected)
    readonly property var pairedDevs: allDevices.filter(d => !d.connected && d.paired)
    // devices that advertise no name show their address instead; hidden unless asked for
    property bool showUnnamed: false
    readonly property var unnamedDevs: allDevices.filter(d => !d.connected && !d.paired && isMacName(d.name))
    readonly property var nearbyDevs: allDevices
        .filter(d => !d.connected && !d.paired && d.name !== "" && (showUnnamed || !isMacName(d.name)))
        .sort((a, b) => a.name.localeCompare(b.name))

    // selected device (address) whose details are open in the drawer
    property string selected: ""
    readonly property var selectedDev: {
        for (let i = 0; i < connectedDevs.length; i++)
            if (connectedDevs[i].address === selected) return connectedDevs[i]
        return null
    }
    onSelectedDevChanged: if (selected !== "" && selectedDev === null) selected = ""

    // scan only while this page exists and the radio is on
    Binding {
        target: page.adapter
        property: "discovering"
        value: true
        when: page.adapter !== null && page.on
    }

    // ── Attempts and errors ────────────────────────────────────────
    // The module reports no failure signal, so a failure is detected from the state
    // dropping back after "connecting", or from a timeout. One attempt at a time.
    // Everything lives on the page: a device moves from NEARBY to MY DEVICES when it
    // pairs, which rebuilds its row and would lose any per-row state.
    property var pendingDev: null        // pairing we started: trust + connect once it pairs
    property var attemptDev: null
    property string attemptKind: ""      // "pair" | "connect"
    property bool attemptSeenBusy: false
    property var errors: ({})            // address -> { text, terminal }

    function setError(addr, text, terminal) {
        const e = {}
        for (const k in errors) e[k] = errors[k]
        if (text === "") delete e[addr]
        else e[addr] = { text: text, terminal: terminal === true }
        errors = e
    }

    function endAttempt() {
        attemptTimer.stop()
        attemptDev = null
        attemptKind = ""
        attemptSeenBusy = false
    }

    function failAttempt(msg) {
        const d = attemptDev
        if (!d) return
        const wasPair = attemptKind === "pair"
        endAttempt()
        if (wasPair) {
            pendingDev = null
            try { d.cancelPair() } catch (e) { }
        }
        setError(d.address, msg, wasPair)
    }

    function begin(d, kind) {
        if (attemptDev) return
        setError(d.address, "", false)
        attemptDev = d
        attemptKind = kind
        attemptSeenBusy = false
        attemptTimer.interval = kind === "pair" ? 30000 : 15000
        attemptTimer.restart()
        if (kind === "pair") {
            pendingDev = d
            d.pair()
        } else {
            d.connect()
        }
    }

    function activate(d) { begin(d, d.paired ? "connect" : "pair") }

    // Fallback for devices that need a PIN or confirmation: bluetoothctl registers its own
    // agent and asks in the terminal. pendingDev makes the page trust + connect afterwards.
    function pairInTerminal(d) {
        setError(d.address, "", false)
        pendingDev = d
        Quickshell.execDetached(["kitty", "--title", "Bluetooth pairing", "sh", "-c",
            "printf 'Confirm with yes, or type the passkey. Close this window when done.\\n'; "
            + "(echo 'agent KeyboardDisplay'; echo 'default-agent'; echo \"pair $1\"; cat) | bluetoothctl",
            "sh", d.address])
    }

    Timer {
        id: attemptTimer
        onTriggered: page.failAttempt(page.attemptKind === "pair"
            ? "Pairing timed out. The device may need a PIN or confirmation."
            : "Connection timed out. Is the device on and in range?")
    }

    Connections {
        target: page.attemptDev
        function onConnectedChanged() {
            const d = page.attemptDev
            if (d && d.connected) {
                page.setError(d.address, "", false)
                page.endAttempt()
            }
        }
        function onStateChanged() {
            const d = page.attemptDev
            if (!d) return
            if (d.state === BluetoothDeviceState.Connecting) page.attemptSeenBusy = true
            else if (page.attemptKind === "connect" && page.attemptSeenBusy && !d.connected)
                page.failAttempt("Could not connect")
        }
    }

    Connections {
        target: page.pendingDev
        function onPairedChanged() {
            const d = page.pendingDev
            if (d && d.paired) {
                page.pendingDev = null
                d.trusted = true      // so it reconnects by itself later
                if (page.attemptDev === d) {
                    // pairing done: the same attempt carries on as a connect
                    page.attemptKind = "connect"
                    page.attemptSeenBusy = false
                    attemptTimer.interval = 15000
                    attemptTimer.restart()
                }
                d.connect()
            }
        }
    }

    // ── Helpers ────────────────────────────────────────────────────
    function isMacName(n) { return /^([0-9A-Fa-f]{2}[-:]){5}[0-9A-Fa-f]{2}$/.test(String(n || "")) }
    function glyph(icon) {
        const s = String(icon || "")
        if (s.indexOf("headset") >= 0 || s.indexOf("headphone") >= 0 || s.indexOf("audio") >= 0) return "\uf025"
        if (s.indexOf("keyboard") >= 0) return "\uf11c"
        if (s.indexOf("mouse") >= 0) return "\uf8cc"
        if (s.indexOf("phone") >= 0) return "\uf10b"
        if (s.indexOf("gaming") >= 0 || s.indexOf("joystick") >= 0) return "\uf11b"
        return "\uf293"
    }
    function kind(icon) {
        const s = String(icon || "")
        if (s.indexOf("headset") >= 0 || s.indexOf("headphone") >= 0) return "HEADSET"
        if (s.indexOf("audio") >= 0) return "AUDIO"
        if (s.indexOf("keyboard") >= 0) return "KEYBOARD"
        if (s.indexOf("mouse") >= 0) return "MOUSE"
        if (s.indexOf("phone") >= 0) return "PHONE"
        if (s.indexOf("gaming") >= 0 || s.indexOf("joystick") >= 0) return "GAMEPAD"
        return "DEVICE"
    }
    function batteryPct(d) {
        return (d.batteryAvailable && d.battery !== undefined) ? Math.round(d.battery * 100) : -1
    }

    // ── Reusable pieces ────────────────────────────────────────────
    // bracketed "NO X // DO Y" note (same look as WifiPage)
    component EmptyNote: Rectangle {
        id: note
        property string head: ""
        property string tail: ""
        readonly property int arm: 8
        property color edge: Theme.textDim

        height: 44
        color: "#00000000"

        Rectangle { x: 0; y: 0; width: note.arm; height: 1; color: note.edge }
        Rectangle { x: 0; y: 0; width: 1; height: note.arm; color: note.edge }
        Rectangle { x: note.width - note.arm; y: note.height - 1; width: note.arm; height: 1; color: note.edge }
        Rectangle { x: note.width - 1; y: note.height - note.arm; width: 1; height: note.arm; color: note.edge }

        Row {
            anchors.centerIn: parent
            spacing: 8
            Text {
                text: note.head
                color: Theme.textDim
                font.family: page.monoFont
                font.pixelSize: Theme.textSizeGroup
                font.letterSpacing: 1
            }
            Text {
                text: "//"
                color: Theme.accent2
                font.family: page.monoFont
                font.pixelSize: Theme.textSizeGroup
            }
            Text {
                text: note.tail
                color: Theme.accent
                font.family: page.monoFont
                font.pixelSize: Theme.textSizeGroup
                font.letterSpacing: 1
            }
        }
    }

    // section header: LABEL ─────── count
    component SectionHead: Item {
        id: sh
        property string label: ""
        property int count: -1
        width: parent ? parent.width : 0
        height: 24

        Text {
            id: shLabel
            anchors { left: parent.left; bottom: parent.bottom; bottomMargin: 4 }
            text: sh.label
            color: Theme.textDim
            font.family: page.monoFont
            font.pixelSize: Theme.textSizeSmall
            font.letterSpacing: 2
        }
        Text {
            id: shCount
            visible: sh.count >= 0
            anchors { right: parent.right; bottom: parent.bottom; bottomMargin: 4 }
            text: sh.count
            color: Theme.textDim
            font.family: page.monoFont
            font.pixelSize: Theme.textSizeSmall
        }
        Rectangle {
            anchors {
                left: shLabel.right; leftMargin: 10
                right: sh.count >= 0 ? shCount.left : parent.right
                rightMargin: sh.count >= 0 ? 10 : 0
                verticalCenter: shLabel.verticalCenter
            }
            height: 1
            color: Theme.border
        }
    }

    // square panel for a connected device (bracket corners like the sidebar buttons)
    component DeviceSquare: Rectangle {
        id: sq
        property var dev: null
        property bool picked: false
        signal clicked()
        signal disconnectClicked()

        readonly property int arm: 8
        readonly property color edge: picked ? Theme.accent : Theme.alpha(Theme.accent, 0.6)
        readonly property int pct: dev ? page.batteryPct(dev) : -1

        color: picked ? Theme.alpha(Theme.accent, 0.10) : "#00000000"
        Behavior on color { ColorAnimation { duration: 120 } }

        // body click selects (drawn first so the buttons sit on top)
        MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onClicked: sq.clicked()
        }

        // brackets
        Rectangle { x: 0; y: 0; width: 1; height: sq.height; color: sq.edge }
        Rectangle { x: 0; y: 0; width: sq.arm; height: 1; color: sq.edge }
        Rectangle { x: 0; y: sq.height - 1; width: sq.arm; height: 1; color: sq.edge }
        Rectangle { x: sq.width - 1; y: 0; width: 1; height: sq.height; color: sq.edge }
        Rectangle { x: sq.width - sq.arm; y: 0; width: sq.arm; height: 1; color: sq.edge }
        Rectangle { x: sq.width - sq.arm; y: sq.height - 1; width: sq.arm; height: 1; color: sq.edge }

        // icon + battery number
        Item {
            id: topRow
            anchors { top: parent.top; left: parent.left; right: parent.right; margins: 14 }
            height: 36

            Text {
                anchors { left: parent.left; verticalCenter: parent.verticalCenter }
                text: sq.dev ? page.glyph(sq.dev.icon) : ""
                color: Theme.accent
                font.family: Theme.iconFont
                font.pixelSize: 30
            }
            Text {
                visible: sq.pct >= 0
                anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                text: sq.pct + "%"
                color: sq.pct < 15 ? Theme.danger : Theme.text
                font.family: page.monoFont
                font.pixelSize: Theme.textSizeGroup
            }
        }

        // battery bar (hidden when the device reports no battery)
        Rectangle {
            visible: sq.pct >= 0
            anchors { top: topRow.bottom; topMargin: 6; left: parent.left; right: parent.right; leftMargin: 14; rightMargin: 14 }
            height: 2
            color: Theme.alpha(Theme.textFaint, 0.25)

            Rectangle {
                width: parent.width * Math.max(0, Math.min(100, sq.pct)) / 100
                height: 2
                color: sq.pct < 15 ? Theme.danger : Theme.accent
            }
        }

        // text block
        Column {
            anchors { left: parent.left; right: parent.right; bottom: dcBtn.top; margins: 14; bottomMargin: 8 }
            spacing: 3

            Text {
                width: parent.width
                text: sq.dev ? sq.dev.name : ""
                color: Theme.text
                font.family: page.monoFont
                font.pixelSize: Theme.textSizeGroup
                elide: Text.ElideRight
            }
            Text {
                text: sq.dev ? page.kind(sq.dev.icon) : ""
                color: Theme.textDim
                font.family: page.monoFont
                font.pixelSize: Theme.textSizeSmall
                font.letterSpacing: 1
            }
            Text {
                text: "● " + (sq.dev && sq.dev.state === BluetoothDeviceState.Connecting ? "WAIT…" : "ACTIVE")
                color: Theme.accent
                font.family: page.monoFont
                font.pixelSize: Theme.textSizeSmall
                font.letterSpacing: 1
            }
        }

        Text {
            id: dcBtn
            anchors { left: parent.left; bottom: parent.bottom; margins: 14 }
            text: "DISCONNECT"
            color: Theme.danger
            font.family: page.monoFont
            font.pixelSize: Theme.textSizeSmall
            font.letterSpacing: 1

            MouseArea {
                anchors.fill: parent
                anchors.margins: -4
                cursorShape: Qt.PointingHandCursor
                onClicked: sq.disconnectClicked()
            }
        }
    }

    // dashed empty slot (keeps the page height stable)
    component EmptySquare: Item {
        id: es
        Canvas {
            anchors.fill: parent
            onPaint: {
                const ctx = getContext("2d")
                ctx.reset()
                ctx.strokeStyle = Theme.textFaint
                ctx.lineWidth = 1
                ctx.setLineDash([4, 4])
                ctx.strokeRect(0.5, 0.5, width - 1, height - 1)
            }
            onWidthChanged: requestPaint()
            onHeightChanged: requestPaint()
        }
        Column {
            anchors.centerIn: parent
            spacing: 4
            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                text: "NO DEVICE"
                color: Theme.textDim
                font.family: page.monoFont
                font.pixelSize: Theme.textSizeGroup
                font.letterSpacing: 1
            }
            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                text: "CONNECT BELOW"
                color: Theme.accent
                font.family: page.monoFont
                font.pixelSize: Theme.textSizeSmall
                font.letterSpacing: 1
            }
        }
    }

    // list row for a paired or nearby device (same look as WifiPage rows)
    component DeviceRow: Rectangle {
        id: dr
        property var dev: null
        signal activated()
        signal forgetClicked()

        readonly property bool busy: dev !== null
            && (dev.state === BluetoothDeviceState.Connecting
                || dev.state === BluetoothDeviceState.Disconnecting
                || page.attemptDev === dev)

        height: 46
        radius: Theme.radius
        color: "#00000000"
        border.width: 1
        border.color: Theme.border

        Text {
            id: actBtn
            anchors { left: parent.left; leftMargin: 14; verticalCenter: parent.verticalCenter }
            width: 84
            text: dr.busy ? "WAIT…" : (dr.dev && dr.dev.paired ? "CONNECT" : "PAIR")
            color: Theme.accent
            opacity: dr.busy ? 0.4 : 1.0
            font.family: page.monoFont
            font.pixelSize: Theme.textSizeSmall

            MouseArea {
                anchors.fill: parent
                enabled: !dr.busy
                cursorShape: Qt.PointingHandCursor
                onClicked: dr.activated()
            }
        }

        Row {
            anchors { left: actBtn.right; leftMargin: 10; verticalCenter: parent.verticalCenter }
            spacing: 9

            Text {
                width: 18
                horizontalAlignment: Text.AlignHCenter
                text: dr.dev ? page.glyph(dr.dev.icon) : ""
                color: Theme.textDim
                font.family: Theme.iconFont
                font.pixelSize: Theme.textSizeSection
            }
            Text {
                text: dr.dev ? dr.dev.name : ""
                color: Theme.text
                font.family: page.monoFont
                font.pixelSize: Theme.textSizeGroup
                elide: Text.ElideRight
                width: Math.min(implicitWidth, dr.width - 250)
            }
        }

        Text {
            visible: dr.dev !== null && dr.dev.paired
            anchors { right: parent.right; rightMargin: 14; verticalCenter: parent.verticalCenter }
            text: "FORGET"
            color: Theme.danger
            font.family: page.monoFont
            font.pixelSize: Theme.textSizeSmall
            font.letterSpacing: 1

            MouseArea {
                anchors.fill: parent
                anchors.margins: -4
                cursorShape: Qt.PointingHandCursor
                onClicked: dr.forgetClicked()
            }
        }
    }

    // key on the left, value on the right
    component InfoRow: Item {
        id: ir
        property string k: ""
        property string v: ""
        width: parent ? parent.width : 0
        height: 18

        Text {
            anchors { left: parent.left; verticalCenter: parent.verticalCenter }
            text: ir.k
            color: Theme.textDim
            font.family: page.monoFont
            font.pixelSize: Theme.textSizeSmall
            font.letterSpacing: 1
        }
        Text {
            anchors { right: parent.right; verticalCenter: parent.verticalCenter }
            text: ir.v
            color: Theme.text
            font.family: page.monoFont
            font.pixelSize: Theme.textSizeGroup
        }
    }

    // label on the left, segmented picker on the right
    component SegRow: Item {
        id: sr
        property string label: ""
        property var options: []         // [{ key, label }]
        property string current: ""
        signal picked(string key)

        width: parent ? parent.width : 0
        height: 30

        Text {
            anchors { left: parent.left; verticalCenter: parent.verticalCenter }
            text: sr.label
            color: Theme.textDim
            font.family: page.monoFont
            font.pixelSize: Theme.textSizeSmall
            font.letterSpacing: 1
        }
        Row {
            anchors { right: parent.right; verticalCenter: parent.verticalCenter }
            spacing: 6

            Repeater {
                model: sr.options

                delegate: Rectangle {
                    id: segBtn
                    required property var modelData
                    readonly property bool sel: sr.current === modelData.key

                    width: segText.implicitWidth + 24
                    height: 26
                    color: sel ? Theme.alpha(Theme.accent, 0.12) : "#00000000"
                    border.width: 1
                    border.color: sel ? Theme.accent : Theme.border

                    Text {
                        id: segText
                        anchors.centerIn: parent
                        text: segBtn.modelData.label
                        color: segBtn.sel ? Theme.accent : Theme.textDim
                        font.family: page.monoFont
                        font.pixelSize: Theme.textSizeSmall
                        font.letterSpacing: 1
                    }
                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: sr.picked(segBtn.modelData.key)
                    }
                }
            }
        }
    }

    // error line under a row, with a terminal fallback for pairing failures
    component ErrLine: Item {
        id: el
        property var dev: null
        readonly property var e: dev ? page.errors[dev.address] : undefined

        visible: e !== undefined
        width: parent ? parent.width : 0
        height: visible ? Math.max(errText.implicitHeight, 16) : 0

        Text {
            id: errText
            anchors {
                left: parent.left
                right: termBtn.visible ? termBtn.left : parent.right
                rightMargin: termBtn.visible ? 12 : 0
            }
            wrapMode: Text.WordWrap
            text: el.e ? el.e.text : ""
            color: Theme.danger
            font.family: page.monoFont
            font.pixelSize: Theme.textSizeSmall
            font.letterSpacing: 1
        }
        Text {
            id: termBtn
            visible: el.e !== undefined && el.e.terminal === true
            anchors { right: parent.right; top: parent.top }
            text: "PAIR IN TERMINAL"
            color: Theme.accent2
            font.family: page.monoFont
            font.pixelSize: Theme.textSizeSmall
            font.letterSpacing: 1

            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: page.pairInTerminal(el.dev)
            }
        }
    }

    // ── Layout ─────────────────────────────────────────────────────
    Flickable {
        anchors.fill: parent
        anchors.leftMargin: page.marginLeft; anchors.rightMargin: page.marginRight
        anchors.topMargin: page.marginTop; anchors.bottomMargin: page.marginBottom
        clip: true
        contentWidth: width
        contentHeight: body.implicitHeight
        boundsBehavior: Flickable.StopAtBounds

        Column {
            id: body
            width: parent.width
            spacing: 14

            // header
            Item {
                width: parent.width
                height: 24

                Text {
                    anchors.centerIn: parent
                    text: "BLUETOOTH"
                    color: Theme.text
                    font.family: page.monoFont
                    font.pixelSize: Theme.textSizeTitle
                    font.letterSpacing: 3
                }
                Text {
                    id: rescanBtn
                    anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                    text: "\uf021"
                    color: page.adapter && page.adapter.discovering ? Theme.accent : Theme.textDim
                    opacity: page.on ? 1.0 : 0.35
                    font.family: Theme.iconFont
                    font.pixelSize: Theme.textSizeSection

                    RotationAnimator on rotation {
                        running: page.adapter !== null && page.adapter.discovering
                        from: 0; to: 360
                        duration: 1100
                        loops: Animation.Infinite
                    }
                    MouseArea {
                        anchors.fill: parent
                        anchors.margins: -8
                        enabled: page.on
                        cursorShape: Qt.PointingHandCursor
                        // restart discovery
                        onClicked: { page.adapter.discovering = false; page.adapter.discovering = true }
                    }
                }
            }

            Rectangle { width: parent.width; height: 1; color: Theme.border }

            // on / off
            Rectangle {
                width: parent.width
                height: 36
                radius: Theme.radius
                opacity: page.adapter ? 1.0 : 0.4
                color: page.on ? Theme.alpha(Theme.accent, 0.1) : Theme.alpha(Theme.textFaint, 0.15)
                border.width: 1
                border.color: page.on ? Theme.accent : Theme.textFaint

                Text {
                    anchors.centerIn: parent
                    text: !page.adapter ? "NO ADAPTER" : page.on ? "BLUETOOTH ON" : "BLUETOOTH OFF"
                    color: page.on ? Theme.accent : Theme.textFaint
                    font.family: page.monoFont
                    font.pixelSize: Theme.textSizeSmall
                    font.bold: true
                    font.letterSpacing: 1
                }
                MouseArea {
                    anchors.fill: parent
                    enabled: page.adapter !== null
                    cursorShape: Qt.PointingHandCursor
                    onClicked: page.adapter.enabled = !page.adapter.enabled
                }
            }

            // scan line (Bluetooth reports discovery state, so no timer burst)
            Rectangle {
                id: scanLine
                visible: page.on
                width: parent.width
                height: 2
                color: Theme.alpha(Theme.textFaint, 0.25)
                clip: true

                Rectangle {
                    id: scanSeg
                    readonly property bool run: page.adapter !== null && page.adapter.discovering
                    width: Math.max(60, scanLine.width * 0.25)
                    height: 2
                    color: Theme.accent
                    opacity: run ? 1 : 0
                    Behavior on opacity { NumberAnimation { duration: 200 } }

                    NumberAnimation on x {
                        from: -scanSeg.width
                        to: scanLine.width
                        duration: 1100
                        loops: Animation.Infinite
                        running: scanSeg.run
                    }
                }
            }

            // empty states: no list at all
            EmptyNote {
                visible: !page.adapter || !page.on
                width: parent.width
                head: !page.adapter ? "NO ADAPTER" : "BLUETOOTH OFF"
                tail: !page.adapter ? "NONE DETECTED" : "TURN IT ON ABOVE"
            }

            // ── connected squares ───────────────────────────────
            SectionHead {
                visible: page.on
                height: visible ? 24 : 0
                label: "CONNECTED"
                count: page.connectedDevs.length
            }

            Flow {
                id: grid
                visible: page.on
                width: parent.width
                spacing: 12

                readonly property int cols: 4
                readonly property real cell: Math.floor((width - (cols - 1) * spacing) / cols)

                Repeater {
                    model: page.connectedDevs

                    delegate: DeviceSquare {
                        required property var modelData
                        width: grid.cell
                        height: grid.cell
                        dev: modelData
                        picked: page.selected === modelData.address
                        onClicked: page.selected = picked ? "" : modelData.address
                        onDisconnectClicked: modelData.disconnect()
                    }
                }

                EmptySquare {
                    visible: page.connectedDevs.length === 0
                    width: grid.cell
                    height: grid.cell
                }
            }

            // ── details drawer ──────────────────────────────────
            Rectangle {
                id: drawer
                visible: page.on && page.selectedDev !== null
                width: parent.width
                height: visible ? drawerCol.implicitHeight + 24 : 0
                color: Theme.alpha(Theme.accent, 0.04)
                border.width: 1
                border.color: Theme.alpha(Theme.accent, 0.6)
                clip: true

                Column {
                    id: drawerCol
                    x: 14
                    y: 12
                    width: parent.width - 28
                    spacing: 8

                    Item {
                        width: parent.width
                        height: 18

                        Text {
                            anchors { left: parent.left; right: closeBtn.left; rightMargin: 10; verticalCenter: parent.verticalCenter }
                            text: page.selectedDev ? "DETAILS · " + page.selectedDev.name : ""
                            color: Theme.textDim
                            font.family: page.monoFont
                            font.pixelSize: Theme.textSizeSmall
                            font.letterSpacing: 2
                            elide: Text.ElideRight
                        }
                        Text {
                            id: closeBtn
                            anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                            text: "▴"
                            color: Theme.textDim
                            font.pixelSize: Theme.textSizeSmall

                            MouseArea {
                                anchors.fill: parent
                                anchors.margins: -6
                                cursorShape: Qt.PointingHandCursor
                                onClicked: page.selected = ""
                            }
                        }
                    }

                    Rectangle { width: parent.width; height: 1; color: Theme.alpha(Theme.accent, 0.35) }

                    InfoRow { k: "TYPE"; v: page.selectedDev ? page.kind(page.selectedDev.icon) : "" }
                    InfoRow { k: "ADDRESS"; v: page.selectedDev ? page.selectedDev.address : "" }
                    InfoRow {
                        k: "BATTERY"
                        v: page.selectedDev && page.batteryPct(page.selectedDev) >= 0
                            ? page.batteryPct(page.selectedDev) + "%" : "NOT REPORTED"
                    }
                    InfoRow { k: "PAIRED"; v: page.selectedDev && page.selectedDev.paired ? "YES" : "NO" }

                    SegRow {
                        label: "TRUSTED"
                        options: [{ key: "on", label: "ON" }, { key: "off", label: "OFF" }]
                        current: page.selectedDev && page.selectedDev.trusted ? "on" : "off"
                        onPicked: key => { if (page.selectedDev) page.selectedDev.trusted = (key === "on") }
                    }

                    Rectangle {
                        width: forgetText.implicitWidth + 28
                        height: 26
                        color: Theme.alpha(Theme.danger, forgetMa.containsMouse ? 0.2 : 0.1)
                        border.width: 1
                        border.color: Theme.danger

                        Text {
                            id: forgetText
                            anchors.centerIn: parent
                            text: "FORGET DEVICE"
                            color: Theme.danger
                            font.family: page.monoFont
                            font.pixelSize: Theme.textSizeSmall
                            font.letterSpacing: 1
                        }
                        MouseArea {
                            id: forgetMa
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            // the drawer closes by itself: the device leaves CONNECTED
                            onClicked: if (page.selectedDev) page.selectedDev.forget()
                        }
                    }
                }
            }

            // ── lists ────────────────────────
            SectionHead {
                visible: page.on
                height: visible ? 24 : 0
                label: "MY DEVICES"
                count: page.pairedDevs.length
            }
            EmptyNote {
                visible: page.on && page.pairedDevs.length === 0
                width: parent.width
                head: "NO SAVED DEVICES"
                tail: "PAIR ONE BELOW"
            }
            Column {
                visible: page.on && page.pairedDevs.length > 0
                width: parent.width
                spacing: 6

                Repeater {
                    model: page.pairedDevs

                    delegate: Column {
                        required property var modelData
                        width: parent.width
                        spacing: 4

                        DeviceRow {
                            width: parent.width
                            dev: modelData
                            onActivated: page.activate(modelData)
                            onForgetClicked: {
                                page.setError(modelData.address, "", false)
                                modelData.forget()
                            }
                        }
                        ErrLine { dev: modelData }
                    }
                }
            }

            SectionHead {
                visible: page.on
                height: visible ? 24 : 0
                label: "NEARBY"
                count: page.nearbyDevs.length
            }
            EmptyNote {
                visible: page.on && page.nearbyDevs.length === 0
                width: parent.width
                head: "NO OTHER DEVICES"
                tail: page.adapter && page.adapter.discovering ? "SCANNING…" : "NONE IN RANGE"
            }
            Column {
                visible: page.on && page.nearbyDevs.length > 0
                width: parent.width
                spacing: 6

                Repeater {
                    model: page.nearbyDevs

                    delegate: Column {
                        required property var modelData
                        width: parent.width
                        spacing: 4

                        DeviceRow {
                            width: parent.width
                            dev: modelData
                            onActivated: page.activate(modelData)
                        }
                        ErrLine { dev: modelData }
                    }
                }
            }

            // hidden address-only devices
            Text {
                visible: page.on && page.unnamedDevs.length > 0
                text: (page.showUnnamed ? "HIDE" : "SHOW") + " UNNAMED (" + page.unnamedDevs.length + ")"
                color: Theme.accent2
                font.family: page.monoFont
                font.pixelSize: Theme.textSizeSmall
                font.letterSpacing: 1

                MouseArea {
                    anchors.fill: parent
                    anchors.margins: -4
                    cursorShape: Qt.PointingHandCursor
                    onClicked: page.showUnnamed = !page.showUnnamed
                }
            }

            // ── adapter ─────────────────────────────────────────
            SectionHead {
                visible: page.on
                height: visible ? 24 : 0
                label: "ADAPTER"
            }
            Column {
                visible: page.on
                width: parent.width
                spacing: 8

                InfoRow { k: "NAME"; v: page.adapter ? String(page.adapter.name) : "" }
                SegRow {
                    label: "DISCOVERABLE"
                    options: [{ key: "on", label: "ON" }, { key: "off", label: "OFF" }]
                    current: page.adapter && page.adapter.discoverable ? "on" : "off"
                    onPicked: key => { if (page.adapter) page.adapter.discoverable = (key === "on") }
                }
                SegRow {
                    label: "VISIBLE FOR"
                    options: [{ key: "180", label: "3 MIN" }, { key: "600", label: "10 MIN" }, { key: "0", label: "ALWAYS" }]
                    current: page.adapter ? String(page.adapter.discoverableTimeout) : ""
                    onPicked: key => { if (page.adapter) page.adapter.discoverableTimeout = parseInt(key) }
                }
            }
        }
    }
}
