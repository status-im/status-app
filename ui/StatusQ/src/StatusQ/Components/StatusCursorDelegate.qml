import QtQuick

import StatusQ.Core.Theme

Rectangle {
    id: root

    required property bool cursorVisible

    color: Theme.palette.primaryColor1
    implicitWidth: 2
    implicitHeight: 22
    radius: 1
    visible: cursorVisible && d.blinkOn

    QtObject {
        id: d
        property bool blinkOn: true
    }

    Timer {
        id: blinkTimer
        interval: Math.max(1, Qt.styleHints.cursorFlashTime / 2)
        repeat: true
        running: root.cursorVisible
                 && Qt.application.state === Qt.ApplicationActive
                 && Qt.styleHints.cursorFlashTime > 0
        onTriggered: d.blinkOn = !d.blinkOn
        onRunningChanged: {
            if (!running)
                d.blinkOn = true
        }
    }
}
