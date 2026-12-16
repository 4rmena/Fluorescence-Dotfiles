import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import QtQuick
import Qt.labs.folderlistmodel


PanelWindow {
    id: picker
    visible: false

    readonly property string homeDir: Quickshell.env("HOME")
    readonly property string configHome:
        Quickshell.env("XDG_CONFIG_HOME") || `${homeDir}/.config`
    readonly property string cacheHome:
        Quickshell.env("XDG_CACHE_HOME") || `${homeDir}/.cache`

    readonly property string wallpaperDir: `${homeDir}/Pictures/Wallpapers`
    readonly property string thumbnailDir: `${cacheHome}/wallpaper-picker`
    readonly property string thumbnailScript:
        `${configHome}/quickshell/scripts/thumbnails.sh`

    IpcHandler {
        target: "wallpaperPicker"

        function toggle(): void {
            picker.visible = !picker.visible
        }
    }

    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }
    color: "#00000000"

    property bool thumbnailsReady: false
    property string statusMessage: " "

    Process {
        command: ["bash", picker.thumbnailScript]

        Component.onCompleted: running = true

        onExited: (exitCode, exitStatus) => {
            if (exitCode === 0) {
                picker.thumbnailsReady = true
            } else {
                picker.statusMessage =
                    `Thumbnail script failed (exit code ${exitCode})`
            }
        }
    }

    FolderListModel {
        id: wallpapers
        folder: Qt.resolvedUrl(picker.wallpaperDir)
        nameFilters: ["*.jpg", "*.jpeg", "*.png", "*.webp"]
        showDirs: false
        onCountChanged: picker.highlightActiveWallpaper()
    }

    WlrLayershell.keyboardFocus: visible
        ? WlrKeyboardFocus.Exclusive
        : WlrKeyboardFocus.None

    onVisibleChanged: {
        if (visible) {
            currentWallpaperQuery.running = true
            Qt.callLater(() => grid.forceActiveFocus())
        }
    }

    property var activeWallpaperPaths: []

    Process {
        id: currentWallpaperQuery
        command: ["awww", "query"]

        stdout: StdioCollector {
            onStreamFinished: {
                const marker = "currently displaying: image: "
                const paths = []

                for (const line of text.split("\n")) {
                    const markerIndex = line.indexOf(marker)
                    if (markerIndex >= 0)
                        paths.push(line.slice(markerIndex + marker.length).trim())
                }

                picker.activeWallpaperPaths = paths
                picker.highlightActiveWallpaper()
            }
        }
    }

    function highlightActiveWallpaper() {
        for (let i = 0; i < wallpapers.count; i++) {
            const path = wallpapers.get(i, "filePath")
            if (picker.activeWallpaperPaths.includes(path)) {
                grid.currentIndex = i
                return
            }
        }
    }

    Item {
        id: stage
        anchors.fill: parent
        anchors.margins: 24
        clip: true
        focus: true

        property int currentIndex: 0

        Keys.onLeftPressed: event => {
            currentIndex = Math.max(0, currentIndex - 1)
            event.accepted = true
        }

        Keys.onRightPressed: event => {
            currentIndex = Math.min(wallpapers.count - 1, currentIndex + 1)
            event.accepted = true
        }

        function selectCurrentWallpaper() {
            const tile = walls.itemAt(currentIndex)
            if (tile)
                tile.selectWallpaper()
        }

        Keys.onReturnPressed: event => {
            stage.selectCurrentWallpaper()
            event.accepted = true
        }

        Keys.onEnterPressed: event => {
            stage.selectCurrentWallpaper()
            event.accepted = true
        }

        Repeater {
            id: walls
            model: wallpapers

            delegate: Rectangle {
                id: tile

                required property int index
                required property string filePath
                required property string fileName

                readonly property int distanceFromSelected:
                    index - stage.currentIndex

                width: 420
                height: 300
                x: stage.width / 2 - width / 2
                    + distanceFromSelected * 200
                y: stage.height / 2 - height / 2
                scale: Math.max(
                    0.55,
                    1 - Math.abs(distanceFromSelected) * 0.12
                )
                opacity: Math.max(
                    0.25,
                    1 - Math.abs(distanceFromSelected) * 0.2
                )
                z: 100 - Math.abs(distanceFromSelected)
                color: "#33333d"
                clip: true

                Image {
                    anchors.fill: parent
                    source: `${picker.thumbnailDir}/${tile.fileName}.jpg`
                    fillMode: Image.PreserveAspectCrop
                    asynchronous: true
                    sourceSize: Qt.size(width, height)
                }

                MouseArea {
                    anchors.fill: parent
                    onClicked: {
                        stage.currentIndex = tile.index
                        tile.selectWallpaper()
                    }
                }

                Rectangle {
                    anchors.fill: parent
                    color: "transparent"
                    border.color: "#FFFFFF"
                    border.width: stage.currentIndex === tile.index ? 3 : 0
                    z: 2
                }

                function selectWallpaper() {
                    if (busy)
                        return

                    busy = true
                    picker.statusMessage = ""
                    checkImage.running = true
                }

                property bool busy: false

                Process {
                    id: checkImage
                    command: ["test", "-f", filePath]

                    onExited: (exitCode, exitStatus) => {
                        if (exitCode === 0) {
                            applyWallpaper.running = true
                        } else {
                            tile.busy = false
                            picker.statusMessage = `File not found: ${fileName}`
                        }
                    }
                }

                Process {
                    id: applyWallpaper
                    command: ["awww", "img", filePath, "-t", "fade"]

                    onExited: (exitCode, exitStatus) => {
                        tile.busy = false

                        if (exitCode === 0) {
                            picker.visible = false
                        } else {
                            picker.statusMessage = `awww failed (exit code ${exitCode})`
                        }
                    }
                }

            }
        }
    }
}
