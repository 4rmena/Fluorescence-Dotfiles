import QtQuick
import "../../services"

Item {
    id: root
    property string header: ""

    height: 84

    Text {
        text: root.header
        color: Colors.fg

        font {
            pixelSize: 56
            family: "Satoshi Medium"
            weight: Font.DemiBold
        }
    }
}
