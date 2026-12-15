import QtQuick
import QtQuick.Controls

import StatusQ.Components
import StatusQ.Controls
import StatusQ.Core
import StatusQ.Core.Theme

import utils

/**
  * One destination row of the share picker: avatar, name, per-type subtitle
  * (contact: elided compressed key + online dot; group: members count;
  * community channel: "#name" + community name, thread: parent chat) and a trailing checkbox.
  * A tap anywhere on the row, checkbox included, emits toggled(chatId) once;
  * the checked state is owned by the host.
  */
StatusListItem {
    id: root

    required property string chatId
    required property string name
    required property string color
    required property int colorId
    required property string icon
    required property string emoji
    required property int chatType
    required property int membersCount
    required property int onlineStatus
    required property string sectionName

    property string threadId
    property string selfChatId
    property string communityThumbnail
    property string parentChatName

    property bool checked: false
    // False while the selection is full: the row can't be ticked, only unticked.
    property bool selectable: true

    signal toggled(string chatId)

    QtObject {
        id: d

        readonly property bool isThread: root.threadId !== ""
        readonly property bool isContact: root.chatType === Constants.chatType.oneToOne
        readonly property bool isSelfChat: isContact && !isThread
                                           && root.selfChatId !== "" && root.chatId === root.selfChatId
        readonly property bool isGroup: root.chatType === Constants.chatType.privateGroupChat
        readonly property bool isChannel: root.chatType === Constants.chatType.communityChat
    }

    implicitHeight: 56
    leftPadding: 8
    rightPadding: 12 - checkBox.rightPadding

    title: {
        if (d.isSelfChat)
            return qsTr("%1 (You)").arg(root.name)
        if (d.isChannel && !d.isThread)
            return "#" + root.name
        return root.name
    }
    statusListItemTitle.font.weight: !d.isThread && (d.isContact || d.isGroup) ? Font.DemiBold : Font.Normal
    statusListItemTitle.leftPadding: d.isThread ? 16 : 0

    Loader {
        parent: root.statusListItemTitle
        anchors.left: parent.left
        anchors.verticalCenter: parent.verticalCenter
        active: d.isThread
        sourceComponent: StatusIcon {
            objectName: "shareDestinationThreadIcon"
            width: 12
            height: 12
            icon: "thread"
            color: root.statusListItemTitle.color
        }
    }

    subTitle: {
        if (d.isThread)
            return d.isChannel ? qsTr("%1 › #%2").arg(root.sectionName).arg(root.parentChatName)
                               : root.parentChatName
        if (d.isContact)
            return Utils.getElidedCompressedPk(root.chatId)
        if (d.isGroup)
            return qsTr("%n member(s)", "", root.membersCount)
        return root.sectionName
    }
    highlighted: root.checked
    enabled: root.checked || root.selectable
    opacity: enabled ? 1 : ThemeUtils.disabledOpacity
    bgColor: {
        if (root.checked)
            return Theme.palette.primaryColor3
        if (sensor.containsMouse)
            return Theme.palette.baseColor2
        return Theme.palette.statusListItem.backgroundColor
    }

    statusListItemIcon {
        name: d.isThread ? root.parentChatName : root.name
        active: true
        badge.visible: d.isContact
        badge.color: root.onlineStatus === Constants.onlineStatus.online ? Theme.palette.successColor1 : Theme.palette.baseColor1
        badge.border.color: root.bgColor
    }
    Loader {
        parent: root.statusListItemIcon
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        z: 1
        active: d.isChannel && root.communityThumbnail !== ""
        sourceComponent: StatusRoundedImage {
            objectName: "shareDestinationCommunityBadge"
            width: 14
            height: 14
            border.width: 1
            border.color: root.bgColor
            image.source: root.communityThumbnail
            image.fillMode: Image.PreserveAspectCrop
        }
    }

    asset.width: 36
    asset.height: 36
    asset.color: root.color ? root.color : Utils.colorForColorId(Theme.palette, root.colorId)
    asset.name: root.icon
    asset.emoji: root.emoji
    asset.charactersLen: 2

    components: [
        StatusCheckBox {
            id: checkBox
            objectName: "shareDestinationCheckBox"
            Accessible.name: d.isSelfChat ? root.title : root.name
            checkable: false
            checked: root.checked
            leftSide: false
            // Display-only: pointer input falls through to the row, the single tap target.
            // A touch drag leaves a Control hovered, which drew a faded tick on unticked rows.
            hoverEnabled: false
            containmentMask: QtObject {
                function contains(point: point): bool { return false }
            }
            onClicked: root.toggled(root.chatId)
        }
    ]

    onClicked: root.toggled(root.chatId)
}
