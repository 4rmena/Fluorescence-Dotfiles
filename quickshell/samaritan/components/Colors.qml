import QtQuick

Item {
    id: root

    visible: false
    width: 0
    height: 0

    readonly property color background: "#000000"
    readonly property color primaryText: "#F8F8FF"
    readonly property color secondaryText: "#D6D6D6"
    readonly property color mutedText: "#9A9A9A"
    readonly property color headerText: "#C8C8C8"
    readonly property color triangleColor: "#d92b2b"
    readonly property color bootText: "#AFAFAF"
    readonly property color onlineText: "#FFFFFF"
    readonly property color accessGranted: "#00FF00"
    readonly property color accessDenied: "#FF0000"

    readonly property string mainFont: monoFont.name
    readonly property string headerFont: magdaFont.name
    readonly property string samaritanFont: magdaFont.name

    FontLoader {
        id: monoFont
        source: "../assets/fonts/monoMMM_5.ttf"
    }

    FontLoader {
        id: magdaFont
        source: "../assets/fonts/magdacleanmono-bold.ttf"
    }
}