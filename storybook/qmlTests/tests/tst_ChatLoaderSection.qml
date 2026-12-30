import QtQuick
import QtTest

import StatusQ
import StatusQ.Components
import StatusQ.Core.Theme
import StatusQ.Layout

import utils

import shared.stores as SharedStores
import shared.stores.send as SendStores

import AppLayouts.stores as AppStores
import AppLayouts.Chat.stores as ChatStores
import AppLayouts.Chat.views
import AppLayouts.Profile.stores as ProfileStores
import AppLayouts.Wallet.stores as WalletStores

import mainui.adaptors
import mainui.sectionLoaders

// Smoke test for the chrome-inverted ChatLoader: the loader-owned
// StatusSectionLayout shows skeletons, the real ChatLayout/ChatView incubates
// asynchronously against mock stores, and the panels swap in.
Item {
    id: root

    readonly property ChatTextAppearance textAppearance: MessageTextAppearance { theme: root.Theme }
    readonly property ChatTextAppearance previewAppearance: ReplyTextAppearance { theme: root.Theme }
    readonly property MessageHeaderServices messageHeaderServices: StatusMessageHeaderServices { theme: root.Theme }

    width: 1000
    height: 760

    property bool sectionActive: true
    property bool sectionCurrent: true
    property bool portraitMode: false
    property bool chromeSized: true
    property bool sessionStores: true
    property bool createChatOpen: false

    SignalSpy { id: inviteToStatusSpy; signalName: "inviteToStatusRequested" }
    SignalSpy { id: connectOrFindSpy; signalName: "connectOrFindRequested" }
    SignalSpy { id: supportBotChatSpy; signalName: "supportBotChatRequested" }

    ListModel { id: chatsModel }
    ListModel { id: messagesModel }
    ListModel { id: secondChatMessages }

    Component {
        id: pendingContactComponent

        QtObject {
            property bool pending: true
            property int contactRequestState: Constants.ContactRequestState.None
        }
    }

    QtObject {
        id: d

        property var contentModules: ({})
        readonly property var mockState: ({ preparedChatId: "" })
        property string activeChatId: ""

        function buildChats(count) {
            chatsModel.clear()
            for (let i = 0; i < count; ++i) {
                chatsModel.append({
                    itemId: "chat-" + i,
                    categoryId: "",
                    name: "Contact " + i,
                    type: Constants.chatType.oneToOne,
                    muted: false,
                    active: false,
                    blocked: false,
                    hasUnreadMessages: false,
                    notificationsCount: 0,
                    highlight: false,
                    icon: "",
                    emoji: "",
                    color: "",
                    colorId: i % 10,
                    sortTimestamp: 0,
                    categoryOpened: true,
                    hidden: false,
                    hiddenByCollapsedThreads: false,
                    usesDefaultName: false,
                    onlineStatus: 1,
                    requiresPermissions: false,
                    locked: false,
                    isCategory: false,
                    isThread: false,
                    parentChatId: "",
                    archived: false,
                    followed: false,
                    position: i,
                    categoryPosition: -1
                })
            }
        }

        function buildMessages(count, model = messagesModel, prefix = "msg-") {
            model.clear()
            const now = Date.now()
            for (let i = 0; i < count; ++i) {
                const own = i % 3 === 1
                const ts = now - (count - i) * 60000
                model.append({
                    id: prefix + i,
                    prevMsgIndex: i - 1,
                    nextMsgIndex: i + 1,
                    prevMsgTimestamp: ts - 60000,
                    nextMsgTimestamp: ts + 60000,
                    prevMsgSenderId: "",
                    prevMsgContentType: Constants.messageContentType.messageType,
                    prevMsgDeleted: false,
                    timestamp: ts,
                    responseToMessageWithId: "",
                    senderId: own ? "0xdeadbeef" : "0xpeer",
                    senderDisplayName: own ? "Me" : "Contact 0",
                    senderOptionalName: "",
                    senderIcon: "",
                    senderIsAdded: true,
                    senderEnsVerified: false,
                    senderTrustStatus: 0,
                    amISender: own,
                    unparsedText: "Message " + i,
                    messageImage: "",
                    messageAttachments: "",
                    contentType: Constants.messageContentType.messageType,
                    sticker: "",
                    stickerPack: -1,
                    outgoingStatus: own ? "sent" : "",
                    resendError: "",
                    mentioned: false,
                    quotedMessageText: "",
                    quotedMessageFrom: "",
                    quotedMessageAuthorDisplayName: "",
                    quotedMessageAuthorName: "",
                    quotedMessageAuthorThumbnailImage: "",
                    quotedMessageAuthorEnsVerified: false,
                    quotedMessageAuthorIsContact: false,
                    quotedMessageContentType: Constants.messageContentType.messageType,
                    quotedMessageDeleted: false,
                    quotedMessageAlbumImagesCount: 0,
                    quotedMessageAlbumMessageImages: "",
                    linkPreviewModel: [],
                    links: "",
                    paymentRequestModel: [],
                    transactionParameters: [],
                    pinned: false,
                    pinnedBy: "",
                    reactions: [],
                    editMode: false,
                    isEdited: false,
                    deleted: false,
                    deletedBy: "",
                    deletedByContactDisplayName: "",
                    deletedByContactIcon: "",
                    gapFrom: 0,
                    gapTo: 0,
                    communityId: "",
                    compressedKey: "",
                    bridgeName: "",
                    albumMessageImages: "",
                    albumImagesCount: 0,
                    usesDefaultName: false
                })
            }
        }

        function contentModuleFor(chatId) {
            if (chatId === "")
                return null
            if (!contentModules[chatId]) {
                contentModules[chatId] = contentModuleComp.createObject(root, {
                    chatId: chatId,
                    chatName: "Contact " + chatId.split("-")[1]
                })
            }
            return contentModules[chatId]
        }

        function setActiveChat(id) {
            for (let i = 0; i < chatsModel.count; ++i) {
                const isActive = chatsModel.get(i).itemId === id
                chatsModel.setProperty(i, "active", isActive)
            }
            d.activeChatId = id
            const content = contentModuleFor(id)
            sectionModuleMock.activeItem = ({ id: id, type: content?.chatType ?? -1 })
            ChatStores.ChatStoresConfig.currentChatContentModule = content
        }
    }

    QtObject {
        id: sectionModuleMock

        property var model: chatsModel
        property var activeItem: ({ id: "" })
        property bool chatsLoaded: false
        property bool amIMember: true
        property bool requiresTokenPermissionToJoin: false
        property bool isWaitingOnNewCommunityOwnerToConfirmRequestToRejoin: false
        property int requestToJoinState: 0
        property bool loadingHistoryMessagesInProgress: false

        function isCommunity() { return false }
        function setActiveItem(id) { d.setActiveChat(id) }
        function prepareChatContentModuleForChatId(chatId) { d.mockState.preparedChatId = chatId }
        function getChatContentModule() { return d.contentModuleFor(d.mockState.preparedChatId) }
        function getItemAsJson(id) { return "{}" }
        function muteChat(chatId, interval) {}
        function unmuteChat(chatId) {}
        function markAllMessagesRead(chatId) {}
        function clearChatHistory(chatId) {}
        function leaveChat(chatId) {}
        function updateGroupChatDetails() {}
        function createOneToOneChat(communityId, pubKey, ensName) {
            setActiveItem(pubKey)
        }
    }

    Component {
        id: contentModuleComp

        QtObject {
            id: contentModule

            property string chatId
            property string chatName
            property string parentChatId: chatId
            property bool getChatIdMisreportsParent: false
            property int chatType: Constants.chatType.oneToOne

            readonly property var chatDetails: QtObject {
                readonly property string id: contentModule.chatId
                readonly property string name: contentModule.chatName
                readonly property int type: contentModule.chatType
                readonly property bool active: contentModule.chatId === d.activeChatId
                readonly property bool muted: false
                readonly property bool hasUnreadMessages: false
                readonly property bool highlight: false
                readonly property string emoji: ""
                readonly property bool canView: true
                readonly property bool canPost: true
                readonly property bool canPostReactions: true
                readonly property bool missingEncryptionKey: false
                readonly property bool isUsersListAvailable: true
                readonly property string color: "#4360DF"
                readonly property string description: ""
            }

            readonly property var messagesModule: QtObject {
                property var model: messagesModel
                readonly property bool loading: false
                readonly property string threadId: contentModule.parentChatId !== contentModule.chatId ? contentModule.chatId : ""
                readonly property string threadName: contentModule.chatName
                readonly property string threadParentChatName: "Contact 0"
                readonly property int chatType: contentModule.chatType
                readonly property bool canEditThread: false
                readonly property bool threadEditPending: false

                signal messageSuccessfullySent()
                signal sendingMessageFailed(string error)
                signal reactionActionFailed()
                signal scrollToMessage(string messageId)
                signal moreMessagesLoaded()

                readonly property var readingPositions: QtObject {
                    property string record
                    function takeJump() { return "" }
                    function getRecord(threadId) { return record }
                    function setRecord(threadId, value) { record = value }
                }

                function getChatId() {
                    return contentModule.getChatIdMisreportsParent ? contentModule.chatId
                                                                 : contentModule.parentChatId
                }
                function loadMoreMessages() { moreMessagesLoaded() }
                function updateKeepUnread(flag) {}
            }

            readonly property var inputAreaModule: QtObject {
                readonly property var preservedProperties: ({ text: "" })
                function clearLinkPreviewCache() {}
                function setText(text) {}
            }

            readonly property QtObject usersModule: QtObject {
                readonly property ListModel model: ListModel {}
            }
            readonly property ListModel pinnedMessagesModel: ListModel {}

            function markAllMessagesRead() {}
            function markMessageRead(id) {}
            function getMyChatId() { return contentModule.chatId }
            function amIChatAdmin() { return false }
        }
    }

    AppStores.RootStore { id: appRootStoreMock }
    AppStores.ContactsStore {
        id: contactsStoreMock

        property var joinedChats: []

        function joinPrivateChat(pubKey) {
            joinedChats.push(pubKey)
            joinedChatsChanged()
        }
    }
    AppStores.AccountSettingsStore { id: accountSettingsStoreMock }
    AppStores.FeatureFlagsStore { id: featureFlagsStoreMock }
    SharedStores.RootStore { id: sharedRootStoreMock }
    SharedStores.CurrenciesStore { id: currenciesStoreMock }
    SharedStores.CommunityTokensStore { id: communityTokensStoreMock }
    SharedStores.NetworkConnectionStore { id: networkConnectionStoreMock }
    SharedStores.NetworksStore { id: networksStoreMock }
    SendStores.TransactionStore { id: transactionStoreMock }
    WalletStores.TokensStore { id: tokensStoreMock }
    WalletStores.WalletAssetsStore { id: walletAssetsStoreMock }
    ProfileStores.AdvancedStore { id: advancedStoreMock }
    ChatStores.CreateChatPropertiesStore { id: createChatPropertiesStoreMock }
    ContactsModelAdaptor {
        id: contactsAdaptorMock
        allContacts: ListModel {}
    }

    Item {
        visible: false
    }

    Loader {
        id: harness
        width: root.chromeSized ? parent.width : 0
        height: parent.height
        active: false

        sourceComponent: ChatLoader {
            textAppearance: root.textAppearance
            previewAppearance: root.previewAppearance
            messageHeaderServices: root.messageHeaderServices
            active: root.sectionActive
            sectionCurrent: root.sectionCurrent

            userUID: "0xdeadbeef"
            sectionName: "Chat"

            rootStore: appRootStoreMock
            contactsStore: root.sessionStores ? contactsStoreMock : null
            accountSettingsStore: accountSettingsStoreMock
            featureFlagsStore: featureFlagsStoreMock
            sharedRootStore: sharedRootStoreMock
            currencyStore: currenciesStoreMock
            communityTokensStore: communityTokensStoreMock
            networkConnectionStore: networkConnectionStoreMock
            networksStore: networksStoreMock
            transactionStore: transactionStoreMock
            tokensStore: tokensStoreMock
            walletAssetsStore: walletAssetsStoreMock
            advancedStore: advancedStoreMock
            createChatPropertiesStore: createChatPropertiesStoreMock
            contactsAdaptor: contactsAdaptorMock
            popupHandler: null
            createChatViewOpened: root.createChatOpen
            isPortraitMode: root.portraitMode
        }
    }

    Component {
        id: createChatPage

        CreateChatView {
            anchors.fill: parent
            visible: root.createChatOpen
            appRootStore: appRootStoreMock
            utilsStore: SharedStores.UtilsStore {}
            mutualContactsModel: ListModel {}
            allContactsModel: mutualContactsModel
            createChatPropertiesStore: createChatPropertiesStoreMock
            rootStore: ChatStores.RootStore {
                isChatSectionModule: true
                contactsStore: contactsStoreMock
            }

            Connections {
                target: Global
                function onCloseCreateChatView() { root.createChatOpen = false }
            }
        }
    }

    TestCase {
        name: "ChatLoaderSection"
        when: windowShown

        function init() {
            // Code queued with Qt.callLater must not run on a view torn down
            // in the meantime (a chat or section switch).
            failOnWarning(/QQmlVMEMetaObject: Internal error|exception occurred during delayed function evaluation/)
            ChatStores.ChatStoresConfig.chatSectionModule = sectionModuleMock
            d.buildChats(300)
            d.buildMessages(150)
            d.setActiveChat("chat-0")
            sectionModuleMock.chatsLoaded = true
            accountSettingsStoreMock.chatLandingPage = false
        }

        function cleanup() {
            harness.active = false
            harness.visible = true
            ChatStores.ChatStoresConfig.chatSectionModule = null
            ChatStores.ChatStoresConfig.currentChatContentModule = null
            d.contentModules = ({})
            secondChatMessages.clear()
            inviteToStatusSpy.target = null
            inviteToStatusSpy.clear()
            connectOrFindSpy.target = null
            connectOrFindSpy.clear()
            supportBotChatSpy.target = null
            supportBotChatSpy.clear()
            root.sectionActive = true
            root.sectionCurrent = true
            root.portraitMode = false
            root.chromeSized = true
            root.sessionStores = true
            contactsStoreMock.joinedChats = []
            accountSettingsStoreMock.showUsersList = false
            sectionModuleMock.chatsLoaded = false
            appRootStoreMock.setNavToMsgDetailsFlag(false)
            root.createChatOpen = false
        }

        // The chrome is up, as in the app, before the section loads
        function makePortraitChrome(expectedPanel = StatusSectionLayout.LeftPanel) {
            root.portraitMode = true
            root.sectionActive = false
            harness.active = true
            const layout = findChild(harness.item, "sectionChrome")
            layout.criteria = [true, true]
            tryCompare(layout, "isPortrait", true)
            // The app starts in portrait: no rotation under way
            tryCompare(layout, "geometryTransitionOngoing", false)
            compare(layout.currentIndex, expectedPanel)
            return layout
        }

        function test_portraitWithOnlyUnselectedSelfChatStartsOnTheLandingPage() {
            d.buildChats(1)
            chatsModel.setProperty(0, "itemId", "0xdeadbeef")
            d.setActiveChat("")
            // A new profile's default
            accountSettingsStoreMock.chatLandingPage = true
            accountSettingsStoreMock.showUsersList = true
            const layout = makePortraitChrome(StatusSectionLayout.CentralPanel)
            const loader = harness.item
            const view = findChild(layout, "portraitLoader").item.contentItem
            const positions = []
            const record = () => positions.push(view.contentX)
            view.contentXChanged.connect(record)

            root.sectionActive = true
            compare(layout.currentIndex, StatusSectionLayout.CentralPanel)

            // Up before the section has loaded
            verify(loader.status !== Loader.Ready)
            const standInSlot = findChild(loader, "centerPanelSkeleton")
            verify(!!findChild(standInSlot, "emptyChatPanelImage"))
            waitForRendering(layout)

            // Fills the panel's slot, as the loaded page will
            const standIn = findChild(standInSlot, "emptyChatPanelImage").parent
            verify(standIn.visible)
            compare(standInSlot.width, layout.centerPanelSlotWidth)
            compare(standInSlot.height, layout.centerPanelSlotHeight)
            compare(standIn.mapToItem(standInSlot, 0, 0, standIn.width, standIn.height),
                    Qt.rect(0, 0, standInSlot.width, standInSlot.height))

            // Until the loaded page takes over
            tryVerify(() => !standInSlot.item, 60000)
            compare(loader.status, Loader.Ready)
            compare(loader.item.centerPanel.status, Loader.Ready)
            // A slide the members list flag sets off would have started by now
            wait(500)
            view.contentXChanged.disconnect(record)

            const landingPage = findChild(loader.item, "emptyChatPanelImage").parent
            const pageSlot = loader.item.centerPanel
            verify(landingPage.visible)
            compare(landingPage.mapToItem(pageSlot, 0, 0, landingPage.width, landingPage.height),
                    Qt.rect(0, 0, pageSlot.width, pageSlot.height))

            compare(layout.currentIndex, StatusSectionLayout.CentralPanel)
            compare(layout.showRightPanel, false)
            compare(accountSettingsStoreMock.showUsersList, false)
            compare(accountSettingsStoreMock.chatLandingPage, true)
            const landingPageX = view.currentItem.x
            verify(landingPageX > 0)
            verify(positions.every(x => x === 0 || x === landingPageX),
                   "slid through " + JSON.stringify(positions))
        }

        function test_portraitWithChatsStartsOnTheList() {
            const layout = makePortraitChrome()
            const loader = harness.item

            root.sectionActive = true
            compare(layout.currentIndex, StatusSectionLayout.LeftPanel)
            verify(!findChild(loader, "emptyChatPanelImage"))

            tryCompare(loader, "status", Loader.Ready, 60000)
            wait(500)
            compare(layout.currentIndex, StatusSectionLayout.LeftPanel)
            compare(accountSettingsStoreMock.chatLandingPage, false)
        }

        // A later start shows the section before its chats are loaded
        function test_portraitOpensOnTheLandingPageRememberedFromTheLastStart() {
            d.buildChats(0)
            d.setActiveChat("")
            accountSettingsStoreMock.chatLandingPage = true
            const layout = makePortraitChrome(StatusSectionLayout.CentralPanel)
            const loader = harness.item
            verify(!!findChild(findChild(loader, "centerPanelSkeleton"), "emptyChatPanelImage"))

            root.sectionActive = true
            tryCompare(loader, "status", Loader.Ready, 60000)
            wait(500)
            compare(layout.currentIndex, StatusSectionLayout.CentralPanel)
            compare(accountSettingsStoreMock.chatLandingPage, true)
        }

        function test_portraitOpensOnTheLandingPageWhenTheProfilesSettingsComeLater() {
            d.buildChats(0)
            d.setActiveChat("")
            const layout = makePortraitChrome()

            accountSettingsStoreMock.chatLandingPage = true
            tryCompare(layout, "currentIndex", StatusSectionLayout.CentralPanel)
        }

        function test_portraitGoesToTheListWhenChatsCameSinceTheLastStart() {
            accountSettingsStoreMock.chatLandingPage = true
            const layout = makePortraitChrome(StatusSectionLayout.CentralPanel)
            const loader = harness.item

            root.sectionActive = true
            tryCompare(layout, "currentIndex", StatusSectionLayout.LeftPanel)
            tryCompare(accountSettingsStoreMock, "chatLandingPage", false)

            tryCompare(loader, "status", Loader.Ready, 60000)
            wait(500)
            compare(layout.currentIndex, StatusSectionLayout.LeftPanel)
        }

        // The landing page is a place to go back to the list from
        function test_portraitLeavesTheListAloneOnceTheUserWentBackToIt() {
            d.buildChats(0)
            d.setActiveChat("")
            accountSettingsStoreMock.chatLandingPage = true
            const layout = makePortraitChrome(StatusSectionLayout.CentralPanel)
            layout.setCurrentIndex(StatusSectionLayout.LeftPanel)

            root.sectionActive = true
            compare(layout.currentIndex, StatusSectionLayout.LeftPanel)
        }

        // A resumed session builds the section before its window has a size
        function test_portraitOpensOnTheLandingPageOnceTheChromeHasASize() {
            d.buildChats(0)
            d.setActiveChat("")
            accountSettingsStoreMock.chatLandingPage = true
            root.chromeSized = false
            const layout = makePortraitChrome()
            const view = findChild(layout, "portraitLoader").item.contentItem
            const positions = []
            const record = () => positions.push(view.contentX)
            view.contentXChanged.connect(record)

            root.chromeSized = true
            tryCompare(layout, "currentIndex", StatusSectionLayout.CentralPanel)
            wait(500)
            view.contentXChanged.disconnect(record)

            verify(view.currentItem.x > 0)
            compare(positions, [view.currentItem.x])
        }

        // Without a size the window counts as portrait, whatever the device
        function test_landscapeBuiltWithoutASizeKeepsTheMembersListFlag() {
            d.buildChats(0)
            d.setActiveChat("")
            accountSettingsStoreMock.chatLandingPage = true
            accountSettingsStoreMock.showUsersList = true
            root.chromeSized = false
            root.portraitMode = true
            root.sectionActive = false
            harness.active = true
            const layout = findChild(harness.item, "sectionChrome")

            // The size is there before the mode follows it
            root.chromeSized = true
            root.portraitMode = false
            wait(100)

            compare(layout.currentIndex, StatusSectionLayout.LeftPanel)
            compare(accountSettingsStoreMock.showUsersList, true)
        }

        // The flag stays for the chat opened next
        function test_landscapeLandingPageHasNoRightPanel() {
            d.buildChats(1)
            d.setActiveChat("")
            accountSettingsStoreMock.chatLandingPage = true
            accountSettingsStoreMock.showUsersList = true
            root.sectionActive = false
            harness.active = true
            const loader = harness.item
            const layout = findChild(loader, "sectionChrome")
            compare(layout.showRightPanel, false)

            root.sectionActive = true
            tryCompare(loader, "status", Loader.Ready, 60000)
            wait(500)
            verify(findChild(loader.item, "emptyChatPanelImage").parent.visible)
            compare(layout.showRightPanel, false)
            compare(accountSettingsStoreMock.showUsersList, true)

            d.setActiveChat("chat-0")
            tryCompare(layout, "showRightPanel", true)
        }

        function test_portraitOpensOnTheLandingPageWhenTheSizeComesAfterTheSection() {
            d.buildChats(0)
            d.setActiveChat("")
            root.chromeSized = false
            const layout = makePortraitChrome()
            const loader = harness.item

            root.sectionActive = true
            tryCompare(loader, "status", Loader.Ready, 60000)
            compare(layout.currentIndex, StatusSectionLayout.LeftPanel)

            root.chromeSized = true
            tryCompare(layout, "currentIndex", StatusSectionLayout.CentralPanel)
        }

        function test_portraitLeavesTheListAloneWhenTheSizeComesBack() {
            const layout = makePortraitChrome()
            const loader = harness.item
            root.sectionActive = true
            tryCompare(loader, "status", Loader.Ready, 60000)
            compare(layout.currentIndex, StatusSectionLayout.LeftPanel)

            // The last chat is gone since the section opened
            d.buildChats(0)
            d.setActiveChat("")
            root.chromeSized = false
            root.chromeSized = true
            wait(100)
            compare(layout.currentIndex, StatusSectionLayout.LeftPanel)
        }

        function test_portraitStaysOnAChatStartedFromTheLandingPage() {
            d.buildChats(0)
            d.setActiveChat("")
            const layout = makePortraitChrome()
            const loader = harness.item
            root.sectionActive = true
            compare(layout.currentIndex, StatusSectionLayout.CentralPanel)

            // As the support bot's chat, asked for while the section still loads
            verify(loader.status !== Loader.Ready)
            d.buildChats(1)
            d.setActiveChat("chat-0")
            compare(layout.currentIndex, StatusSectionLayout.CentralPanel)

            tryCompare(loader, "status", Loader.Ready, 60000)
            wait(500)
            compare(layout.currentIndex, StatusSectionLayout.CentralPanel)
            compare(accountSettingsStoreMock.chatLandingPage, false)
        }

        function test_portraitKeepsExplicitChatWhenChatsBecomeReady() {
            d.setActiveChat("")
            sectionModuleMock.chatsLoaded = false
            accountSettingsStoreMock.chatLandingPage = true
            const layout = makePortraitChrome(StatusSectionLayout.CentralPanel)
            const loader = harness.item

            root.sectionActive = true
            tryCompare(loader, "status", Loader.Ready, 60000)
            appRootStoreMock.setNavToMsgDetailsFlag(true)
            d.setActiveChat("chat-1")
            // The view can consume the request before the backend marks the model ready.
            tryCompare(appRootStoreMock, "navToMsgDetails", false)
            sectionModuleMock.chatsLoaded = true

            tryCompare(accountSettingsStoreMock, "chatLandingPage", false)
            compare(layout.currentIndex, StatusSectionLayout.CentralPanel)
            tryCompare(loader, "messengerChatVisible", true, 60000)
        }

        function test_portraitOpensExistingChatFromNewChat_data() {
            return [
                { tag: "different-chat", activeChatId: "chat-0" },
                { tag: "already-active", activeChatId: "chat-1" }
            ]
        }

        function test_portraitOpensExistingChatFromNewChat(data) {
            d.buildChats(2)
            d.setActiveChat(data.activeChatId)
            const layout = makePortraitChrome()
            const loader = harness.item
            root.sectionActive = true
            tryCompare(loader, "status", Loader.Ready, 60000)
            compare(layout.currentIndex, StatusSectionLayout.LeftPanel)

            root.createChatOpen = true
            const page = createTemporaryObject(createChatPage, root)
            verify(!!page)
            const selector = findChild(page, "createChatMembersSelector")
            selector.entryAccepted({ _pubKey: "chat-1", userName: "Contact 1", nickName: "" })
            const confirm = findChild(selector, "inlineSelectorConfirmButton")
            verify(confirm.enabled)
            mouseClick(confirm)

            tryCompare(page, "visible", false)
            tryCompare(layout, "currentIndex", StatusSectionLayout.CentralPanel)
            tryCompare(loader, "messengerChatVisible", true, 60000)
            compare(sectionModuleMock.activeItem.id, "chat-1")
        }

        function test_portraitOpensChatRequestedBeforeSectionLoads() {
            d.buildChats(2)
            d.buildMessages(3)
            d.setActiveChat("chat-1")
            sectionModuleMock.chatsLoaded = false
            appRootStoreMock.setNavToMsgDetailsFlag(true)

            const layout = makePortraitChrome()
            const loader = harness.item
            root.sectionActive = true
            tryCompare(loader, "status", Loader.Ready, 60000)
            sectionModuleMock.chatsLoaded = true

            tryCompare(loader, "messengerChatVisible", true, 60000)
            compare(appRootStoreMock.navToMsgDetails, false)
            layout.goToPreviousPanel()
            tryCompare(loader, "messengerChatVisible", false)
            appRootStoreMock.setNavToMsgDetailsFlag(true)

            tryCompare(loader, "messengerChatVisible", true, 60000)
            layout.goToPreviousPanel()
            tryCompare(loader, "messengerChatVisible", false)
            appRootStoreMock.setNavToMsgDetailsFlag(true)

            tryCompare(loader, "messengerChatVisible", true, 5000)
            tryCompare(appRootStoreMock, "navToMsgDetails", false)
            tryCompare(loader.item, "navToMsgDetails", false)
            compare(sectionModuleMock.activeItem.id, "chat-1")
        }

        function test_newRequestSurvivesEarlierAcknowledgment() {
            d.buildChats(2)
            d.buildMessages(3)
            const layout = makePortraitChrome()
            const loader = harness.item
            root.sectionActive = true
            tryCompare(loader, "status", Loader.Ready, 60000)

            appRootStoreMock.setNavToMsgDetailsFlag(true)
            root.sectionActive = false
            appRootStoreMock.setNavToMsgDetailsFlag(true)
            wait(50)
            verify(appRootStoreMock.navToMsgDetails)

            root.sectionActive = true
            tryCompare(loader, "status", Loader.Ready, 60000)
            tryCompare(appRootStoreMock, "navToMsgDetails", false)
            tryCompare(layout, "canGoBack", true)
        }

        function test_requestWaitsUntilTheSectionIsCurrent() {
            d.buildChats(2)
            d.buildMessages(3)
            d.setActiveChat("chat-1")
            sectionModuleMock.chatsLoaded = false
            appRootStoreMock.setNavToMsgDetailsFlag(true)
            const layout = makePortraitChrome()
            const loader = harness.item
            root.sectionActive = true
            tryCompare(loader, "status", Loader.Ready, 60000)
            sectionModuleMock.chatsLoaded = true
            tryCompare(loader, "messengerChatVisible", true, 60000)
            layout.goToPreviousPanel()
            tryCompare(loader, "messengerChatVisible", false)

            root.sectionCurrent = false
            appRootStoreMock.setNavToMsgDetailsFlag(true)
            wait(50)
            verify(appRootStoreMock.navToMsgDetails)
            compare(loader.messengerChatVisible, false)

            root.sectionCurrent = true
            tryCompare(loader, "messengerChatVisible", true, 5000)
            tryCompare(appRootStoreMock, "navToMsgDetails", false)
        }

        function test_loadingLeavesTheRequestOfAnotherSection() {
            d.buildChats(2)
            d.buildMessages(3)
            root.sectionCurrent = false
            appRootStoreMock.setNavToMsgDetailsFlag(true)
            makePortraitChrome()
            const loader = harness.item
            root.sectionActive = true
            tryCompare(loader, "status", Loader.Ready, 60000)
            wait(50)

            verify(appRootStoreMock.navToMsgDetails)
        }

        // The stand-ins are up before the session's stores
        function test_standInsAskForTheDialogsWithoutTheContactsStore() {
            root.sessionStores = false
            accountSettingsStoreMock.chatLandingPage = true
            makePortraitChrome(StatusSectionLayout.CentralPanel)
            const loader = harness.item
            inviteToStatusSpy.target = loader

            findChild(loader, "leftPanelSkeleton").item.inviteToStatusRequested()
            compare(inviteToStatusSpy.count, 1)
            findChild(loader, "centerPanelSkeleton").item.inviteToStatusRequested()
            compare(inviteToStatusSpy.count, 2)

            connectOrFindSpy.target = loader
            findChild(loader, "centerPanelSkeleton").item.connectOrFindRequested()
            compare(connectOrFindSpy.count, 1)
        }

        function test_loadedSectionPassesTheDialogRequestsUp() {
            d.buildChats(1)
            d.setActiveChat("")
            harness.active = true
            const loader = harness.item
            tryCompare(loader, "status", Loader.Ready, 60000)
            tryVerify(() => !!findChild(loader.item.leftPanel, "addMenuButton"))
            inviteToStatusSpy.target = loader

            mouseClick(findChild(loader.item, "inviteToStatusTile"))
            compare(inviteToStatusSpy.count, 1)
            findChild(loader.item.leftPanel, "addMenuButton").parent.inviteToStatusRequested()
            compare(inviteToStatusSpy.count, 2)

            connectOrFindSpy.target = loader
            mouseClick(findChild(loader.item, "connectOrFindTile"))
            compare(connectOrFindSpy.count, 1)
            findChild(loader.item.leftPanel, "addMenuButton").parent.connectOrFindRequested()
            compare(connectOrFindSpy.count, 2)
        }

        function test_standInHoldsTheSupportBotChatUntilTheContactsStoreIsThere() {
            root.sessionStores = false
            accountSettingsStoreMock.chatLandingPage = true
            makePortraitChrome(StatusSectionLayout.CentralPanel)
            const loader = harness.item
            supportBotChatSpy.target = loader

            findChild(loader, "centerPanelSkeleton").item.supportBotChatRequested()
            compare(supportBotChatSpy.count, 0)

            root.sessionStores = true
            tryCompare(supportBotChatSpy, "count", 1)
        }

        function test_standInHoldsTheSelfNotesUntilTheContactsStoreIsThere() {
            root.sessionStores = false
            accountSettingsStoreMock.chatLandingPage = true
            makePortraitChrome(StatusSectionLayout.CentralPanel)

            const loader = harness.item
            supportBotChatSpy.target = loader
            findChild(loader, "centerPanelSkeleton").item.supportBotChatRequested()
            findChild(loader, "centerPanelSkeleton").item.selfNotesRequested()
            compare(contactsStoreMock.joinedChats.length, 0)

            root.sessionStores = true
            tryCompare(contactsStoreMock.joinedChats, "length", 1)
            compare(contactsStoreMock.joinedChats[0], contactsStoreMock.myPublicKey)
            compare(supportBotChatSpy.count, 0)
        }

        function test_selfNotesTileOpensTheSelfChat() {
            d.buildChats(1)
            d.setActiveChat("")
            harness.active = true
            const loader = harness.item
            tryCompare(loader, "status", Loader.Ready, 60000)

            mouseClick(findChild(loader.item, "selfNotesTile"))
            compare(contactsStoreMock.joinedChats, ["0xdeadbeef"])
        }

        function test_getStartedOpensTheLandingPage_data() {
            return [{ tag: "landscape", portrait: false }, { tag: "portrait", portrait: true }]
        }

        function test_getStartedOpensTheLandingPage(data) {
            d.buildChats(3)
            d.setActiveChat("chat-0")
            let layout
            if (data.portrait) {
                layout = makePortraitChrome()
                root.sectionActive = true
            } else {
                harness.active = true
                layout = findChild(harness.item, "sectionChrome")
            }
            const loader = harness.item
            tryCompare(loader, "status", Loader.Ready, 60000)
            let button
            tryVerify(() => !!(button = findChild(loader.item.leftPanel, "getStartedButton")))
            tryCompare(button, "visible", true)

            mouseClick(button)
            compare(sectionModuleMock.activeItem.id, "")
            tryVerify(() => findChild(loader.item, "emptyChatPanelImage")?.parent.visible)
            compare(layout.showRightPanel, false)
            if (data.portrait) {
                tryCompare(layout, "currentIndex", StatusSectionLayout.CentralPanel)
                compare(button.visible, true)
                return
            }
            compare(button.visible, false)
            d.setActiveChat("chat-0")
            compare(button.visible, true)
        }

        function test_getStartedIsHiddenWithManyChats() {
            d.buildChats(7)
            d.setActiveChat("chat-0")
            harness.active = true
            const loader = harness.item
            tryCompare(loader, "status", Loader.Ready, 60000)
            let button
            tryVerify(() => !!(button = findChild(loader.item.leftPanel, "getStartedButton")))
            compare(button.visible, false)
        }

        // Members-panel skeleton behavior is covered by tst_ChatViewMembersSkeleton.

        function test_messengerChatVisible() {
            d.setActiveChat("")
            harness.active = true
            const loader = harness.item
            tryCompare(loader, "status", Loader.Ready, 60000)
            const layout = findChild(loader, "sectionChrome")
            layout.criteria = [false, true]
            tryCompare(layout, "isPortrait", false)
            compare(loader.messengerChatVisible, false)

            d.setActiveChat("not-rendered")
            compare(loader.messengerChatVisible, false)

            d.setActiveChat("chat-0")
            tryCompare(loader, "messengerChatVisible", true, 60000)

            loader.activityCenterOpen = true
            compare(loader.messengerChatVisible, false)
            loader.activityCenterOpen = false
            tryCompare(loader, "messengerChatVisible", true, 60000)

            d.setActiveChat("")
            tryCompare(loader, "messengerChatVisible", false)

            const selfChatId = "0xdeadbeef"
            chatsModel.setProperty(1, "itemId", selfChatId)
            d.setActiveChat(selfChatId)
            tryVerify(() => {
                const content = findChild(loader, "chatContentViewColumn")
                return content && content.chatId === selfChatId && content.visible
            }, 60000)
            tryCompare(loader, "messengerChatVisible", true, 60000)
            loader.createChatViewOpened = true
            compare(loader.messengerChatVisible, false)
            loader.createChatViewOpened = false
            tryCompare(loader, "messengerChatVisible", true)
            loader.visible = false
            compare(loader.messengerChatVisible, false)
            loader.visible = true

            layout.criteria = [true, false]
            tryCompare(layout, "isPortrait", true)
            layout.setCurrentIndex(StatusSectionLayout.LeftPanel)
            tryCompare(loader, "messengerChatVisible", false)
            layout.setCurrentIndex(StatusSectionLayout.CentralPanel)
            tryCompare(loader, "messengerChatVisible", true, 60000)
        }

        function test_listClickFocusesComposer_data() {
            return [
                { tag: "one-to-one", chatType: Constants.chatType.oneToOne, thread: false },
                { tag: "group", chatType: Constants.chatType.privateGroupChat, thread: false },
                { tag: "followed-thread", chatType: Constants.chatType.oneToOne, thread: true },
                { tag: "portrait", chatType: Constants.chatType.oneToOne, thread: false, portrait: true }
            ]
        }

        function test_listClickFocusesComposer(data) {
            d.buildChats(2)
            d.buildMessages(0)
            d.setActiveChat("chat-0")
            chatsModel.setProperty(1, "type", data.chatType)
            const target = d.contentModuleFor("chat-1")
            target.chatType = data.chatType
            if (data.thread) {
                target.parentChatId = "chat-0"
                chatsModel.setProperty(1, "isThread", true)
                chatsModel.setProperty(1, "followed", true)
                chatsModel.setProperty(1, "parentChatId", target.parentChatId)
            }

            root.portraitMode = !!data.portrait
            harness.active = true
            const loader = harness.item
            const layout = findChild(loader, "sectionChrome")
            layout.criteria = [root.portraitMode, true]
            tryCompare(loader, "status", Loader.Ready, 60000)
            tryCompare(layout, "isPortrait", root.portraitMode)
            if (root.portraitMode)
                compare(layout.currentIndex, StatusSectionLayout.LeftPanel)
            const list = loader.item.leftPanel
            tryCompare(list, "status", Loader.Ready)
            let row
            tryVerify(() => {
                row = findChild(list.item, "Contact 1")
                return row?.visible && row.width > 0 && row.height > 0
            })
            layout.forceActiveFocus()
            verify(!findChild(loader.item.centerPanel, "messageInputField")?.activeFocus)
            waitForNextFrame(layout)

            mouseClick(row)
            tryCompare(d, "activeChatId", "chat-1")
            tryCompare(loader, "messengerChatVisible", true)
            const editor = findChild(loader.item.centerPanel, "messageInputField")
            tryCompare(editor, "activeFocus", true)
            keyClick(Qt.Key_X)
            compare(editor.text, "x")
            compare(target.inputAreaModule.preservedProperties.text, "x")
            compare(d.contentModuleFor("chat-0").inputAreaModule.preservedProperties.text, "")
        }

        function test_listClickWaitsForContactDetails_data() {
            return [
                { tag: "writable" },
                { tag: "read-only" },
                { tag: "switched-away" }
            ]
        }

        function test_listClickWaitsForContactDetails(data) {
            d.buildChats(2)
            d.buildMessages(0)
            d.setActiveChat("chat-0")

            harness.active = true
            const loader = harness.item
            const layout = findChild(loader, "sectionChrome")
            layout.criteria = [false, true]
            tryCompare(loader, "messengerChatVisible", true, 60000)
            const view = findChild(loader.item, "chatViewComponent")
            const state = findChild(view, "chatViewInternal")
            const editor = findChild(view.centerPanel, "messageInputField")
            const contact = createTemporaryObject(pendingContactComponent, this)
            verify(!!contact)
            view.rootStore.oneToOneChatContact = Qt.binding(() => d.activeChatId === "chat-1" ? contact : null)
            view.rootStore.oneToOneContactDetailsPending = Qt.binding(() => d.activeChatId === "chat-1" && contact.pending)
            let row
            tryVerify(() => {
                row = findChild(view.leftPanel, "Contact 1")
                return row?.visible && row.width > 0 && row.height > 0
            })
            layout.forceActiveFocus()
            mouseClick(row)
            tryCompare(d, "activeChatId", "chat-1")
            tryCompare(editor, "enabled", false)
            waitForNextFrame(layout)
            compare(state.composerFocusChatId, "chat-1")
            verify(!editor.activeFocus)

            if (data.tag === "switched-away") {
                d.setActiveChat("chat-0")
                tryCompare(state, "composerFocusChatId", "")
            }

            if (data.tag === "read-only") {
                contact.pending = false
                tryCompare(state, "composerFocusChatId", "")
                verify(!editor.activeFocus)
            }

            contact.contactRequestState = Constants.ContactRequestState.Mutual
            contact.pending = false
            if (data.tag === "switched-away")
                d.setActiveChat("chat-1")
            tryCompare(editor, "enabled", true)

            if (data.tag === "writable") {
                tryCompare(editor, "activeFocus", true)
                keyClick(Qt.Key_X)
                compare(editor.text, "x")
            } else {
                waitForNextFrame(layout)
                verify(!editor.activeFocus)
            }
        }

        function test_sectionEntryFocusesSelectedChat() {
            d.buildChats(1)
            d.buildMessages(0)
            d.setActiveChat("")
            sectionModuleMock.chatsLoaded = false
            harness.visible = false

            // AppMain shows the section before the loader and its chat data are ready.
            harness.active = true
            const loader = harness.item
            const layout = findChild(loader, "sectionChrome")
            layout.criteria = [false, true]
            root.forceActiveFocus()
            harness.visible = true
            tryCompare(loader, "status", Loader.Ready, 60000)
            d.setActiveChat("chat-0")
            sectionModuleMock.chatsLoaded = true

            tryCompare(loader, "messengerChatVisible", true)
            const editor = findChild(loader.item.centerPanel, "messageInputField")
            tryCompare(editor, "activeFocus", true)
            keyClick(Qt.Key_X)
            compare(editor.text, "x")

            // AppMain keeps the loader alive while a different section is shown.
            harness.visible = false
            root.forceActiveFocus()
            verify(!editor.activeFocus)
            harness.visible = true
            tryCompare(editor, "activeFocus", true)
            keyClick(Qt.Key_Y)
            compare(editor.text, "xy")
        }

        function findAllIn(item, name, out) {
            if (!item)
                return out
            if (item.objectName === name)
                out.push(item)
            const list = item.children
            for (let i = 0; i < list.length; ++i)
                findAllIn(list[i], name, out)
            return out
        }

        // The rows the message views hold: a window of the history, built
        // and revealed as one batch.
        function totalMessageRows(loader) {
            const views = findAllIn(loader, "chatLogView", [])
            let total = 0
            for (let i = 0; i < views.length; ++i)
                total += views[i].rowCount
            return total
        }

        function test_directMessageThreadBackOpensParentChat() {
            harness.active = true
            const loader = harness.item
            tryVerify(() => loader.status === Loader.Ready, 60000)
            const layout = findChild(loader, "sectionChrome")
            layout.criteria = [false, true]
            tryCompare(layout, "isPortrait", false)

            const parentId = "chat-0"
            const threadId = "chat-2"
            const thread = d.contentModuleFor(threadId)
            thread.parentChatId = parentId
            chatsModel.setProperty(2, "isThread", true)
            chatsModel.setProperty(2, "parentChatId", parentId)
            d.setActiveChat("chat-1")
            d.setActiveChat(parentId)
            d.setActiveChat(threadId)

            const backButton = findChild(layout, "toolBarBackButton")
            verify(!!backButton)
            tryCompare(backButton, "visible", true)
            compare(backButton.icon.name, "arrow-left")
            compare(backButton.text, "")
            waitForNextFrame(layout)
            mouseClick(backButton)
            tryCompare(d, "activeChatId", parentId)
            tryCompare(backButton, "visible", false)
            verify(layout.tryGoBack())
            tryCompare(d, "activeChatId", "chat-1")
        }

        function test_directMessageThreadBackUsesModelParentWhenStoreChatIdIsThread() {
            harness.active = true
            const loader = harness.item
            tryVerify(() => loader.status === Loader.Ready, 60000)
            const layout = findChild(loader, "sectionChrome")
            layout.criteria = [false, true]
            tryCompare(layout, "isPortrait", false)

            const parentId = "chat-0"
            const threadId = "chat-2"
            const thread = d.contentModuleFor(threadId)
            thread.parentChatId = parentId
            thread.getChatIdMisreportsParent = true
            chatsModel.setProperty(2, "isThread", true)
            chatsModel.setProperty(2, "parentChatId", parentId)
            d.setActiveChat(threadId)

            const backButton = findChild(layout, "toolBarBackButton")
            verify(!!backButton)
            tryCompare(backButton, "visible", true)
            waitForNextFrame(layout)
            mouseClick(backButton)
            tryCompare(d, "activeChatId", parentId)
        }

        function test_threadParentLink_data() {
            return [
                {tag: "direct landscape", type: Constants.chatType.oneToOne, portrait: false, expectedLabel: "Contact 0"},
                {tag: "direct portrait", type: Constants.chatType.oneToOne, portrait: true, expectedLabel: "Contact 0"},
                {tag: "group landscape", type: Constants.chatType.privateGroupChat, portrait: false, expectedLabel: "Contact 0"},
                {tag: "group portrait", type: Constants.chatType.privateGroupChat, portrait: true, expectedLabel: "Contact 0"},
                {tag: "public channel landscape", type: Constants.chatType.publicChat, portrait: false, expectedLabel: "# Contact 0"},
                {tag: "public channel portrait", type: Constants.chatType.publicChat, portrait: true, expectedLabel: "# Contact 0"}
            ]
        }

        function test_threadParentLink(data) {
            const parentId = "chat-0"
            const threadId = "chat-2"
            const thread = d.contentModuleFor(threadId)
            thread.parentChatId = parentId
            thread.chatType = data.type
            d.contentModuleFor(parentId).chatType = data.type
            chatsModel.setProperty(0, "type", data.type)
            chatsModel.setProperty(2, "type", data.type)
            chatsModel.setProperty(2, "isThread", true)
            chatsModel.setProperty(2, "parentChatId", parentId)

            harness.active = true
            const loader = harness.item
            tryVerify(() => loader.status === Loader.Ready, 60000)
            const layout = findChild(loader, "sectionChrome")
            layout.criteria = [data.portrait, true]
            tryCompare(layout, "isPortrait", data.portrait)
            layout.setCurrentIndex(StatusSectionLayout.CentralPanel)
            d.setActiveChat(threadId)

            let link
            tryVerify(() => {
                link = findChild(layout, "threadParentLink")
                return link && link.visible && link.enabled && link.width > 0
            })
            compare(link.text, data.expectedLabel)
            tryCompare(layout, "geometryTransitionOngoing", false)
            waitForNextFrame(layout)
            mouseClick(link)
            tryCompare(d, "activeChatId", parentId)
            compare(layout.currentIndex, StatusSectionLayout.CentralPanel)
        }

        // waitForRendering waits for the next frame; when the view has
        // already been rendered nothing is dirty and it times out instead.
        function waitForNextFrame(item) {
            item.Window.window.update()
            verify(waitForRendering(item), "no frame was rendered")
        }

        function activeReadyLogView(loader) {
            const views = findAllIn(loader, "chatLogView", [])
            for (let i = 0; i < views.length; ++i) {
                const lv = views[i]
                if (lv.visible && lv.model && lv.rowCount > 0 && !lv.busy)
                    return lv
            }
            return null
        }

        function test_reopeningLoadedChatDoesNotFlashSkeleton() {
            d.buildMessages(22)
            d.buildMessages(10, secondChatMessages, "other-")
            d.contentModuleFor("chat-1").messagesModule.model = secondChatMessages
            harness.active = true
            const loader = harness.item
            tryCompare(loader, "status", Loader.Ready, 60000)
            tryVerify(() => !!activeReadyLogView(loader), 10000)
            const log = activeReadyLogView(loader)
            waitForNextFrame(log)

            log.contentY = Math.max(0, log.contentHeight - log.height * 1.5)
            verify(!log.atBottom)
            waitForNextFrame(log)
            let anchor = -1
            for (let row = 0; row < log.rowCount; ++row) {
                if (log.viewportOffsetToRow(row) >= 0
                        && log.viewportOffsetToRow(row) < log.itemAtRow(row).height) {
                    anchor = row
                    break
                }
            }
            verify(anchor >= 0, "a message at the top of the viewport can be restored")
            const key = log.keyAtRow(anchor)
            const offset = log.viewportOffsetToRow(anchor)

            d.setActiveChat("chat-1")
            tryVerify(() => !!activeReadyLogView(loader) && log.keyAtRow(0) === "other-0", 10000)
            waitForNextFrame(log)

            let flash = false
            const observeFill = () => {
                if (log.parent.chatId === "chat-0")
                    flash = flash || log.fillPlaceholderVisible
            }
            log.fillPlaceholderVisibleChanged.connect(observeFill)
            d.setActiveChat("chat-0")
            compare(log.parent.chatId, "chat-0")
            observeFill()
            verify(!findChild(log.parent.parent, "chatMessagesSkeleton"))
            tryVerify(() => !!activeReadyLogView(loader) && log.keyAtRow(0) === "msg-0", 10000)
            waitForNextFrame(log)
            log.fillPlaceholderVisibleChanged.disconnect(observeFill)

            verify(!flash, "reopening a loaded chat should reveal its rows without a skeleton")
            compare(log.rowForKey("other-0"), -1)
            compare(findAllIn(loader, "chatLogView", []).length, 1)
            fuzzyCompare(log.viewportOffsetToRow(log.rowForKey(key)), offset, 1)
        }

        // Switching to a chat must cost the same whether its history holds
        // 150 or 3000 messages: only the visible tail is built.
        function test_chatSwitchCostIndependentOfHistorySize() {
            harness.active = true
            const loader = harness.item
            verify(!!loader)
            tryVerify(() => loader.status === Loader.Ready, 60000)
            tryVerify(() => !!activeReadyLogView(loader), 10000)

            function measureSwitch(chatId) {
                const t0 = Date.now()
                d.setActiveChat(chatId)
                const syncMs = Date.now() - t0
                tryVerify(() => {
                    const lv = activeReadyLogView(loader)
                    return !!lv && lv.parent.visible
                }, 120000)
                waitForNextFrame(loader)
                // one shared view: what it holds after the switch is what the
                // switch built
                return { ms: Date.now() - t0, syncMs: syncMs,
                         rows: totalMessageRows(loader) }
            }

            const small = measureSwitch("chat-1")

            // fresh section with a big history — no residual layout work
            // from the previous lists leaking into the measurement
            harness.active = false
            d.contentModules = ({})
            d.buildMessages(3000)
            harness.active = true
            const loader2 = harness.item
            tryVerify(() => loader2.status === Loader.Ready, 60000)
            d.setActiveChat("chat-0")
            tryVerify(() => !!activeReadyLogView(loader2), 120000)
            waitForNextFrame(loader2)

            const t0 = Date.now()
            d.setActiveChat("chat-2")
            const syncMs = Date.now() - t0
            tryVerify(() => {
                const lv = activeReadyLogView(loader2)
                return !!lv && lv.parent.visible
            }, 120000)
            waitForNextFrame(loader2)
            const large = { ms: Date.now() - t0, syncMs: syncMs,
                            rows: totalMessageRows(loader2) }

            compare(findAllIn(loader2, "chatLogView", []).length, 1,
                    "one messages view per section, however many chats were visited")

            console.info("chat switch cost: 150 msgs =", small.ms, "ms (sync",
                         small.syncMs, ") /", small.rows,
                         "rows; 3000 msgs =", large.ms, "ms (sync",
                         large.syncMs, ") /", large.rows, "rows")

            verify(small.rows < 100,
                   "switch must build only the visible tail, built "
                   + small.rows + " rows for a 150-message history")
            verify(large.rows < 100,
                   "switch must build only the visible tail, built "
                   + large.rows + " rows for a 3000-message history")
            // generous CI headroom; the point is switch cost must not grow
            // with history size (regressions here are 10-100x, not 2x)
            verify(large.ms < small.ms * 10 + 2000,
                   "switch cost grew with history size: " + small.ms
                   + " ms @150 vs " + large.ms + " ms @3000")
        }

        // Opening a chat must only build delegates for the messages that fit
        // the viewport (plus cache) — never one per historic message.
        function test_messagesListVirtualized() {
            harness.active = true
            const loader = harness.item
            verify(!!loader)
            tryVerify(() => loader.status === Loader.Ready, 60000)

            const lv = findChild(loader, "chatLogView")
            verify(!!lv)
            tryVerify(() => lv.rowCount > 0 && !lv.busy, 10000)
            waitForNextFrame(lv)

            const created = lv.rowCount
            verify(created > 0, "some message rows must be built")
            verify(created < 75,
                   "only a window of rows may be built, got " + created
                   + " of " + messagesModel.count)
        }

        // Loading the section must cost the same whether the chat list holds
        // 300 or 2000 chats: only the visible rows are built.
        function test_sectionLoadCostIndependentOfChatCount() {
            function measureSectionLoad(chatCount) {
                d.buildChats(chatCount)
                d.setActiveChat("chat-0")
                const t0 = Date.now()
                harness.active = true
                const loader = harness.item
                tryVerify(() => loader.status === Loader.Ready, 120000)
                tryVerify(() => !!findChild(loader, "ContactsColumnView_chatList"), 10000)
                waitForNextFrame(loader)
                const lv = findChild(loader, "ContactsColumnView_chatList").statusChatListItems
                const result = { ms: Date.now() - t0,
                                 rows: lv.contentItem.children.length }
                harness.active = false
                d.contentModules = ({})
                return result
            }

            measureSectionLoad(300) // warmup: first load pays QML compilation

            const small = measureSectionLoad(300)
            const large = measureSectionLoad(2000)
            console.info("section load cost: 300 chats =", small.ms, "ms /",
                         small.rows, "rows; 2000 chats =", large.ms, "ms /",
                         large.rows, "rows")

            verify(large.rows < 100,
                   "only visible chat rows may be built, got " + large.rows)
            // generous CI headroom; a crawl regression is 5-50x, not 2x
            verify(large.ms < small.ms * 3 + 2000,
                   "section load cost grew with chat count: " + small.ms
                   + " ms @300 vs " + large.ms + " ms @2000")
        }

        function test_loadsRealSectionAfterSkeleton() {
            harness.active = true
            const loader = harness.item
            verify(!!loader)

            // While incubating, the loader-owned chrome shows the skeletons
            verify(loader.status !== Loader.Error)

            tryVerify(() => loader.status === Loader.Ready, 60000)
            verify(!!loader.item)

            // The real panels replace the skeletons in the chrome
            tryVerify(() => loader.item.leftPanel !== null, 10000)

            // The real chat list is alive and populated from the mock model
            tryVerify(() => !!findChild(loader, "ContactsColumnView_chatList"), 10000)

            // The list must stay virtualized: only the visible rows (plus
            // cache) may be instantiated, not one delegate per chat
            const chatList = findChild(loader, "ContactsColumnView_chatList")
            const lv = chatList.statusChatListItems
            tryCompare(lv, "count", 300)
            wait(500)
            const created = lv.contentItem.children.length
            console.info("created delegates:", created, "of", lv.count,
                         "| lv height:", lv.height, "contentHeight:", lv.contentHeight)
            verify(created < 60, "expected virtualization, got " + created + " delegates")
        }



        // The message context menu opens for a rendered message (the input
        // simulation variants live in tst_MessageLongTapMenu, where the
        // fixture geometry is faithful)
        function test_messageContextMenuOpens() {
            harness.active = true
            const loader = harness.item
            tryVerify(() => loader.status === Loader.Ready, 60000)
            let bubble = null
            tryVerify(() => {
                bubble = findChild(loader, "StatusTextMessage_chatText")
                return !!bubble && bubble.width > 0
            }, 10000)
            // walk up to the MessageView delegate (its root is a Loader with
            // the function)
            let msgView = bubble
            while (msgView && typeof msgView.openMessageContextMenu !== "function")
                msgView = msgView.parent
            verify(!!msgView, "MessageView must be an ancestor of the bubble")
            console.info("guards: joined", msgView.joined,
                         "blocked", msgView.isChatBlocked,
                         "placeholder", msgView.placeholderMessage,
                         "memberPopup", msgView.isViewMemberMessagesePopup,
                         "canReact", msgView.chatContentModule
                                     ? msgView.chatContentModule.chatDetails.canPostReactions : "?",
                         "moving", msgView.chatLogView ? msgView.chatLogView.moving : "?")
            msgView.openMessageContextMenu(Qt.point(10, 10))
            // synchronous check: distinguishes creation failure from an
            // instant close+destroy
            console.info("menu right after open:", !!findChild(msgView, "messageContextMenu_replyTo"))
            wait(500)
            console.info("menu after 500ms:", !!findChild(msgView, "messageContextMenu_replyTo"))
            let menu = null
            for (let i = 0; i < msgView.data.length; ++i) {
                if (msgView.data[i].toString().indexOf("MessageContextMenuView") === 0)
                    menu = msgView.data[i]
            }
            console.info("menu object:", menu ? menu.toString() : "NONE",
                         "opened:", menu ? menu.opened : "-",
                         "visible:", menu ? menu.visible : "-")
            console.info("replyTo via menu:", menu ? !!findChild(menu, "messageContextMenu_replyTo") : "-")
            tryVerify(() => !!findChild(msgView, "messageContextMenu_replyTo"), 3000,
                      "direct invocation must open the message context menu")
        }

    }
}
