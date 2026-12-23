import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import QtWebView

import StatusQ
import StatusQ.Core
import StatusQ.Core.Theme
import StatusQ.Controls
import StatusQ.Components
import StatusQ.Popups

import Models
import Storybook

import shared.controls.chat.menuItems

import utils

import AppLayouts.Profile.helpers

import mainui
import mainui.adaptors

SplitView {
    id: root

    orientation: Qt.Vertical

    Logs { id: logs }

    QtObject {
        id: d

        readonly property var sectionsModel: SectionsModel {}

        property bool acVisible

        property int activeSectionType: Constants.appSection.wallet
        property string activeSectionId: "id2"
    }

    Item {
        SplitView.fillWidth: true
        SplitView.fillHeight: true

        Label {
            anchors.centerIn: parent
            visible: secondaryWindow.visible
            text: "Interact with the sidebar in the secondary window"
        }
        Button {
            anchors.centerIn: parent
            text: "Reopen"
            visible: !secondaryWindow.visible
            onClicked: secondaryWindow.visible = true
        }
    }

    Window {
        id: secondaryWindow
        visible: true
        width: 800
        height: 640
        title: "PrimaryNavSidebar"
        color: Theme.palette.statusAppLayout.backgroundColor

        Dialog {
            id: dlg
            objectName: "peekabooDlg"
            width: parent.width * .7
            height: parent.height * .7
            anchors.centerIn: parent
            visible: false
            modal: true
            Label {
                anchors.centerIn: parent
                text: "Peekabooooo!"
            }
            standardButtons: Dialog.Ok
        }

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: 2
            anchors.leftMargin: sidebar.alwaysVisible ? sidebar.width : undefined
            Behavior on anchors.leftMargin {PropertyAnimation {duration: ThemeUtils.AnimationDuration.Fast}}

            WebView {
                Layout.fillWidth: true
                Layout.fillHeight: true
                Layout.verticalStretchFactor: 2
                Layout.leftMargin: !sidebar.alwaysVisible ? sidebar.width * sidebar.position : 0
                url: "https://status.app"
                visible: d.activeSectionType === Constants.appSection.browser
            }

            StatusButton {
                icon.name: "more"
                enabled: !sidebar.alwaysVisible
                onClicked: sidebar.toggle()

                tooltip.text: "Open sidebar"
                tooltip.orientation: StatusToolTip.Orientation.Bottom
            }
            StatusBaseText {
                Layout.fillWidth: true
                wrapMode: Text.Wrap
                text: "Active section type/id: %1/\"%2\"".arg(d.activeSectionType).arg(d.activeSectionId)
            }
            StatusBaseText {
                Layout.fillWidth: true
                wrapMode: Text.Wrap
                text: "Window size: %1x%2".arg(secondaryWindow.width).arg(secondaryWindow.height)
            }
            StatusBaseText {
                Layout.fillWidth: true
                wrapMode: Text.Wrap
                text: sidebar.alwaysVisible ? "alwaysVisible: <b>true</b> (%1)".arg("pushes the content")
                                            : "alwaysVisible: <b>false</b> (%1)".arg("open the sidebar by dragging on the left edge, or click the above button")
            }
            StatusBaseText {
                Layout.fillWidth: true
                wrapMode: Text.Wrap
                text: "Sidebar position: %1".arg(sidebar.position)
            }

            StatusButton {
                text: "Open modal dialog"
                onClicked: dlg.open()
            }

            Item {
                Layout.fillWidth: true
                Layout.fillHeight: true
            }
        }

        PrimaryNavSidebar {
            id: sidebar
            height: parent.height

            PrimaryNavSidebarAdaptor {
                id: sidebarAdaptor
                sectionsModel: d.sectionsModel
                showEnabledSectionsOnly: ctrlShowEnabledSectionsOnly.checked
                marketEnabled: ctrlMarketEnabled.checked
                browserEnabled: ctrlBrowserEnabled.checked
            }

            regularItemsModel: sidebarAdaptor.regularItemsModel
            communityItemsModel: sidebarAdaptor.communityItemsModel
            bottomItemsModel: sidebarAdaptor.bottomItemsModel

            acVisible: d.acVisible
            passwordSetupAvailable: ctrlPasswordSetup.checked
            signOutAvailable: !ctrlPasswordSetup.checked
            profilePasswordSetupHighlighted: ctrlPasswordSetupHighlighted.checked
            acHasUnseenNotifications: ctrlAcHasUnseenNotifications.checked // <- ActivityCenterStore.hasUnseenNotifications
            acUnreadNotificationsCount: ctrlAcUnreadNotificationsCount.value // <- ActivityCenterStore.unreadNotificationsCount

            selfContactDetails: ContactDetails {
                publicKey: "0xdeadbeef"
                compressedPubKey: "zx3shDeadBeef"
                preferredDisplayName: "John Doe"
                largeImage: ModelsData.icons.dribble
                colorId: 7
                usesDefaultName: false
                onlineStatus: Constants.currentUserStatus.automatic
                bio: "Core developer <john.doe@acme.org>\nLorem ipsum dolor sit amet"
            }

            getEmojiHashFn: function(pubKey) { // <- root.utilsStore.getEmojiHash(pubKey)
                if (pubKey === "")
                    return ""

                return["👨🏻‍🍼", "🏃🏿‍♂️", "🌇", "🤶🏿", "🏮","🤷🏻‍♂️", "🤦🏻", "📣", "🤎", "👷🏽", "😺", "🥞", "🔃", "🧝🏽‍♂️"]
            }
            getLinkToProfileFn: function(pubKey) { // <- root.rootStore.contactsStore.getLinkToProfile(pubKey)
                return Constants.userLinkPrefix + pubKey
            }

            communityPopupMenu: Component {
                StatusMenu {
                    id: communityContextMenu

                    required property var model

                    readonly property bool isSpectator: model.spectated && !model.joined

                    StatusAction {
                        text: qsTr("Invite People")
                        icon.name: "share-ios"
                        objectName: "invitePeople"
                    }

                    StatusAction {
                        text: qsTr("Community Info")
                        icon.name: "info"
                    }

                    StatusAction {
                        text: qsTr("Community Rules")
                        icon.name: "text"
                    }

                    StatusMenuSeparator {}

                    MuteChatMenuItem {
                        enabled: !model.muted
                        title: qsTr("Mute Community")
                    }

                    StatusAction {
                        enabled: model.muted
                        text: qsTr("Unmute Community")
                        icon.name: "notification"
                    }

                    StatusAction {
                        text: qsTr("Mark as read")
                        icon.name: "check-circle"
                    }

                    StatusAction {
                        text: qsTr("Edit Shared Addresses")
                        icon.name: "wallet"
                        enabled: {
                            if (model.memberRole === Constants.memberRole.owner || communityContextMenu.isSpectator)
                                return false
                            return true
                        }
                    }

                    StatusMenuSeparator { visible: leaveCommunityMenuItem.enabled }

                    StatusAction {
                        id: leaveCommunityMenuItem
                        objectName: "leaveCommunityMenuItem"
                        // allow to leave community for the owner in non-production builds
                        enabled: model.memberRole !== Constants.memberRole.owner || !production
                        text: {
                            if (communityContextMenu.isSpectator)
                                return qsTr("Close Community")
                            return qsTr("Leave Community")
                        }
                        icon.name: communityContextMenu.isSpectator ? "close-circle" : "arrow-left"
                        type: StatusAction.Type.Danger
                    }
                }
            }

            thirdpartyServicesEnabled: ctrlThirdPartyServices.checked

            onItemActivated: function (sectionType, sectionId) {
                logs.logEvent("onItemActivated", ["sectionType", "sectionId"], arguments)
                d.sectionsModel.setActiveSection(sectionId)
                d.activeSectionType = sectionType
                d.activeSectionId = sectionId
            }
            onActivityCenterRequested: function (shouldShow) {
                logs.logEvent("onActivityCenterRequested", ["shouldShow"], arguments)
                d.acVisible = shouldShow
            }
            onSetCurrentUserStatusRequested: function (status) {
                selfContactDetails.onlineStatus = status
                logs.logEvent("onSetCurrentUserStatusRequested", ["status"], arguments) // <- root.rootStore.setCurrentUserStatus(status)
            }
            onViewProfileRequested: function(pubKey) {
                logs.logEvent("onViewProfileRequested", ["pubKey"], arguments) // <- Global.openProfilePopup(pubKey)
            }
            onShareOwnProfileRequested: logs.logEvent("onShareOwnProfileRequested", [], arguments)
            onSettingsRequested: logs.logEvent("onSettingsRequested")
            onSetPasswordRequested: logs.logEvent("onSetPasswordRequested")
            onCreateOrLoginRequested: logs.logEvent("onCreateOrLoginRequested")
            onSignOutRequested: logs.logEvent("onSignOutRequested")
            onQuitRequested: logs.logEvent("onQuitRequested")
        }
    }

    LogsAndControlsPanel {
        SplitView.minimumHeight: 330
        SplitView.preferredHeight: 330
        SplitView.fillWidth: true

        logsView.logText: logs.logText

        RowLayout {
            anchors.fill: parent

            ColumnLayout {
                Label { text: "Sections config:" }
                Switch {
                    id: ctrlShowEnabledSectionsOnly
                    text: "Show enabled sections only"
                    checked: true
                }
                Switch {
                    id: ctrlMarketEnabled
                    text: "Market enabled"
                    checked: true
                }
                Switch {
                    id: ctrlBrowserEnabled
                    text: "Browser enabled"
                    checked: true
                }
                Switch {
                    id: ctrlThirdPartyServices
                    text: "Third party services enabled"
                    checked: true
                }
                Switch {
                    id: ctrlPasswordSetup
                    text: "Password setup (zero onboarded)"
                }
                Switch {
                    id: ctrlPasswordSetupHighlighted
                    text: "Password setup highlighted (banner closed)"
                    enabled: ctrlPasswordSetup.checked
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                Label { text: "Activity Center:" }
                Switch {
                    id: ctrlAcHasUnseenNotifications
                    text: "Has unseen notifications"
                    checked: true
                }
                RowLayout {
                    Label { text: "Notifications count:" }
                    SpinBox {
                        id: ctrlAcUnreadNotificationsCount
                        from: 0
                        to: 101
                        value: 4
                        editable: true
                    }
                }
                Item { Layout.fillHeight: true }
            }
        }
    }
}

// category: Panels
// status: good
// https://www.figma.com/design/pJgiysu3rw8XvL4wS2Us7W/DS?node-id=3948-44690&m=dev
