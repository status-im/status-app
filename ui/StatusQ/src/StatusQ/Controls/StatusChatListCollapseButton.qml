import QtQuick

import StatusQ.Core.Theme

StatusChatListCategoryItemButton {
    id: root

    property bool opened: true

    width: 28
    height: 28
    icon.name: "chevron-down"
    icon.width: 24
    icon.rotation: root.opened ? 0 : 270
    Behavior on icon.rotation {
        RotationAnimation {
            direction: RotationAnimation.Shortest
            duration: ThemeUtils.AnimationDuration.Fast
        }
    }
}
