import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import QtQml

import StatusQ
import StatusQ.Core
import StatusQ.Core.Utils
import StatusQ.Controls
import StatusQ.Components
import StatusQ.Core.Theme

import Models
import Storybook

import SortFilterProxyModel

import utils
import shared.popups

SplitView {
    id: root

    orientation: Qt.Vertical

    Logs { id: logs }

    QtObject {
        id: d
        property int currentUserStatus: Constants.currentUserStatus.automatic
    }

    Pane {
        SplitView.fillWidth: true
        SplitView.fillHeight: true

        Button {
            anchors.centerIn: parent
            text: "Open menu"
            onClicked: contextMenu.open()
        }

        UserStatusContextMenu {
            id: contextMenu
            anchors.centerIn: bottomSheet ? undefined : parent
            visible: true
            modal: false
            closePolicy: Popup.NoAutoClose
            directParent: Overlay.overlay
            isMobile: ctrlIsMobile.checked
            signOutAvailable: !ctrlPasswordSetup.checked
            passwordSetupAvailable: ctrlPasswordSetup.checked
            passwordSetupHighlighted: ctrlPasswordSetupHighlighted.checked
            compressedPubKey: "zxcvdeadbeef"
            emojiHash: ["👨🏻‍🍼", "🏃🏿‍♂️", "🌇", "🤶🏿", "🏮","🤷🏻‍♂️", "🤦🏻",
                "📣", "🤎", "👷🏽", "😺", "🥞", "🔃", "🧝🏽‍♂️"]
            name: "John Doe"
            headerIcon: ctrlHasIcon.checked ? ModelsData.icons.cryptPunks : ""
            colorId: Math.floor(Math.random() * Theme.palette.userCustomizationColors.length)
            usesDefaultName: true//false
            bio: ModelsData.descriptions.mediumLoremIpsum
            currentUserStatus: d.currentUserStatus
            linkToProfile: Constants.userLinkPrefix + compressedPubKey
            onViewProfileRequested: logs.logEvent("onViewProfileRequested")
            onShareOwnProfileRequested: logs.logEvent("onShareOwnProfileRequested")
            onSettingsRequested: logs.logEvent("onSettingsRequested")
            onSetCurrentUserStatusRequested: function(status) {
                logs.logEvent("onSetCurrentUserStatusRequested", ["status"], arguments)
                d.currentUserStatus = status
            }
            onSignOutRequested: logs.logEvent("onSignOutRequested")
            onSetPasswordRequested: logs.logEvent("onSetPasswordRequested")
            onCreateOrLoginRequested: logs.logEvent("onCreateOrLoginRequested")
            onQuitRequested: logs.logEvent("onQuitRequested")
        }
    }

    LogsAndControlsPanel {
        SplitView.minimumHeight: 200
        SplitView.preferredHeight: 200

        logsView.logText: logs.logText

        ColumnLayout {
            Switch {
                id: ctrlIsMobile
                text: "Is mobile"
            }
            Switch {
                id: ctrlPasswordSetup
                text: "Password setup instead of Sign out"
            }
            Switch {
                id: ctrlPasswordSetupHighlighted
                text: "Password setup highlighted (banner closed)"
                enabled: ctrlPasswordSetup.checked
            }
            Switch {
                id: ctrlHasIcon
                text: "Has icon"
                checked: true
            }
        }
    }
}

// category: Popups
// status: good
