import QtQuick

import StatusQ.Controls
import StatusQ.Core.Utils as SQUtils

// Info icon for tooltip.text; on touch a tap shows the tooltip at once and the target is larger
StatusFlatRoundButton {
    id: root

    Accessible.role: Accessible.HelpBalloon
    Accessible.name: tooltip.text

    property bool shownOnTap: SQUtils.Utils.isMobile

    implicitWidth: SQUtils.Utils.isMobile ? 32 : 24
    implicitHeight: implicitWidth
    icon.width: SQUtils.Utils.isMobile ? 20 : 16
    icon.height: icon.width
    icon.name: "info"
    type: StatusFlatRoundButton.Type.Tertiary
    tooltip.delay: root.shownOnTap ? 0 : -1

    onClicked: {
        if (root.shownOnTap)
            tooltip.shownOnRequest = true
    }
}
