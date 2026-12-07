import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

import StatusQ.Core
import StatusQ.Core.Theme
import StatusQ.Controls
import StatusQ.Components
import StatusQ.Popups
import StatusQ.Core.Utils as SQUtils

import shared.controls
import shared.controls.chat.menuItems
import utils

StatusDropdown {
    id: root

    required property string compressedPubKey
    required property var emojiHash
    required property string name
    required property string headerIcon
    required property int colorId
    required property bool usesDefaultName
    required property string bio

    property int currentUserStatus: Constants.currentUserStatus.unknown
    property bool isMobile: SQUtils.Utils.isMobile
    property bool signOutAvailable: true
    property bool passwordSetupAvailable: false
    property bool passwordSetupHighlighted: false

    signal viewProfileRequested
    signal copyLinkRequested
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
    bottomPadding: root.bottomSheet ? 0 : Theme.halfPadding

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
                Layout.bottomMargin: Theme.halfPadding
                spacing: Theme.halfPadding

                StatusUserImage {
                    objectName: "userStatusImage"
                    Layout.alignment: Qt.AlignLeft | Qt.AlignTop
                    name: root.name
                    usesDefaultName: root.usesDefaultName
                    image: root.headerIcon
                    userColor: Utils.colorForColorId(Theme.palette, root.colorId)
                    interactive: false
                    onlineStatus: root.currentUserStatus
                    imageWidth: 60
                    imageHeight: imageWidth
                }
                StatusBaseText {
                    objectName: "userStatusDisplayName"
                    Layout.fillWidth: true
                    font.bold: true
                    font.pixelSize: Theme.fontSize(20)
                    elide: Text.ElideRight
                    text: root.name
                    textFormat: Text.PlainText
                }

                RowLayout {
                    Layout.fillWidth: true
                    StatusBaseText {
                        color: Theme.palette.baseColor1
                        text: Utils.getElidedPk(root.compressedPubKey)
                        HoverHandler {
                            id: keyHoverHandler
                        }
                        StatusToolTip {
                            text: root.compressedPubKey
                            visible: keyHoverHandler.hovered
                        }
                    }
                    CopyButton {
                        Layout.leftMargin: -4
                        Layout.preferredWidth: 16
                        Layout.preferredHeight: 16
                        textToCopy: root.compressedPubKey
                        StatusToolTip {
                            text: qsTr("Copy Chat Key")
                            visible: parent.hovered
                        }
                    }
                }

                StatusBaseText {
                    Layout.fillWidth: true
                    elide: Text.ElideRight
                    maximumLineCount: 1
                    text: root.bio
                }

                EmojiHash {
                    Layout.fillWidth: true
                    emojiHash: root.emojiHash
                    oneRow: true
                }
            }

            StatusMenuSeparator {
                Layout.fillWidth: true
            }

            ActionWrapper {
                action: ViewProfileMenuItem {
                    objectName: "userStatusViewMyProfileAction"
                    onTriggered: {
                        root.viewProfileRequested()
                        root.close()
                    }
                }
            }

            ActionWrapper {
                visible: !root.isMobile
                action: StatusAction {
                    objectName: "userStatusCopyLinkAction"
                    text: qsTr("Copy link to profile")
                    icon.name: "copy"
                    onTriggered: {
                        root.copyLinkRequested()
                        root.close()
                    }
                }
            }

            ActionWrapper {
                visible: root.isMobile
                action: StatusAction {
                    objectName: "userStatusShareProfileAction"
                    text: qsTr("Invite contacts")
                    icon.name: "add-contact"
                    onTriggered: {
                        root.shareOwnProfileRequested()
                        root.close()
                    }
                }
            }

            ActionWrapper {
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

            ActionWrapper {
                visible: root.signOutAvailable
                action: StatusAction {
                    objectName: "userStatusSignOutAction"
                    text: qsTr("Sign out")
                    icon.name: "logout"
                    onTriggered: {
                        root.signOutRequested()
                        root.close()
                    }
                }
            }

            ActionWrapper {
                visible: !root.isMobile
                action: StatusAction {
                    objectName: "userStatusQuitAction"
                    text: qsTr("Quit")
                    icon.name: "close-circle"
                    onTriggered: {
                        root.quitRequested()
                        root.close()
                    }
                }
            }

            StatusMenuSeparator {
                Layout.fillWidth: true
                visible: root.passwordSetupAvailable
            }

            ActionWrapper {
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

            StatusMenuSeparator {
                Layout.fillWidth: true
            }

            ActionWrapper {
                action: OnlineStatusAction {
                    objectName: "userStatusMenuAlwaysOnlineAction"
                    userStatus: Constants.currentUserStatus.alwaysOnline
                    text: qsTr("Always online")
                    icon.name: "statuses/online"
                }
            }

            ActionWrapper {
                action: OnlineStatusAction {
                    objectName: "userStatusMenuInactiveAction"
                    userStatus: Constants.currentUserStatus.inactive
                    text: qsTr("Inactive")
                    icon.name: "statuses/inactive"
                }
            }

            ActionWrapper {
                action: OnlineStatusAction {
                    objectName: "userStatusMenuAutomaticAction"
                    userStatus: Constants.currentUserStatus.automatic
                    text: qsTr("Set status automatically")
                    icon.name: "statuses/automatic"
                }
            }
        }
    }

    component ActionWrapper: StatusMenuItem {
        Layout.fillWidth: true
        horizontalPadding: Theme.defaultSmallPadding
    }

    component OnlineStatusAction: StatusAction {
        required property int userStatus
        checkable: true
        icon.color: "transparent"
        icon.width: 12
        icon.height: 12
        checked: userStatus === root.currentUserStatus
        fontSettings.bold: checked
        onTriggered: {
            root.setCurrentUserStatusRequested(userStatus)
            root.close()
        }
    }
}
