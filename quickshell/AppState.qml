pragma Singleton
import Quickshell
import QtQuick

// State shared between the bar and the dashboard.
// caffeine: idle inhibitor on/off. The bar's cup and the System page's CAFE
// tile both read and write it here, so the two always agree.
Singleton {
    id: root

    property bool caffeine: false

    function toggleCaffeine() { root.caffeine = !root.caffeine }
}
