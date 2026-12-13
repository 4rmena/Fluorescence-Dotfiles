import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import "../../services"

PanelWindow {
    id: root

    property bool overviewOpen: false
    property string selectedKind: "normal"
    property string selectedNormal: ""
    property string selectedSpecial: ""

    readonly property color fg: Colors.fg
    readonly property color fgMid: Colors.fgMid
    readonly property color fgDim: Colors.fgDim
    readonly property int bodySize: Look.barText
    readonly property real previewAreaWidth: Math.max(320, Math.min(width * 0.86, 1500))
    readonly property int previewGap: 18
    readonly property int labelHeight: 28

    readonly property var normalItems: {
        const names = new Set(WindowState.occupiedNormal)
        const active = WindowState.focusedWorkspaceName
        if (active && !active.startsWith("special:"))
            names.add(active)

        const items = []
        for (const name of names) {
            if (!name)
                continue
            const id = Number(name)
            items.push({
                name: String(name),
                label: Number.isInteger(id) && id >= 1 && id <= 10
                    ? roman(id)
                    : String(name),
                active: String(name) === String(active)
            })
        }
        items.sort((a, b) => {
            const aId = Number(a.name)
            const bId = Number(b.name)
            if (Number.isInteger(aId) && Number.isInteger(bId))
                return aId - bId
            if (Number.isInteger(aId))
                return -1
            if (Number.isInteger(bId))
                return 1
            return a.name.localeCompare(b.name)
        })
        return items
    }

    readonly property var specialItems: {
        const occupied = new Set(WindowState.occupiedSpecial)
        const items = []
        for (const name of WindowState.specialNames) {
            if (!occupied.has(name))
                continue
            items.push({
                name: name,
                label: WindowState.specialLabels[name] || name,
                active: WindowState.activeSpecialName === "special:" + name
                    || WindowState.activeSpecialName === name
            })
        }
        return items
    }

    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }
    color: "transparent"
    visible: overviewOpen

    WlrLayershell.namespace: "quickshell:workspace-overview"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive

    function roman(value) {
        const digits = [
            [10, "X"], [9, "IX"], [5, "V"], [4, "IV"], [1, "I"]
        ]
        let remaining = value
        let result = ""
        for (const [amount, symbol] of digits) {
            while (remaining >= amount) {
                result += symbol
                remaining -= amount
            }
        }
        return result
    }

    function isPrimaryNormal(name) {
        if (selectedKind === "normal")
            return selectedNormal === name
        return name === WindowState.focusedWorkspaceName
    }

    function normalWidth() {
        const count = normalItems.length
        if (count <= 1)
            return Math.min(620, previewAreaWidth)
        const gaps = previewGap * (count - 1)
        const remaining = Math.max(1, previewAreaWidth - gaps)
        const otherWidth = Math.min(250, remaining / (count - 1 + 1.65))
        return Math.max(1, Math.min(620, remaining - otherWidth * (count - 1)))
    }

    function otherNormalWidth() {
        const count = normalItems.length
        if (count <= 1)
            return 0
        const gaps = previewGap * (count - 1)
        const remaining = Math.max(1, previewAreaWidth - gaps)
        return Math.min(250, remaining / (count - 1 + 1.65))
    }

    function normalPreviewWidth(name) {
        return isPrimaryNormal(name) ? normalWidth() : otherNormalWidth()
    }

    function normalPreviewHeight(name) {
        return normalPreviewWidth(name) * 9 / 16
    }

    function windowAddresses(workspaceName) {
        return WindowState.windowsOn(workspaceName)
    }

    function windowTileHeight(containerHeight, count, selected) {
        if (count <= 0)
            return 0
        const gap = selected ? 10 : 4
        return Math.max(14, (containerHeight - gap * (count - 1)) / count)
    }

    function openOverview() {
        const activeSpecial = normalizedSpecial(WindowState.activeSpecialName)
        const activeSpecialIsVisible = specialItems.some(
            item => item.name === activeSpecial)
        selectedNormal = WindowState.focusedWorkspaceName
        if (activeSpecial && activeSpecialIsVisible) {
            selectedKind = "special"
            selectedSpecial = activeSpecial
        } else {
            selectedKind = "normal"
            selectedSpecial = ""
        }
        overviewOpen = true
    }

    function closeOverview() {
        overviewOpen = false
    }

    function toggleOverview() {
        if (overviewOpen)
            closeOverview()
        else
            openOverview()
    }

    function normalizedSpecial(name) {
        return String(name).replace(/^special:/, "")
    }

    function changeNormal(name) {
        const numericId = Number(name)
        let workspaceValue
        if (Number.isInteger(numericId) && numericId > 0) {
            workspaceValue = String(numericId)
        } else {
            const escapedName = String(name)
                .replace(/\\/g, "\\\\")
                .replace(/"/g, "\\\"")
                .replace(/\n/g, "\\n")
            workspaceValue = "\"" + escapedName + "\""
        }

        Quickshell.execDetached([
            "hyprctl",
            "eval",
            "hl.dispatch(hl.dsp.focus({ workspace = " + workspaceValue + " }))"
        ])
        closeOverview()
    }

    function changeSpecial(name) {
        if (WindowState.specialNames.indexOf(name) < 0)
            return
        Quickshell.execDetached([
            "hyprctl",
            "dispatch",
            'require("modules.specialworkspaces").toggle("' + name + '")'
        ])
        closeOverview()
    }

    function selectedNormalIndex() {
        for (let i = 0; i < normalItems.length; i++) {
            if (normalItems[i].name === selectedNormal)
                return i
        }
        return 0
    }

    function moveNormalSelection(delta) {
        if (normalItems.length === 0)
            return
        selectedKind = "normal"
        const index = (selectedNormalIndex() + delta + normalItems.length)
            % normalItems.length
        selectedNormal = normalItems[index].name
        selectedSpecial = ""
    }

    function moveSpecialSelection(delta) {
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

    function commitSelection() {
        if (selectedKind === "special")
            changeSpecial(selectedSpecial)
        else if (selectedNormal)
            changeNormal(selectedNormal)
    }

    onOverviewOpenChanged: {
        if (overviewOpen)
            Qt.callLater(() => keyboardFocus.forceActiveFocus())
    }

    IpcHandler {
        target: "overview"

        function toggle() {
            root.toggleOverview()
        }
    }

    Rectangle {
        anchors.fill: parent
        color: "#000000"
        opacity: 0.76
    }

    MouseArea {
        anchors.fill: parent
        enabled: root.overviewOpen
        z: 1
        onClicked: root.closeOverview()
    }

    Item {
        id: keyboardFocus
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
                    root.moveSpecialSelection(-1)
                else
                    root.moveNormalSelection(-1)
                event.accepted = true
            } else if (event.key === Qt.Key_Right ||
                       event.key === Qt.Key_L) {
                if (root.selectedKind === "special")
                    root.moveSpecialSelection(1)
                else
                    root.moveNormalSelection(1)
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
                const id = event.key === Qt.Key_0
                    ? 10
                    : event.key - Qt.Key_0
                for (const item of root.normalItems) {
                    if (Number(item.name) === id) {
                        root.selectedKind = "normal"
                        root.selectedNormal = item.name
                        root.selectedSpecial = ""
                        break
                    }
                }
                event.accepted = true
            }
        }

        Column {
            anchors.centerIn: parent
            spacing: 40
            width: parent.width

            Row {
                id: normalRow
                anchors.horizontalCenter: parent.horizontalCenter
                spacing: root.previewGap

                Repeater {
                    model: root.normalItems

                    delegate: Item {
                        id: normalPreview
                        required property var modelData

                        readonly property bool selected:
                            root.selectedKind === "normal"
                            && root.selectedNormal === modelData.name
                        readonly property bool primary:
                            root.isPrimaryNormal(modelData.name)
                        readonly property var addresses:
                            root.windowAddresses(modelData.name)

                        width: root.normalPreviewWidth(modelData.name)
                        height: root.normalPreviewHeight(modelData.name)
                            + root.labelHeight

                        Behavior on width {
                            NumberAnimation {
                                duration: 220
                                easing.type: Easing.OutCubic
                            }
                        }
                        Behavior on height {
                            NumberAnimation {
                                duration: 220
                                easing.type: Easing.OutCubic
                            }
                        }
                        Behavior on x {
                            NumberAnimation {
                                duration: 220
                                easing.type: Easing.OutCubic
                            }
                        }

                        Rectangle {
                            id: normalFrame
                            anchors {
                                top: parent.top
                                left: parent.left
                                right: parent.right
                            }
                            height: parent.height - root.labelHeight
                            color: "#090909"
                            border.width: normalPreview.selected ? 2 : 1
                            border.color: normalPreview.selected
                                ? root.fg
                                : modelData.active ? root.fgMid : root.fgDim
                        }

                        Column {
                            anchors {
                                fill: normalFrame
                                margins: normalPreview.primary ? 18 : 8
                            }
                            spacing: normalPreview.primary ? 10 : 4
                            visible: normalPreview.addresses.length > 0

                            Repeater {
                                model: normalPreview.addresses.slice(0, 4)

                                delegate: Rectangle {
                                    required property var modelData
                                    width: parent.width
                                    height: root.windowTileHeight(
                                        parent.height,
                                        normalPreview.addresses.slice(0, 4).length,
                                        normalPreview.primary)
                                    color: "#111111"
                                    border.width: 1
                                    border.color: "#3a3a3a"

                                    Text {
                                        anchors {
                                            fill: parent
                                            leftMargin: normalPreview.primary ? 12 : 6
                                            rightMargin: normalPreview.primary ? 12 : 6
                                        }
                                        verticalAlignment: Text.AlignVCenter
                                        text: {
                                            const record = WindowState.recordOf(modelData)
                                            return record && record.cls
                                                ? record.cls
                                                : "Window"
                                        }
                                        color: normalPreview.primary
                                            ? root.fgMid
                                            : root.fgDim
                                        font.family: "Archivo"
                                        font.pixelSize: normalPreview.primary ? 14 : 9
                                        elide: Text.ElideRight
                                    }
                                }
                            }
                        }

                        Text {
                            anchors {
                                left: parent.left
                                right: parent.right
                                bottom: parent.bottom
                            }
                            height: root.labelHeight
                            horizontalAlignment: Text.AlignHCenter
                            verticalAlignment: Text.AlignVCenter
                            text: modelData.label
                            color: normalPreview.selected
                                ? root.fg
                                : modelData.active ? root.fgMid : root.fgDim
                            font.family: "Noto Sans"
                            font.pixelSize: normalPreview.primary ? 20 : 16
                        }

                        Text {
                            anchors.centerIn: normalFrame
                            visible: normalPreview.addresses.length === 0
                            text: "Empty desktop"
                            color: root.fgDim
                            font.family: "Archivo"
                            font.pixelSize: root.bodySize
                        }

                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.changeNormal(modelData.name)
                        }
                    }
                }
            }

            Column {
                anchors.horizontalCenter: parent.horizontalCenter
                spacing: 14
                visible: root.specialItems.length > 0

                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: "SPECIAL"
                    color: root.fgDim
                    font.family: "Archivo"
                    font.pixelSize: 11
                    font.letterSpacing: 2
                }

                Row {
                    anchors.horizontalCenter: parent.horizontalCenter
                    spacing: 14

                    Repeater {
                        model: root.specialItems

                        delegate: Item {
                            id: specialPreview
                            required property var modelData
                            readonly property bool selected:
                                root.selectedKind === "special"
                                && root.selectedSpecial === modelData.name
                            readonly property var addresses:
                                root.windowAddresses("special:" + modelData.name)

                            width: specialPreview.selected ? 180 : 150
                            height: 110

                            Behavior on width {
                                NumberAnimation {
                                    duration: 180
                                    easing.type: Easing.OutCubic
                                }
                            }

                            Rectangle {
                                id: specialFrame
                                anchors {
                                    top: parent.top
                                    left: parent.left
                                    right: parent.right
                                }
                                height: 84
                                color: "#090909"
                                border.width: specialPreview.selected ? 2 : 1
                                border.color: specialPreview.selected
                                    ? root.fg
                                    : modelData.active ? root.fgMid : root.fgDim
                            }

                            Column {
                                anchors {
                                    fill: specialFrame
                                    margins: 8
                                }
                                spacing: 4

                                Repeater {
                                    model: specialPreview.addresses.slice(0, 2)

                                    delegate: Rectangle {
                                        required property var modelData
                                        width: parent.width
                                        height: Math.max(14, (parent.height - 4) / 2)
                                        color: "#111111"
                                        border.width: 1
                                        border.color: "#3a3a3a"

                                        Text {
                                            anchors {
                                                fill: parent
                                                leftMargin: 7
                                                rightMargin: 7
                                            }
                                            verticalAlignment: Text.AlignVCenter
                                            text: {
                                                const record = WindowState.recordOf(modelData)
                                                return record && record.cls
                                                    ? record.cls
                                                    : "Window"
                                            }
                                            color: root.fgDim
                                            font.family: "Archivo"
                                            font.pixelSize: 9
                                            elide: Text.ElideRight
                                        }
                                    }
                                }
                            }

                            Text {
                                anchors {
                                    left: parent.left
                                    right: parent.right
                                    bottom: parent.bottom
                                }
                                height: 26
                                horizontalAlignment: Text.AlignHCenter
                                verticalAlignment: Text.AlignVCenter
                                text: modelData.label
                                color: specialPreview.selected
                                    ? root.fg
                                    : modelData.active ? root.fgMid : root.fgDim
                                font.family: "Archivo"
                                font.pixelSize: 13
                            }

                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.changeSpecial(modelData.name)
                            }
                        }
                    }
                }
            }

            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                text: "← → select     Enter switch     Esc close"
                color: root.fgDim
                font.family: "Archivo"
                font.pixelSize: 12
            }
        }
    }
}
