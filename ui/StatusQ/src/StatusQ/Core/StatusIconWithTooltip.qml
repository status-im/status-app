import QtQuick
import QtQuick.Controls

import StatusQ.Core
import StatusQ.Controls

StatusIcon {
    id: root

    Accessible.name: tooltipText

    property string tooltipText

    readonly property bool hovered: tooltipSensor.containsMouse

    signal clicked()

    StatusMouseArea {
        id: tooltipSensor
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: containsMouse ? Qt.PointingHandCursor : undefined
        onClicked: root.clicked()
    }

    StatusLazyToolTip {
        enabled: !!text
        text: root.tooltipText
        centerArrowOnTarget: true
    }
}
