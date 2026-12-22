import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

import StatusQ
import StatusQ.Core
import StatusQ.Core.Utils as SQUtils
import StatusQ.Core.Theme
import StatusQ.Controls
import StatusQ.Components

import utils
import shared
import shared.controls
import shared.popups
import shared.views.chat

import SortFilterProxyModel

import AppLayouts.Chat.panels
import AppLayouts.Chat.stores

Item {
    id: root
    width: Constants.chatSectionLeftColumnWidth
    height: parent.height

    // Important:
    // We're here in case of ChatSection
    // This module is set from `ChatLayout` (each `ChatLayout` has its own chatSectionModule)
    property var chatSectionModule

    property RootStore store
    property Component threadContextMenu

    property bool isPortraitMode

    QtObject {
        id: d

        readonly property int listContentLeftMarginOffset: 1
        readonly property int listContentLeftMargin: SQUtils.Utils.swipeIndicatorWidth + listContentLeftMarginOffset
        readonly property int scrollBarWidth: Math.max(root.Theme.halfPadding, 8)
        // 1px scrollbar inset and 1px gap before it
        readonly property int scrollBarSpacing: 2

        readonly property SortFilterProxyModel baseModel: SortFilterProxyModel {
            sourceModel: root.chatSectionModule.model
            filters: [
                // Non-archived threads are listed when followed or currently opened.
                AnyOf {
                    ValueFilter {
                        roleName: "isThread"
                        value: false
                    }
                    AllOf {
                        ValueFilter {
                            roleName: "archived"
                            value: false
                        }
                        AnyOf {
                            ValueFilter {
                                roleName: "followed"
                                value: true
                            }
                            ValueFilter {
                                roleName: "active"
                                value: true
                            }
                        }
                    }
                }
            ]
        }
    }

    signal addRemoveGroupMemberClicked()
    signal chatItemClicked(string id)
    signal connectOrFindRequested()
    signal inviteToStatusRequested()
    signal chatToBotRequested()
    signal landingPageRequested()

    // main layout
    ColumnLayout {
        anchors {
            fill: parent
            topMargin: Theme.padding
        }
        spacing: Theme.halfPadding

        // Chat headline row
        MessagesListHeader {
            id: header

            Layout.fillWidth: true
            Layout.leftMargin: Theme.padding
            Layout.rightMargin: Theme.padding

            createChatOpened: root.store.openCreateChat

            onStartChatClicked: {
                if (root.store.openCreateChat) {
                    Global.closeCreateChatView()
                } else {
                    Global.openCreateChatView()
                }
            }
            onConnectOrFindRequested: root.connectOrFindRequested()
            onInviteToStatusRequested: root.inviteToStatusRequested()
            onChatToBotRequested: root.chatToBotRequested()
        }

        // search field
        SearchBox {
            id: searchInput
            readonly property bool isSearching: visible && !!text
            Layout.fillWidth: true
            Layout.leftMargin: Theme.halfPadding
            Layout.rightMargin: d.scrollBarWidth + d.scrollBarSpacing
            Layout.topMargin: 4
            Layout.bottomMargin: 4
            Layout.preferredHeight: 40
            KeyNavigation.tab: channelList
            Keys.onEscapePressed: header.searchChecked = false
            placeholderText: qsTr("Search contacts and groups...")
            visible: header.searchChecked
            onVisibleChanged: {
                clear()
                if (visible) forceActiveFocus()
            }
        }

        // chat list
        StatusChatList {
            id: channelList
            selfChatId: root.store.myPublicKey()
            objectName: "ContactsColumnView_chatList"
            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.leftMargin: d.listContentLeftMargin
            model: SortFilterProxyModel {
                id: filteredModel
                sourceModel: d.baseModel
                filters: [
                    ValueFilter {
                        roleName: "hiddenByCollapsedThreads"
                        value: false
                        enabled: !searchInput.isSearching
                    },
                    SQUtils.SearchFilter {
                        roleName: "name"
                        searchPhrase: searchInput.text
                        enabled: searchInput.isSearching
                    }
                ]
                sorters: FastExpressionSorter {
                    expectedRoles: ["sortTimestamp", "isThread", "position", "itemId", "parentChatId"]
                    expression: {
                        if (modelLeft.sortTimestamp !== modelRight.sortTimestamp)
                            return modelLeft.sortTimestamp > modelRight.sortTimestamp ? -1 : 1

                        if (modelLeft.position !== modelRight.position)
                            return modelLeft.position - modelRight.position

                        const leftChatId = modelLeft.isThread ? modelLeft.parentChatId : modelLeft.itemId
                        const rightChatId = modelRight.isThread ? modelRight.parentChatId : modelRight.itemId
                        if (leftChatId !== rightChatId)
                            return leftChatId < rightChatId ? -1 : 1

                        if (modelLeft.isThread !== modelRight.isThread)
                            return modelLeft.isThread ? 1 : -1

                        return 0
                    }
                }
            }

            highlightItem: !root.store.openCreateChat
            onChatItemSelected: (categoryId, id) => {
                Global.closeCreateChatView()
                root.chatSectionModule.setActiveItem(id)
            }
            onChatItemClicked: (id) => root.chatItemClicked(id)
            onChatItemUnmuted: (id) => root.chatSectionModule.unmuteChat(id)
            onToggleCollapsedThreads: (chatId, collapsed) => root.chatSectionModule.toggleCollapsedThreads(chatId, collapsed)

            threadPopupMenu: root.threadContextMenu

            popupMenu: ChatContextMenuView {
                id: chatContextMenuView
                showDebugOptions: root.store.isDebugEnabled
                isSelfChat: chatContextMenuView.chatType === Constants.chatType.oneToOne
                            && root.store.isCurrentUser(chatContextMenuView.chatId)

                openHandler: function (id) {
                    let jsonObj = root.chatSectionModule.getItemAsJson(id)
                    let obj = JSON.parse(jsonObj)
                    if (obj.error) {
                        console.error("error parsing chat item json object, id: ", id, " error: ", obj.error)
                        close()
                        return
                    }

                    isCommunityChat = root.chatSectionModule.isCommunity()
                    amIChatAdmin = obj.memberRole === Constants.memberRole.owner ||
                            obj.memberRole === Constants.memberRole.admin ||
                            obj.memberRole === Constants.memberRole.tokenMaster
                    chatId = obj.isThread ? obj.parentChatId : obj.itemId
                    chatName = obj.name
                    chatDescription = obj.description
                    chatEmoji = obj.emoji
                    chatColor = obj.color
                    chatIcon = obj.icon
                    chatType = obj.type
                    chatMuted = obj.muted
                    isThread = obj.isThread
                    threadId = obj.isThread ? obj.itemId : ""
                }

                onMuteChat: (chatId, interval) => {
                    root.chatSectionModule.muteChat(chatId, interval)
                }

                onUnmuteChat: (chatId) => {
                    root.chatSectionModule.unmuteChat(chatId)
                }

                onMarkAllMessagesRead: (chatId, threadId) => {
                    root.chatSectionModule.markAllMessagesRead(chatId, threadId)
                }

                onClearChatHistory: (chatId) => {
                    root.chatSectionModule.clearChatHistory(chatId)
                }

                onLeaveChat: (chatId) => {
                    root.chatSectionModule.leaveChat(chatId)
                }

                onDeleteCommunityChat: {
                    // Not Refactored Yet
                }

                onDisplayProfilePopup: (publicKey) => {
                    Global.openProfilePopup(publicKey)
                }

                onUpdateGroupChatDetails: (chatId, groupName, groupColor, groupImage) => {
                    root.chatSectionModule.updateGroupChatDetails(
                                chatId,
                                groupName,
                                groupColor,
                                groupImage
                                )
                }

                onAddRemoveGroupMember: {
                    root.addRemoveGroupMemberClicked()
                }
            }
        }

        StatusButton {
            Layout.alignment: Qt.AlignRight
            Layout.rightMargin: Theme.padding
            Layout.bottomMargin: Theme.padding
            objectName: "getStartedButton"
            text: qsTr("Get started >>")
            type: StatusBaseButton.Type.Primary
            visible: d.baseModel.count <= 6 // 5 + selfchat
                     && (root.isPortraitMode || !!root.chatSectionModule?.activeItem?.id
                         || root.store.openCreateChat)
            onClicked: root.landingPageRequested()
        }
    }
}
