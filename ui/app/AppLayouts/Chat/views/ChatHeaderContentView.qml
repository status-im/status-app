import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

import StatusQ.Core
import StatusQ.Core.Theme
import StatusQ.Controls
import StatusQ.Core.Utils as SQUtils

import utils

import shared.views.chat

import AppLayouts.Chat.stores as ChatStores

import "../panels"
import "../controls"

RowLayout {
    id: root

    property alias menuButton: menuButton
    property alias membersButton: membersButton
    property alias searchButton: searchButton

    property ChatStores.RootStore rootStore

    property var mutualContactsModel

    property var chatContentModule: root.rootStore.currentChatContentModule() || null

    property var usersModel
    property bool amIChatAdmin

    property bool showMembersButtonHighlighted
    property bool threadMuted: false
    property bool canOpenThreadParentChat: false
    readonly property bool threadNameEditing: loader.item instanceof ThreadHeader && loader.item.editing

    signal muteThreadRequested(int interval)
    signal unmuteThreadRequested()
    signal threadParentChatRequested()

    signal groupMembersUpdateRequested(string membersPubKeysList)

    signal showPinsRequested()
    signal searchButtonClicked()
    signal displayEditChannelPopup(string chatId,
                                   string chatName,
                                   string chatDescription,
                                   string chatEmoji,
                                   string chatColor,
                                   string chatCategoryId,
                                   int channelPosition,
                                   var deleteDialog,
                                   bool hideIfPermissionsNotMet)

    signal toggleShowMembersRequested

    function beginThreadNameEdit(threadId: string) {
        Qt.callLater(() => {
            if (messageStore.threadId === threadId && loader.item instanceof ThreadHeader)
                loader.item.beginEditing()
        })
    }

    function addRemoveGroupMember() {
        root.state = d.stateMembersSelectorContent
    }

    onChatContentModuleChanged: {
        // Initialization:
        root.state = d.stateInfoButtonContent
    }

    QtObject {
        id: d

        readonly property string stateInfoButtonContent: ""
        readonly property string stateMembersSelectorContent: "selectingMembers"

        readonly property bool selectingMembers: root.state === stateMembersSelectorContent
    }

    ChatStores.MessageStore {
        id: messageStore
        objectName: "chatHeaderMessageStore"
        messageModule: root.chatContentModule ? root.chatContentModule.messagesModule : null
        chatSectionModule: root.rootStore.chatCommunitySectionModule
    }

    Loader {
        id: loader

        Layout.fillWidth: true

        sourceComponent: d.selectingMembers ? membersSelector
                        : messageStore.threadId ? threadHeader : statusChatInfoButton
    }

    RowLayout {
        id: actionButtons

        Layout.fillHeight: true

        visible: !d.selectingMembers

        StatusToolBarButton {
            id: searchButton
            icon.name: "search"
            visible: !messageStore.threadId
            onClicked: root.searchButtonClicked()
            tooltip.text: qsTr("Search")
        }

        StatusToolBarButton {
            id: membersButton
            objectName: "membersButton"
            visible: !!chatContentModule && !messageStore.threadId
            highlighted: root.showMembersButtonHighlighted

            icon.name: "info"
            onClicked: root.toggleShowMembersRequested()

            tooltip.text: qsTr("Info")
        }

        StatusToolBarButton {
            id: menuButton
            objectName: "chatToolbarMoreOptionsButton"
            visible: !messageStore.threadId
            icon.name: "more"

            tooltip.enabled: !(contextMenuLoader.item?.opened ?? false)
            tooltip.text: qsTr("More")

            onClicked: {
                menuButton.highlighted = true

                contextMenuLoader.active = true
                const contextMenu = contextMenuLoader.item

                let originalOpenHandler = contextMenu.openHandler
                let originalCloseHandler = contextMenu.closeHandler

                contextMenu.openHandler = function () {
                    if (!!originalOpenHandler) {
                        originalOpenHandler()
                    }
                }

                contextMenu.closeHandler = function () {
                    menuButton.highlighted = false
                    if (!!originalCloseHandler) {
                        originalCloseHandler()
                    }
                }

                contextMenu.openHandler = originalOpenHandler
                contextMenu.popup(-contextMenu.width + menuButton.width, menuButton.height + 4)
            }

            // Built on demand: the full menu tree is only needed once the
            // More button is clicked
            Loader {
                id: contextMenuLoader
                active: false

                sourceComponent:
                    ChatContextMenuView {
                        id: contextMenu
                        objectName: "moreOptionsContextMenu"
                        showDebugOptions: root.rootStore.isDebugEnabled
                        isSelfChat: contextMenu.chatType === Constants.chatType.oneToOne
                                    && root.rootStore.isCurrentUser(contextMenu.chatId)
                        openHandler: function () {
                            if(!chatContentModule) {
                                console.debug("error on open chat context menu handler - chat content module is not set")
                                return
                            }
                            isCommunityChat = chatContentModule.chatDetails.belongsToCommunity
                            amIChatAdmin = chatContentModule.amIChatAdmin()
                            chatId = chatContentModule.chatDetails.id
                            chatName = chatContentModule.chatDetails.name
                            chatDescription = chatContentModule.chatDetails.description
                            chatEmoji = chatContentModule.chatDetails.emoji
                            chatColor = chatContentModule.chatDetails.color
                            chatIcon = chatContentModule.chatDetails.icon
                            chatType = chatContentModule.chatDetails.type
                            chatMuted = chatContentModule.chatDetails.muted
                            channelPosition = chatContentModule.chatDetails.position
                            hideIfPermissionsNotMet = chatContentModule.chatDetails.hideIfPermissionsNotMet
                        }

                        onMuteChat: (chatId, interval) => {
                            if(!chatContentModule) {
                                console.debug("error on mute chat from context menu - chat content module is not set")
                                return
                            }
                            chatContentModule.muteChat(interval)
                        }

                        onUnmuteChat: chatId => {
                            if(!chatContentModule) {
                                console.debug("error on unmute chat from context menu - chat content module is not set")
                                return
                            }
                            chatContentModule.unmuteChat()
                        }

                        onMarkAllMessagesRead: chatId => {
                            if(!chatContentModule) {
                                console.debug("error on mark all messages read from context menu - chat content module is not set")
                                return
                            }
                            chatContentModule.markAllMessagesRead()
                        }

                        onClearChatHistory: chatId => {
                            if(!chatContentModule) {
                                console.debug("error on clear chat history from context menu - chat content module is not set")
                                return
                            }
                            chatContentModule.clearChatHistory()
                        }

                        onLeaveChat: chatId => {
                            if(!chatContentModule) {
                                console.debug("error on leave chat from context menu - chat content module is not set")
                                return
                            }
                            chatContentModule.leaveChat()
                        }

                        onDeleteCommunityChat: chatId => root.rootStore.removeCommunityChat(chatId)

                        onDisplayProfilePopup: publicKey => Global.openProfilePopup(publicKey)

                        onDisplayEditChannelPopup: chatId => {
                            root.displayEditChannelPopup(chatId, chatName, chatDescription,
                                                         chatEmoji, chatColor,
                                                         chatCategoryId, channelPosition,
                                                         contextMenu.deleteChatConfirmationDialog,
                                                         hideIfPermissionsNotMet);
                        }
                        onAddRemoveGroupMember: {
                            root.addRemoveGroupMember()
                        }
                        onUpdateGroupChatDetails: (chatId, groupName, groupColor, groupImage) => {
                            root.rootStore.chatCommunitySectionModule.updateGroupChatDetails(
                                        chatId,
                                        groupName,
                                        groupColor,
                                        groupImage
                                        )
                        }
                    }
            }
        }
    }

    Component {
        id: threadHeader
        ThreadHeader {
            id: selectedThreadHeader

            threadId: messageStore.threadId
            threadLinkToCopyShare: messageStore.createThreadLink(messageStore.chatId, messageStore.threadId)
            threadName: messageStore.threadName
            muted: root.threadMuted
            onMuteRequested: interval => root.muteThreadRequested(interval)
            onUnmuteRequested: root.unmuteThreadRequested()
            parentChatName: {
                if (!messageStore.threadParentChatName)
                    return ""
                const isChannel = messageStore.chatType === Constants.chatType.communityChat
                               || messageStore.chatType === Constants.chatType.publicChat
                const prefix = isChannel ? "# " : ""
                return prefix + messageStore.threadParentChatName
            }
            canOpenParentChat: root.canOpenThreadParentChat
            onParentChatRequested: root.threadParentChatRequested()
            canEdit: messageStore.canEditThread
            pending: messageStore.threadEditPending
            onEditNameRequested: root.beginThreadNameEdit(messageStore.threadId)
            onMarkAsReadRequested: root.rootStore.chatCommunitySectionModule.markAllMessagesRead(messageStore.chatId, messageStore.threadId)
            deletePending: messageStore.threadDeletePending
            followed: messageStore.threadFollowed
            onFollowRequested: messageStore.setThreadFollowed(true)
            onUnfollowRequested: messageStore.setThreadFollowed(false)
            onDeleteRequested: messageStore.deleteThread()
            onRenameRequested: name => messageStore.editThread(name)
            Connections {
                target: messageStore.messageModule
                function onThreadDeleteFinished(error: string) {
                    selectedThreadHeader.deleteFinished(messageStore.threadDeleteErrorMessage(error))
                }
                function onThreadEditFinished(error: string) {
                    selectedThreadHeader.editFinished(error)
                }
            }
        }
    }

    // Chat toolbar content option 1:
    Component {
        id: statusChatInfoButton

        StatusChatInfoButton {
            readonly property string emojiIcon: chatContentModule? chatContentModule.chatDetails.emoji : "" // Needed for test
            readonly property string assetName: chatContentModule && chatContentModule.chatDetails.icon

            objectName: "chatInfoBtnInHeader"
            leftPadding: 0
            title: {
                const details = chatContentModule?.chatDetails
                if (!details)
                    return ""
                return details.type === Constants.chatType.oneToOne && root.rootStore.isCurrentUser(details.id)
                        ? qsTr("%1 (You)").arg(details.name) : details.name
            }
            identiconName: chatContentModule?.chatDetails?.name ?? ""
            requiresPermissions: chatContentModule ? chatContentModule.chatDetails.requiresPermissions : false
            locked: requiresPermissions && (chatContentModule ? !chatContentModule.chatDetails.canPost : false)
            subTitle: {
                if(!chatContentModule)
                    return ""

                // In some moment in future this should be part of the backend logic.
                // (once we add translation on the backend side)
                switch (chatContentModule.chatDetails.type) {
                case Constants.chatType.privateGroupChat:
                    return qsTr("%n member(s)", "", chatContentModule.usersModule.model.count)
                case Constants.chatType.communityChat:
                    return SQUtils.Utils.linkifyAndXSS(chatContentModule.chatDetails.description).trim()
                default:
                    return ""
                }
            }
            asset.name: assetName
            asset.isImage: chatContentModule && chatContentModule.chatDetails.icon !== ""
            asset.isLetterIdenticon: chatContentModule && chatContentModule.chatDetails.icon === ""
            asset.color: chatContentModule?
                            chatContentModule.chatDetails.type === Constants.chatType.oneToOne ?
                                Utils.colorForPubkey(Theme.palette, chatContentModule.chatDetails.id)
                              : chatContentModule.chatDetails.color
            : ""
            asset.emoji: emojiIcon
            type: chatContentModule ? chatContentModule.chatDetails.type : Constants.chatType.unknown
            pinnedMessagesCount: chatContentModule? chatContentModule.pinnedMessagesModel.count : 0
            muted: chatContentModule? chatContentModule.chatDetails.muted : false

            onPinnedMessagesCountClicked: root.showPinsRequested()

            onUnmute: {
                if(!chatContentModule) {
                    console.debug("error on unmute chat - chat content module is not set")
                    return
                }
                chatContentModule.unmuteChat()
            }

            hoverEnabled: {
                if(!chatContentModule)
                    return false

                return chatContentModule.chatDetails.type !== Constants.chatType.communityChat &&
                        chatContentModule.chatDetails.type !== Constants.chatType.privateGroupChat
            }
            onClicked: {
                switch (chatContentModule.chatDetails.type) {
                case Constants.chatType.oneToOne:
                    Global.openProfilePopup(chatContentModule.chatDetails.id)
                    break;
                }
            }
            onLinkActivated: (link) => Global.requestOpenLink(link)
        }
    }

    // Chat toolbar content option 2:
    Component {
        id: membersSelector

        MembersEditSelectorView {
            contactsModel: root.mutualContactsModel
            usersModel: root.usersModel

            amIChatAdmin: root.amIChatAdmin

            onConfirmed: root.state = d.stateInfoButtonContent
            onRejected: root.state = d.stateInfoButtonContent

            onGroupMembersUpdateRequested: root.groupMembersUpdateRequested(membersPubKeysList)
        }
    }
}
