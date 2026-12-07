import QtQuick
import QtQuick.Controls

import StatusQ.Core
import StatusQ.Core.Theme

Action {
    Theme.style: parent?.Theme.style ?? Theme.Style.Light
    Theme.fontSizeOffset: parent?.Theme.fontSizeOffset ?? 0

    id: root

    enum Type {
        Normal,
        Danger,
        Success,
        Warning
    }

    property int type: StatusAction.Type.Normal
    property bool visibleOnDisabled: false

    property StatusAssetSettings assetSettings: StatusAssetSettings {
        width: root.icon.width
        height: root.icon.height
        rotation: 0
        isLetterIdenticon: false
        imgIsIdenticon: false
        color: root.icon.color
        name: root.icon.name
        hoverColor: root.Theme.palette.statusMenu.hoverBackgroundColor
    }

    property StatusFontSettings fontSettings: StatusFontSettings {
        Theme.fontSizeOffset: root.Theme.fontSizeOffset
    }

    icon.width: 18
    icon.height: 18
    icon.color: {
        if (!root.enabled)
            return root.Theme.palette.baseColor1
        if (type === StatusAction.Type.Danger)
            return root.Theme.palette.dangerColor1
        if (type === StatusAction.Type.Success)
            return root.Theme.palette.successColor1
        if (type === StatusAction.Type.Warning)
            return root.Theme.palette.indirectColor1
        return root.Theme.palette.primaryColor1
    }
}
