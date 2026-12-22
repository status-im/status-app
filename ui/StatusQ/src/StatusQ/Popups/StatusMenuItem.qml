import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

import StatusQ.Core
import StatusQ.Core.Theme
import StatusQ.Components
import StatusQ.Controls
import StatusQ.Core.Utils

MenuItem {
    id: root

    objectName: action ? action.objectName : "StatusMenuItemDelegate"

    spacing: 4
    horizontalPadding: Theme.halfPadding
    verticalPadding: Math.max(16, Theme.padding)

    hoverEnabled: enabled

    property bool visibleOnDisabled: d.isStatusAction ? action.visibleOnDisabled : false
    property real backgroundRadius: 0
    property bool wrapLabel: false

    property bool visualizeShortcuts
    property int rippleOrigin: StatusRipple.RippleOrigin.Pointer

    font.pixelSize: d.fontSettings ? d.fontSettings.pixelSize : d.defaultFontSettings.pixelSize

    icon.width: 18
    icon.height: 18

    QtObject {
        id: d

        readonly property bool isSubMenu: !!root.subMenu
        readonly property bool isStatusSubMenu: isSubMenu && (root.subMenu instanceof StatusMenu)
        readonly property bool subMenuOpened: isSubMenu && root.subMenu.opened
        readonly property bool hasAction: !!root.action
        readonly property bool isStatusAction: d.hasAction && (root.action instanceof StatusAction)
        readonly property bool isStatusDangerAction: (d.isStatusAction && root.action.type === StatusAction.Type.Danger) ||
                                                     (d.isStatusSubMenu && root.subMenu.type === StatusAction.Type.Danger)
        readonly property bool isStatusSuccessAction: (d.isStatusAction && root.action.type === StatusAction.Type.Success) ||
                                                      (d.isStatusSubMenu && root.subMenu.type === StatusAction.Type.Success)
        readonly property bool isStatusWarningAction: (d.isStatusAction && root.action.type === StatusAction.Type.Warning) ||
                                                      (d.isStatusSubMenu && root.subMenu.type === StatusAction.Type.Warning)

        readonly property StatusAssetSettings originalAssetSettings: d.isStatusSubMenu && root.subMenu.assetSettings
                                                             ? root.subMenu.assetSettings
                                                             : d.isStatusAction && root.action.assetSettings
                                                               ? root.action.assetSettings
                                                               : d.defaultAssetSettings

        readonly property StatusAssetSettings assetSettings: StatusAssetSettings {
            // overriden properties
            letterSize: 11

            //icon
            name: d.originalAssetSettings ? d.originalAssetSettings.name : d.defaultAssetSettings.name
            source: d.originalAssetSettings ? d.originalAssetSettings.source : d.defaultAssetSettings.source
            width:  d.originalAssetSettings ? d.originalAssetSettings.width : d.defaultAssetSettings.width
            height: d.originalAssetSettings ? d.originalAssetSettings.height : d.defaultAssetSettings.height
            color: d.originalAssetSettings ? d.originalAssetSettings.color : d.defaultAssetSettings.color
            hoverColor: d.originalAssetSettings ? d.originalAssetSettings.hoverColor : d.defaultAssetSettings.hoverColor
            disabledColor: d.originalAssetSettings ? d.originalAssetSettings.disabledColor : d.defaultAssetSettings.disabledColor
            rotation: d.originalAssetSettings ? d.originalAssetSettings.rotation : d.defaultAssetSettings.rotation
            isLetterIdenticon: d.originalAssetSettings ? d.originalAssetSettings.isLetterIdenticon : d.defaultAssetSettings.isLetterIdenticon
            charactersLen: d.originalAssetSettings ? d.originalAssetSettings.charactersLen : d.defaultAssetSettings.charactersLen
            emoji: d.originalAssetSettings ? d.originalAssetSettings.emoji : d.defaultAssetSettings.emoji

            //icon b
            bgWidth: d.originalAssetSettings ? d.originalAssetSettings.bgWidth : d.defaultAssetSettings.bgWidth
            bgHeight: d.originalAssetSettings ? d.originalAssetSettings.bgHeight : d.defaultAssetSettings.bgHeight
            bgRadius: d.originalAssetSettings ? d.originalAssetSettings.bgRadius : d.defaultAssetSettings.bgRadius
            bgColor: d.originalAssetSettings ? d.originalAssetSettings.bgColor : d.defaultAssetSettings.bgColor

            //image
            isImage: d.originalAssetSettings ? d.originalAssetSettings.isImage : d.defaultAssetSettings.isImage
            imgStatus: d.originalAssetSettings ? d.originalAssetSettings.imgStatus : d.defaultAssetSettings.imgStatus
            imgIsIdenticon: d.originalAssetSettings ? d.originalAssetSettings.imgIsIdenticon : d.defaultAssetSettings.imgIsIdenticon
        }

        readonly property StatusFontSettings fontSettings: d.isStatusSubMenu
                                                           ? root.subMenu.fontSettings
                                                           : d.isStatusAction
                                                             ? root.action.fontSettings
                                                             : d.defaultFontSettings

        readonly property StatusAssetSettings defaultAssetSettings: StatusAssetSettings {
            width: root.icon.width
            height: root.icon.height
            rotation: 0
            // Link to standard Qt properties. Not because it's a good idea,
            // but because it we use it in some places and it will make refactor easier.
            name: d.isSubMenu ? (d.isStatusSubMenu ? root.subMenu.assetSettings.name : "")
                              : (d.hasAction ? root.action.icon.name : root.icon.name)
            source: d.isSubMenu ? (d.isStatusSubMenu ? root.subMenu.assetSettings.source : "")
                                : (d.hasAction ? root.action.icon.source : root.icon.source)
            color: d.isSubMenu ? (d.isStatusSubMenu ? root.subMenu.assetSettings.color : "")
                               : (d.hasAction ? root.action.icon.color : root.icon.color)
        }

        readonly property StatusFontSettings defaultFontSettings: StatusFontSettings {
            bold: root.font.bold
            italic: root.font.italic
        }
    }

    indicator: Item {
        x: root.mirrored ? root.width - width - root.rightPadding : root.leftPadding
        y: root.topPadding + (root.availableHeight - height) / 2

        implicitWidth: 24
        implicitHeight: 24
        visible: d.assetSettings.isLetterIdenticon
                 || d.assetSettings.isImage
                 || !!d.assetSettings.name

        StatusSmartIdenticon {
            anchors.centerIn: parent
            active: parent.visible
            name: root.text
            asset: d.assetSettings
        }
    }

    contentItem: RowLayout {
        StatusBaseText {
            Layout.fillWidth: true
            Layout.fillHeight: true
            readonly property real arrowPadding: root.spacing + (root.subMenu && root.arrow ? root.arrow.width : 0)
            readonly property real indicatorPadding: root.spacing + (root.indicator.visible ? root.indicator.width : 0)

            leftPadding: !root.mirrored ? indicatorPadding : arrowPadding
            rightPadding: root.mirrored ? indicatorPadding : arrowPadding

            horizontalAlignment: Text.AlignLeft
            verticalAlignment: Text.AlignVCenter

            text: root.text
            color: !root.enabled ? Theme.palette.baseColor1
                                 : d.isStatusWarningAction ? Theme.palette.indirectColor1
                                 : d.isStatusDangerAction ? Theme.palette.dangerColor1
                                                          : d.isStatusSuccessAction ? Theme.palette.successColor1 : Theme.palette.directColor1

            font.pixelSize: root.font.pixelSize
            font.bold: d.fontSettings ? d.fontSettings.bold : d.defaultFontSettings.bold
            font.italic: d.fontSettings ? d.fontSettings.italic : d.defaultFontSettings.italic
            wrapMode: root.wrapLabel ? Text.Wrap : Text.NoWrap
            elide: root.wrapLabel ? Text.ElideNone : Text.ElideRight
        }
        StatusBaseText {
            Layout.alignment: Qt.AlignRight
            Layout.fillHeight: true
            visible: root.visualizeShortcuts && !!text
            verticalAlignment: Text.AlignVCenter
            font.pixelSize: root.font.pixelSize
            color: Theme.palette.baseColor1
            text: d.hasAction && !!root.action.shortcut ? StringUtils.shortcutToText(root.action.shortcut) : StringUtils.shortcutToText(root.shortcut)
        }
        StatusIcon {
            Layout.preferredHeight: 16
            Layout.alignment: Qt.AlignRight
            visible: root.checked
            icon: "tiny/checkmark"
            color: Theme.palette.primaryColor1
        }
    }

    arrow: StatusIcon {
        id: arrowIcon
        x: root.mirrored ? root.leftPadding : root.width - width - root.rightPadding
        y: root.topPadding + (root.availableHeight - height) / 2

        height: 16
        visible: d.isSubMenu
        icon: "next"
        color: Theme.palette.directColor1
    }

    background: Rectangle {
        id: menuItemBackground
        radius: root.backgroundRadius
        color: {
            if (d.isStatusWarningAction && root.enabled)
                return hoverHandler.hovered || d.subMenuOpened
                        ? Qt.tint(Theme.palette.warningColor1, Qt.alpha(Theme.palette.indirectColor1, 0.1))
                        : Theme.palette.warningColor1
            if (!hoverHandler.hovered && !d.subMenuOpened)
                return "transparent"
            if (d.isStatusDangerAction)
                return Theme.palette.dangerColor3;
            if (d.isStatusSuccessAction)
                return Theme.palette.successColor3;
            return Theme.palette.statusMenu.hoverBackgroundColor;
        }

        // The ripple only exists to animate a press, so nothing is built until
        // the item is first pressed. AbstractButton sets `pressed` before it
        // emits pressed(), so the ripple is connected in time to catch the very
        // press that created it.
        Loader {
            id: rippleLoader
            anchors.fill: parent
            active: false

            sourceComponent: StatusRipple {
                objectName: "statusMenuItemRipple"
                enabled: root.enabled
                color: d.isStatusWarningAction ? Theme.palette.indirectColor1
                      : d.isStatusDangerAction ? Theme.palette.dangerColor1
                      : d.isStatusSuccessAction ? Theme.palette.successColor1
                                                : Theme.palette.directColor1
                radius: menuItemBackground.radius
                origin: root.rippleOrigin
                button: root
            }
        }
    }

    onPressedChanged: {
        if (root.pressed) {
            if (root.enabled)
                rippleLoader.active = true
        } else if (rippleLoader.item) {
            rippleLoader.item.release()
        }
    }

    HoverHandler {
        id: hoverHandler
        acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
        cursorShape: hovered ? Qt.PointingHandCursor : undefined
        enabled: root.enabled
    }
}
