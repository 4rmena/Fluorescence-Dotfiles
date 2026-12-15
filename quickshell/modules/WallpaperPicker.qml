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
    color: "#cc15151f"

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

    GridView {
        id: grid
        anchors.fill: parent
        anchors.margins: 24
        cellWidth: 220
        cellHeight: 160
        model: wallpapers
        clip: true

        visible: picker.thumbnailsReady

        focus: true
        keyNavigationEnabled: true

        onCountChanged: {
            if (currentIndex < 0 && count > 0)
                currentIndex = 0
        }

        Keys.onEscapePressed: event => {
            picker.visible = false
            event.accepted = true
        }

        Keys.onReturnPressed: event => {
            if (currentItem)
                currentItem.selectWallpaper()
            event.accepted = true
        }

        Keys.onEnterPressed: event => {
            if (currentItem)
                currentItem.selectWallpaper()
            event.accepted = true
        }

        delegate: Rectangle {
            id: tile
            property bool busy: false
            required property int index
            required property string filePath
            required property string fileName

            width: grid.cellWidth - 12
            height: grid.cellHeight - 12
            color: "#33333d"
            clip: true

            function selectWallpaper() {
                if (busy)
                    return

                busy = true
                picker.statusMessage = ""
                checkImage.running = true
            }

            Image {
                anchors.fill: parent
                source: `${picker.thumbnailDir}/${fileName}.jpg`
                fillMode: Image.PreserveAspectCrop
                asynchronous: true

                sourceSize.width: width
                sourceSize.height: height
                
            }

            MouseArea {
                anchors.fill: parent
                onClicked: {
                    grid.currentIndex = index
                    tile.selectWallpaper()
                }
            }

            Rectangle {
                anchors.fill: parent
                color: "transparent"
                border.color: "#FFFFFF"
                border.width: grid.currentIndex === index ? 3 : 0
                z: 2
            }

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
