import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

import StatusQ.Core
import StatusQ.Core.Theme
import StatusQ.Controls
import StatusQ.Components
import StatusQ.Popups
import StatusQ.Core.Utils as SQUtils
import StatusQ.Popups.Dialog

import shared.controls
import shared.controls.chat.menuItems
import utils

import AppLayouts.Profile.panels

StatusDropdown {
    id: root

    required property string compressedPubKey
    required property var emojiHash
    required property string name
    required property string headerIcon
    required property int colorId
    required property bool usesDefaultName
    required property string bio
    required property string linkToProfile

    property int currentUserStatus: Constants.currentUserStatus.unknown
    property bool isMobile: SQUtils.Utils.isMobile
    property bool signOutAvailable: true
    property bool passwordSetupAvailable: false
    property bool passwordSetupHighlighted: false

    signal viewProfileRequested
    signal shareOwnProfileRequested
    signal settingsRequested
    signal setCurrentUserStatusRequested(int status)
    signal signOutRequested
    signal setPasswordRequested
    signal createOrLoginRequested
    signal quitRequested

    QtObject {
        id: d

        readonly property int passwordSetupActionType: root.passwordSetupHighlighted ? StatusAction.Type.Warning
                                                                                     : StatusAction.Type.Normal
    }

    implicitWidth: 400
    padding: 0

    // Scrolls when a phone's bottom sheet is shorter than the menu
    contentItem: StatusScrollView {
        id: scrollView

        padding: 0
        contentWidth: availableWidth

        ColumnLayout {
            width: scrollView.availableWidth
            spacing: 0
            ColumnLayout {
                Layout.fillWidth: true
                Layout.margins: Theme.defaultPadding
                spacing: Theme.halfPadding

                RowLayout {
                    Layout.fillWidth: true
                    StatusUserImage {
                        id: userImage
                        objectName: "userStatusImage"
                        Layout.alignment: Qt.AlignLeft | Qt.AlignTop
                        name: root.name
                        usesDefaultName: root.usesDefaultName
                        image: root.headerIcon
                        userColor: Utils.colorForColorId(Theme.palette, root.colorId)
                        interactive: true
                        onlineStatus: root.currentUserStatus
                        statusBadgeIcon: "tiny/chevron-down"
                        imageWidth: 90
                        imageHeight: imageWidth
                        onClicked: userStatusPopup.open()

                        Accessible.role: Accessible.Button
                        Accessible.name: userStatusPopup.title
                        Accessible.onPressAction: userStatusPopup.open()

                        Binding on statusBadgeIcon {
                            value: "tiny/checkmark"
                            when: statusChangeDebounce.running
                        }

                        Timer {
                            id: statusChangeDebounce
                            interval: 1500
                        }

                        StatusDialog {
                            id: userStatusPopup
                            objectName: "userStatusPopup"
                            width: root.width
                            standardButtons: Dialog.NoButton
                            title: qsTr("Online status")

                            contentItem: ColumnLayout {
                                OnlineStatusAction {
                                    objectName: "userStatusMenuAlwaysOnlineAction"
                                    userStatus: Constants.currentUserStatus.alwaysOnline
                                    text: qsTr("Always online")
                                    icon.name: "statuses/online"
                                }
                                OnlineStatusAction {
                                    objectName: "userStatusMenuInactiveAction"
                                    userStatus: Constants.currentUserStatus.inactive
                                    text: qsTr("Inactive")
                                    icon.name: "statuses/inactive"
                                }
                                OnlineStatusAction {
                                    objectName: "userStatusMenuAutomaticAction"
                                    userStatus: Constants.currentUserStatus.automatic
                                    text: qsTr("Set status automatically")
                                    icon.name: "statuses/automatic"
                                }
                            }
                        }
                    }
                    Item { Layout.fillWidth: true }
                    StatusButton {
                        Layout.alignment: Qt.AlignRight | Qt.AlignTop
                        objectName: "userStatusViewMyProfileAction"
                        text: qsTr("Details >")
                        size: StatusBaseButton.Size.Small
                        onClicked: {
                            root.viewProfileRequested()
                            root.close()
                        }
                    }
                }
                StatusBaseText {
                    objectName: "userStatusDisplayName"
                    Layout.fillWidth: true
                    Layout.topMargin: 4
                    font.bold: true
                    font.pixelSize: Theme.fontSize(19)
                    font.weight: Font.DemiBold
                    elide: Text.ElideRight
                    text: root.name
                    textFormat: Text.PlainText
                    Accessible.role: Accessible.StaticText
                    Accessible.name: text
                }

                StatusBaseText {
                    Layout.fillWidth: true
                    elide: Text.ElideRight
                    maximumLineCount: 3
                    wrapMode: Text.Wrap
                    text: root.bio
                }

                Row {
                    Layout.fillWidth: true
                    EmojiHash {
                        anchors.verticalCenter: parent.verticalCenter
                        emojiHash: root.emojiHash
                        oneRow: true
                    }
                    Item { width: 6; height: Theme.padding }
                    Rectangle {
                        anchors.verticalCenter: parent.verticalCenter
                        width: 1
                        height: Theme.padding
                        color: Theme.palette.baseColor1
                    }
                    Item { width: 2; height: Theme.padding }
                    InfoTipButton {
                        anchors.verticalCenter: parent.verticalCenter
                        type: StatusFlatRoundButton.Type.Primary
                        tooltip.text: qsTr("A unique sequence of emojis derived from your chat key, helping others recognise and verify your Status profile")
                    }
                }

                ProfileChatKeyLinkInfoPanel {
                    objectName: "chatKeyLinkInfoPanel"
                    Layout.fillWidth: true
                    Layout.topMargin: 12
                    compressedKey: root.compressedPubKey
                    linkToProfile: root.linkToProfile
                    isMobile: root.isMobile
                    onShowMyQrCodeRequested: root.shareOwnProfileRequested()
                }
            }

            ActionWrapper {
                Layout.topMargin: Theme.halfPadding
                visible: root.passwordSetupAvailable
                action: StatusAction {
                    objectName: "userStatusSetPasswordAction"
                    text: qsTr("Set password for this profile")
                    icon.name: "password"
                    type: d.passwordSetupActionType
                    onTriggered: {
                        root.setPasswordRequested()
                        root.close()
                    }
                }
            }

            ActionWrapper {
                visible: root.passwordSetupAvailable
                action: StatusAction {
                    objectName: "userStatusCreateOrLoginAction"
                    text: qsTr("Create new profile or Log in")
                    icon.name: "profile"
                    type: d.passwordSetupActionType
                    onTriggered: {
                        root.createOrLoginRequested()
                        root.close()
                    }
                }
            }

            ActionWrapper {
                Layout.topMargin: Theme.halfPadding
                action: StatusAction {
                    objectName: "userStatusSettingsAction"
                    text: qsTr("Settings")
                    icon.name: "settings"
                    onTriggered: {
                        root.settingsRequested()
                        root.close()
                    }
                }
            }

            Item {
                Layout.fillWidth: true
                Layout.preferredHeight: Math.ceil(childrenRect.height)
                Layout.margins: Theme.defaultPadding

                StatusButton {
                    anchors.left: parent.left
                    width: (parent.width / 2) - Theme.defaultHalfPadding/2
                    objectName: "userStatusSignOutAction"
                    visible: root.signOutAvailable
                    text: qsTr("Sign out")
                    icon.name: "logout"
                    radius: 10
                    size: StatusBaseButton.Size.Small
                    onClicked: {
                        root.signOutRequested()
                        root.close()
                    }
                }
                StatusButton {
                    anchors.right: parent.right
                    width: (parent.width / 2) - Theme.defaultHalfPadding/2
                    objectName: "userStatusQuitAction"
                    text: qsTr("Quit")
                    icon.name: "quit"
                    radius: 10
                    size: StatusBaseButton.Size.Small
                    onClicked: {
                        root.quitRequested()
                        root.close()
                    }
                }
            }
        }
    }

    component ActionWrapper: StatusMenuItem {
        Layout.fillWidth: true
        horizontalPadding: Theme.defaultPadding
    }

    component OnlineStatusAction: StatusFlatButton {
        required property int userStatus
        Layout.fillWidth: true
        leftPadding: Theme.defaultHalfPadding
        rightPadding: Theme.defaultHalfPadding + checkIcon.width
        textFillWidth: true
        radius: 10
        icon.color: "transparent"
        icon.width: 12
        icon.height: 12
        checked: userStatus === root.currentUserStatus
        font.weight: checked ? Font.DemiBold : Font.Normal
        onClicked: {
            root.setCurrentUserStatusRequested(userStatus)
            statusChangeDebounce.restart()
            userStatusPopup.close()
        }

        StatusIcon {
            id: checkIcon
            anchors.right: parent.right
            anchors.rightMargin: Theme.defaultSmallPadding
            anchors.verticalCenter: parent.verticalCenter
            icon: "check"
            width: 16
            height: 16
            color: Theme.palette.primaryColor1
            visible: parent.checked
        }
    }    
}
