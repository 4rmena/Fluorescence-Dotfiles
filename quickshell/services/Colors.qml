pragma Singleton
import QtQuick

QtObject {
    readonly property color fg: "#ffffff"   // active / on
    readonly property color fgMid: "#b5b5b5"   // occupied / idle / placeholder
    readonly property color fgDim: "#707070"   // off / empty
}
