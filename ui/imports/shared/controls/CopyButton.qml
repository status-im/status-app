import QtQuick
import QtQuick.Controls

import StatusQ
import StatusQ.Core
import StatusQ.Core.Backpressure
import StatusQ.Core.Theme

import utils

StatusIconWithTooltip {
    id: root

    required property string textToCopy
    // The copy waits until the profile has a password
    property bool revealNeedsPassword: false

    tooltipText: qsTr("Copy to clipboard")

    icon: "copy"
    color: hovered ? Theme.palette.primaryColor1 : Theme.palette.baseColor1

    Binding {
        root.icon: "tiny/checkmark"
        root.color: root.Theme.palette.successColor1
        when: debounceTimer.running
    }

    Binding on tooltipText {
        value: qsTr("Copied")
        when: debounceTimer.running
    }

    onClicked: {
        if (root.revealNeedsPassword) {
            Global.copyOwnAddressRequested(root.textToCopy)
            return
        }
        ClipboardUtils.setText(root.textToCopy)
        debounceTimer.restart()
    }

    Timer {
        id: debounceTimer
        interval: 1500
    }
}
