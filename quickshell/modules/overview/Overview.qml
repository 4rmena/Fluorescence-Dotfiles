import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland
import "../../services"

Scope {
    id: overviewScope

    PanelWindow {
        id: root

        visible: false
        anchors {
            top: true
            bottom: true
            left: true
            right: true
        }
        implicitWidth: 1920
        implicitHeight: 1080
        color: "transparent"

        WlrLayershell.namespace: "quickshell:overview"
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive

        readonly property color fg: "#ffffff"
        readonly property color fgMid: "#b5b5b5"
        readonly property color fgDim: "#707070"
        readonly property string fontFamily: "Archivo"

        property bool overviewOpen: false
        property string selectedKind: "normal"
        property string selectedNormal: ""
        property string selectedSpecial: ""

        readonly property var romanNumerals: ["", "I", "II", "III", "IV", "V", "VI", "VII", "VIII", "IX", "X"]

        readonly property var normalItems: {
            const keys = new Set(HyprState.occupiedNormal)
            const active = HyprState.normalFocusedName
            if (active && !active.startsWith("special:"))
                keys.add(active)

            const out = []
            for (const key of keys) {
                if (!key)
                    continue
                const numeric = Number(key)
                out.push({
                    key: String(key),
                    label: numeric >= 1 && numeric <= 10
                        ? root.romanNumerals[numeric]
                        : String(key),
                    active: String(key) === String(active)
                })
            }
            out.sort((a, b) => {
                const ai = Number(a.key)
                const bi = Number(b.key)
                if (Number.isFinite(ai) && ai > 0 &&
                    Number.isFinite(bi) && bi > 0)
                    return ai - bi
                return a.key.localeCompare(b.key)
            })
            return out
        }

        readonly property var specialItems: {
            const out = []
            for (const name of HyprState.specialNames) {
                if (HyprState.occupiedSpecial.has(name)) {
                    out.push({
                        name: name,
                        label: HyprState.specialLabels[name] || name,
                        active: name === HyprState.activeSpecialName
                    })
                }
            }
            return out
        }

        function romanForKey(key) {
            const numeric = Number(key)
            if (numeric >= 1 && numeric <= 10)
                return romanNumerals[numeric]
            return String(key)
        }

        function previewAddresses(workspaceName) {
            const addresses = HyprState.windowsOn(workspaceName)
            return addresses.slice(0, 4)
        }

        function openOverview() {
            overviewOpen = true
            visible = true
            if (HyprState.activeSpecialName !== "") {
                selectedKind = "special"
                selectedSpecial = HyprState.activeSpecialName
                selectedNormal = HyprState.normalFocusedName
            } else {
                selectedKind = "normal"
                selectedNormal = HyprState.normalFocusedName
                selectedSpecial = ""
            }
            keyHandler.forceActiveFocus()
        }

        function closeOverview() {
            overviewOpen = false
            visible = false
        }

        function toggle() {
            if (overviewOpen)
                closeOverview()
            else
                openOverview()
        }

        function switchNormal(key) {
            const numeric = Number(key)
            let lua
            if (Number.isFinite(numeric) && numeric > 0)
                lua = "hl.dispatch(hl.dsp.focus({ workspace = " + numeric + " }))"
            else
                lua = "hl.dispatch(hl.dsp.focus({ workspace = \"" +
                    String(key).replace(/\\/g, "\\\\").replace(/"/g, "\\\"") +
                    "\" }))"
            normalDispatch.command = ["hyprctl", "eval", lua]
            normalDispatch.running = true
        }

        function switchSpecial(name) {
            specialDispatch.command = [
                "hyprctl",
                "eval",
                "require(\"modules.specialworkspaces\").toggle(\"" + name + "\")()"
            ]
            specialDispatch.running = true
        }

        function commitSelection() {
            if (selectedKind === "special") {
                if (selectedSpecial !== "")
                    switchSpecial(selectedSpecial)
            } else if (selectedNormal !== "") {
                switchNormal(selectedNormal)
            }
            closeOverview()
        }

        function normalIndex() {
            for (let i = 0; i < normalItems.length; i++) {
                if (normalItems[i].key === selectedNormal)
                    return i
            }
            return 0
        }

        function moveNormal(delta) {
            if (normalItems.length === 0)
                return
            selectedKind = "normal"
            const index = (normalIndex() + delta + normalItems.length) % normalItems.length
            selectedNormal = normalItems[index].key
            selectedSpecial = ""
        }

        function moveSpecial(delta) {
            if (specialItems.length === 0)
                return
            let index = 0
            for (let i = 0; i < specialItems.length; i++) {
                if (specialItems[i].name === selectedSpecial) {
                    index = i
                    break
                }
            }
            selectedKind = "special"
            index = (index + delta + specialItems.length) % specialItems.length
            selectedSpecial = specialItems[index].name
        }

        IpcHandler {
            target: "overview"

            function toggle() {
                root.toggle()
            }

            function open() {
                root.openOverview()
            }

            function close() {
                root.closeOverview()
            }
        }

        Process {
            id: normalDispatch
            running: false
        }

        Process {
            id: specialDispatch
            running: false
        }

        Rectangle {
            anchors.fill: parent
            color: "#000000"
            opacity: 0.72
        }

        Item {
            id: keyHandler
            anchors.fill: parent
            visible: root.overviewOpen
            focus: root.overviewOpen
            z: 2

            Keys.onPressed: event => {
                if (event.key === Qt.Key_Escape) {
                    root.closeOverview()
                    event.accepted = true
                } else if (event.key === Qt.Key_Return ||
                           event.key === Qt.Key_Enter) {
                    root.commitSelection()
                    event.accepted = true
                } else if (event.key === Qt.Key_Left ||
                           event.key === Qt.Key_H) {
                    if (root.selectedKind === "special")
                        root.moveSpecial(-1)
                    else
                        root.moveNormal(-1)
                    event.accepted = true
                } else if (event.key === Qt.Key_Right ||
                           event.key === Qt.Key_L) {
                    if (root.selectedKind === "special")
                        root.moveSpecial(1)
                    else
                        root.moveNormal(1)
                    event.accepted = true
                } else if (event.key === Qt.Key_Down ||
                           event.key === Qt.Key_J) {
                    if (root.specialItems.length > 0) {
                        root.selectedKind = "special"
                        root.selectedSpecial = root.specialItems[0].name
                    }
                    event.accepted = true
                } else if (event.key === Qt.Key_Up ||
                           event.key === Qt.Key_K) {
                    root.selectedKind = "normal"
                    root.selectedSpecial = ""
                    event.accepted = true
                } else if (event.key >= Qt.Key_0 && event.key <= Qt.Key_9) {
                    const numeric = event.key === Qt.Key_0
                        ? 10
                        : event.key - Qt.Key_0
                    for (const item of root.normalItems) {
                        if (Number(item.key) === numeric) {
                            root.selectedKind = "normal"
                            root.selectedNormal = item.key
                            root.selectedSpecial = ""
                            break
                        }
                    }
                    event.accepted = true
                }
            }

            MouseArea {
                anchors.fill: parent
                z: -1
                onClicked: mouse => root.closeOverview()
            }

            ColumnLayout {
                anchors.centerIn: parent
                spacing: 20
                width: parent.width * 0.86

                Row {
                    Layout.alignment: Qt.AlignHCenter
                    spacing: 18

                    Repeater {
                        model: root.normalItems

                        Item {
                            id: normalPreview
                            required property var modelData

                            readonly property bool selected:
                                root.selectedKind === "normal" &&
                                root.selectedNormal === modelData.key

                            width: selected ? 620 : 240
                            height: selected ? 350 : 135
                            anchors.verticalCenter: parent.verticalCenter

                            Behavior on width {
                                NumberAnimation { duration: 240; easing.type: Easing.OutCubic }
                            }
                            Behavior on height {
                                NumberAnimation { duration: 240; easing.type: Easing.OutCubic }
                            }

                            Rectangle {
                                anchors.fill: parent
                                color: "#090909"
                                border.width: 1
                                border.color: normalPreview.selected
                                    ? root.fg
                                    : modelData.active ? root.fgMid : root.fgDim
                                radius: 0
                            }

                            Column {
                                anchors {
                                    left: parent.left
                                    right: parent.right
                                    top: parent.top
                                    margins: normalPreview.selected ? 16 : 8
                                }
                                spacing: normalPreview.selected ? 10 : 5

                                Repeater {
                                    model: root.previewAddresses(modelData.key)

                                    Rectangle {
                                        required property var modelData
                                        width: parent.width
                                        height: normalPreview.selected ? 48 : 18
                                        color: "#111111"
                                        border.width: 1
                                        border.color: normalPreview.selected
                                            ? root.fgDim
                                            : "#3a3a3a"

                                        Text {
                                            anchors {
                                                left: parent.left
                                                right: parent.right
                                                leftMargin: 10
                                                rightMargin: 10
                                                verticalCenter: parent.verticalCenter
                                            }
                                            text: {
                                                const record = HyprState.recordOf(modelData)
                                                return record
                                                    ? (record.cls || "Window")
                                                    : "Window"
                                            }
                                            color: normalPreview.selected
                                                ? root.fgMid
                                                : root.fgDim
                                            font.family: root.fontFamily
                                            font.pixelSize: normalPreview.selected ? 14 : 9
                                            elide: Text.ElideRight
                                        }
                                    }
                                }
                            }

                            Text {
                                anchors {
                                    horizontalCenter: parent.horizontalCenter
                                    bottom: parent.bottom
                                    bottomMargin: -30
                                }
                                text: modelData.label
                                color: normalPreview.selected ? root.fg : root.fgMid
                                font.family: "Noto Sans"
                                font.pixelSize: normalPreview.selected ? 20 : 17
                                font.weight: modelData.active ? 700 : 500
                            }

                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    root.selectedKind = "normal"
                                    root.selectedNormal = modelData.key
                                    root.selectedSpecial = ""
                                    root.commitSelection()
                                }
                            }
                        }
                    }
                }

                Row {
                    Layout.alignment: Qt.AlignHCenter
                    spacing: 12
                    visible: root.specialItems.length > 0

                    Repeater {
                        model: root.specialItems

                        Item {
                            id: specialPreview
                            required property var modelData

                            readonly property bool selected:
                                root.selectedKind === "special" &&
                                root.selectedSpecial === modelData.name

                            width: selected ? 180 : 150
                            height: selected ? 100 : 85

                            Behavior on width {
                                NumberAnimation { duration: 180; easing.type: Easing.OutCubic }
                            }
                            Behavior on height {
                                NumberAnimation { duration: 180; easing.type: Easing.OutCubic }
                            }

                            Rectangle {
                                anchors.fill: parent
                                color: "#090909"
                                border.width: 1
                                border.color: specialPreview.selected
                                    ? root.fg
                                    : modelData.active ? root.fgMid : root.fgDim
                                radius: 0
                            }

                            Column {
                                anchors {
                                    left: parent.left
                                    right: parent.right
                                    top: parent.top
                                    margins: 8
                                }
                                spacing: 5

                                Repeater {
                                    model: root.previewAddresses("special:" + modelData.name)

                                    Rectangle {
                                        required property var modelData
                                        width: parent.width
                                        height: 18
                                        color: "#111111"
                                        border.width: 1
                                        border.color: "#3a3a3a"

                                        Text {
                                            anchors {
                                                left: parent.left
                                                right: parent.right
                                                leftMargin: 6
                                                rightMargin: 6
                                                verticalCenter: parent.verticalCenter
                                            }
                                            text: {
                                                const record = HyprState.recordOf(modelData)
                                                return record
                                                    ? (record.cls || "Window")
                                                    : "Window"
                                            }
                                            color: root.fgDim
                                            font.family: root.fontFamily
                                            font.pixelSize: 9
                                            elide: Text.ElideRight
                                        }
                                    }
                                }
                            }

                            Text {
                                anchors {
                                    horizontalCenter: parent.horizontalCenter
                                    bottom: parent.bottom
                                    bottomMargin: -24
                                }
                                text: modelData.label
                                color: specialPreview.selected ? root.fg : root.fgMid
                                font.family: "Noto Sans"
                                font.pixelSize: 14
                            }

                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    root.selectedKind = "special"
                                    root.selectedSpecial = modelData.name
                                    root.commitSelection()
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
