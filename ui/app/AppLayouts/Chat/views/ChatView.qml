import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

import utils
import shared
import shared.panels
import shared.popups
import shared.status
import shared.stores as SharedStores
import shared.views.chat

import StatusQ
import StatusQ.Controls
import StatusQ.Core
import StatusQ.Core.Backpressure
import StatusQ.Core.Theme
import StatusQ.Core.Utils as SQUtils
import StatusQ.Layout
import StatusQ.Popups

import AppLayouts.Communities.controls
import AppLayouts.Communities.helpers
import AppLayouts.Communities.panels
import AppLayouts.Communities.stores as CommunitiesStores
import AppLayouts.Communities.views

import AppLayouts.Profile.stores
import AppLayouts.Wallet.stores as WalletStore

import QtModelsToolkit
import SortFilterProxyModel
import AppLayouts.stores.Messaging as MessagingStores
import AppLayouts.Chat.adaptors
import AppLayouts.Chat.controls
import AppLayouts.Chat.stores as ChatStores

import "../controls"
import "../helpers"
import "../panels"
import "../popups"

Item {
    id: root

    // The section chrome (StatusSectionLayout) is owned by the section loader
    // (ChatLoader / CommunityChatLoader) and injected through ChatLayout; the
    // panels declared below are proxied into it. The panel hook-ups keep their
    // call sites here.
    property StatusSectionLayout sectionLayout

    // Marks this view as a paneled view feeding the loader-owned chrome, as
    // opposed to the full-page community views (join/banned/offline/settings)
    readonly property bool usesSectionChrome: true

    // --- Back-navigation contract, forwarded to the loader-owned chrome
    function tryGoBack() {
        return root.sectionLayout?.tryGoBack() ?? false
    }
    readonly property bool canGoBack: root.sectionLayout?.canGoBack ?? false

    readonly property QtObject contentHistory: QtObject {
        readonly property bool canGoBackToParentChat: d.canOpenMainPaneThreadParent &&
                                                       (!root.sectionLayout?.isPortrait ||
                                                        (root.sectionLayout.currentIndex === StatusSectionLayout.CentralPanel &&
                                                         d.listOpenedChatId !== root.activeItemId))
        readonly property bool canGoBack: canGoBackToParentChat || (!!d.openThreadId && d.threadOpenedFromInfo)
        function tryGoBack() {
            if (canGoBackToParentChat) {
                d.activateMainPaneThreadParent()
                return true
            }
            if (!canGoBack)
                return false
            d.closeThreadPanel()
            d.threadOpenedFromInfo = false
            return true
        }
    }

    // --- Per-panel readiness, forwarded through ChatLayout to the section
    // loader so each skeleton slot swaps out when its own panel exists, rather
    // than all four waiting on the slowest one.
    readonly property bool headerReady: headerContentLoader.status === Loader.Ready
    readonly property bool leftPanelReady: contactColumnLoader.status === Loader.Ready
    readonly property bool centerPanelReady: centerPanelLoader.status === Loader.Ready
                                             || !centerPanelLoader.active
    readonly property bool activeChatContentVisible: centerPanelLoader.item?.activeChatContentVisible ?? false
    // The members panel is only ready once the latch is back up: until then it
    // shows its own skeleton, so the chrome must keep showing one too.
    readonly property bool rightPanelReady: !rightPanelLoader.active
                                            || rightPanelLoader.status === Loader.Ready

    property ChatStores.RootStore rootStore
    required property MessagingStores.ThreadReplyStore threadReplyStore
    property ChatStores.CreateChatPropertiesStore createChatPropertiesStore
    property CommunitiesStores.CommunitiesStore communitiesStore
    required property WalletStore.WalletAssetsStore walletAssetsStore
    required property SharedStores.CurrenciesStore currencyStore

    property var mutualContactsModel

    property var sectionItemModel
    property int joinedMembersCount
    property bool areTestNetworksEnabled

    property SortFilterProxyModel reactionEmojiModel
    property DelegatePool rowPool: null
    property ChatTextAppearance textAppearance
    property ChatTextAppearance previewAppearance
    property MessageHeaderServices messageHeaderServices
    property bool stickersLoaded: false

    readonly property var chatContentModule: rootStore.currentChatContentModule() || null
    // ID of the chat currently selected by the owning layout.
    property string activeItemId
    // Name of the chat currently selected by the owning layout.
    property string activeItemName
    readonly property bool canView: chatContentModule?.chatDetails.canView || false
    readonly property bool canPost: chatContentModule?.chatDetails.canPost || false
    readonly property bool missingEncryptionKey: chatContentModule?.chatDetails.missingEncryptionKey || false

    property bool hasViewOnlyPermissions: false
    property bool hasUnrestrictedViewOnlyPermission: false

    property bool hasViewAndPostPermissions: false
    property bool amIMember: false
    property bool amISectionAdmin: false
    property bool allChannelsAreHiddenBecauseNotPermitted: false
    property bool showUsersList: false

    property int requestToJoinState: Constants.RequestToJoinState.None

    // Settings related:
    property bool ensCommunityPermissionsEnabled

    property var viewOnlyPermissionsModel
    property var viewAndPostPermissionsModel
    property var assetsModel
    property var collectiblesModel
    property var getTokenByKeyOrGroupKeyFromAllTokens: function(key){ return {}}

    property bool sendViaPersonalChatEnabled
    property bool messageLinkSharingEnabled
    property bool threadsFeatureEnabled
    property bool threadsFeatureEnabledV2
    property string disabledTooltipText
    property bool paymentRequestFeatureEnabled

    property int extraLeftPadding: 0
    property bool isPortraitMode: false

    // Subsection back history keyed by the active chat/channel id.
    // Consumed by the chrome owner (bound to StatusSectionLayout.subsectionHistory).
    readonly property var subsectionHistory: SQUtils.SubsectionNavigationHistory {
        currentKey: {
            const m = root.rootStore.chatCommunitySectionModule
            return m && m.activeItem ? m.activeItem.id : ""
        }
        validateFn: (id) => id !== root.activeItemId &&
                            SQUtils.ModelUtils.indexOf(root.rootStore.chatCommunitySectionModule.model, "itemId", id) >= 0
        onNavigateRequested: (key) => root.rootStore.chatCommunitySectionModule.setActiveItem(key)
    }

    readonly property bool channelAccessPending: rootStore.chatCommunitySectionModule.isCommunity()
                                                 && !!activeItemId
                                                 && chatContentModule?.chatDetails.id !== activeItemId

    readonly property bool contentLocked: {
        if (!rootStore.chatCommunitySectionModule.isCommunity()) {
            return false
        }
        if (!amIMember) {
            if (hasUnrestrictedViewOnlyPermission)
                return false

            return (chatContentModule?.chatDetails.requiresPermissions ?? false)
                    || hasViewAndPostPermissions || hasViewOnlyPermissions
        }
        // The holdings models omit private rules the member does not meet.
        return !!chatContentModule && !canView
    }

    // Community access related data:
    property int communityMemberReevaluationStatus
    property var spectatedPermissionsModel
    property bool chatPermissionsCheckOngoing
    property bool joined

    // Unfurling related data:
    property bool gifUnfurlingEnabled
    property bool neverAskAboutUnfurlingAgain

    // Users related data:
    property var usersModel
    // (pubKey) -> emoji hash array, for a member's context menu
    property var getEmojiHashFn: pubKey => []
    property bool amIChatAdmin

    onActiveItemIdChanged: {
        if (d.listOpenedChatId !== root.activeItemId)
            d.listOpenedChatId = ""
        if (d.composerFocusChatId !== root.activeItemId)
            d.composerFocusChatId = ""
        if (d.threadPanelOpen && root.activeItemId !== (d.newThreadParentMessageId ? d.newThreadParentChatId : d.openThreadParentChatId))
            d.closeThreadPanel()
    }

    onVisibleChanged: if (!visible) d.composerFocusChatId = ""

    onContentLockedChanged: {
        if (contentLocked && d.threadPanelOpen)
            d.closeThreadPanel()
    }

    // Navigation:
    // Internal triggers for navigating between messaging panels
    property bool navToMsgDetails: false
    property bool navToMsgList: false

    // The community roster is loaded only while a members view needs it: the
    // members panel, and "@" mentions while the message input is in use
    RosterHolder {
        communitiesStore: root.communitiesStore
        communityId: d.communityId
        active: rightPanelLoader.active && root.visible
    }

    RosterHolder {
        communitiesStore: root.communitiesStore
        communityId: d.communityId
        active: (centerPanelLoader.item?.chatInputInUse ?? false) && root.visible
    }

    QtObject {
        id: d
        objectName: "chatViewInternal"

        property string newThreadParentMessageId
        property string newThreadParentChatId
        property QtObject threadDraft: null
        property string threadDraftError
        property bool threadDraftNeedsFocus: false
        // Drafts ("chatId/parentMessageId") waiting for their images to be prepared before being
        // submitted. Kept per draft: a closed draft still submits once ready, and stays pending if reopened.
        property var threadDraftsPreparing: ({})
        readonly property bool threadDraftPreparing:
            !!threadDraftsPreparing[threadDraftKey(newThreadParentChatId, newThreadParentMessageId)]

        function threadDraftKey(chatId, parentMessageId) {
            return chatId + "/" + parentMessageId
        }

        function setThreadDraftPreparing(key, preparing) {
            const drafts = Object.assign({}, threadDraftsPreparing)
            if (preparing)
                drafts[key] = true
            else
                delete drafts[key]
            threadDraftsPreparing = drafts
        }

        function submitThreadDraft(text, name, attachments) {
            if (threadDraft?.pending || threadDraftPreparing)
                return
            threadDraftError = ""
            text = root.rootStore.cleanMessageText(text)
            const section = root.rootStore.chatCommunitySectionModule
            const parentMessages = infoMessageStore.messageModule
            const chatId = newThreadParentChatId
            const parentMessageId = newThreadParentMessageId
            const paymentRequests = attachments?.paymentRequests ?? []
            const submit = imagePaths => {
                const requestId = root.threadReplyStore.submit(section, parentMessages, chatId, parentMessageId, text, name,
                    Utils.isOnlyEmoji(text) ? Constants.messageContentType.emojiType : Constants.messageContentType.messageType,
                    true, {imagePaths, paymentRequests})
                // The draft may have been closed or replaced while its images were prepared.
                if (chatId === newThreadParentChatId && parentMessageId === newThreadParentMessageId)
                    trackThreadDraft(requestId)
            }
            const fileUrlsAndSources = attachments?.fileUrlsAndSources ?? []
            if (fileUrlsAndSources.length === 0) {
                submit([])
                return
            }
            const key = threadDraftKey(chatId, parentMessageId)
            setThreadDraftPreparing(key, true)
            root.rootStore.prepareImages(fileUrlsAndSources, imagePaths => {
                setThreadDraftPreparing(key, false)
                submit(imagePaths)
            })
        }

        function submitThreadSticker(hashId, packId, url, name) {
            if (threadDraft?.pending || threadDraftPreparing)
                return
            threadDraftError = ""
            const requestId = root.threadReplyStore.submitSticker(root.rootStore.chatCommunitySectionModule,
                infoMessageStore.messageModule, newThreadParentChatId, newThreadParentMessageId,
                {hashId, packId, url}, name,
                (chatId, hashId, packId, url, threadId) =>
                    root.rootStore.sendSticker(chatId, hashId, "", packId, url, threadId))
            trackThreadDraft(requestId)
        }

        function trackThreadDraft(requestId) {
            threadDraft = root.threadReplyStore.getRequest(root.rootStore.chatCommunitySectionModule,
                                                           newThreadParentChatId, newThreadParentMessageId)
            if (!requestId)
                threadDraftError = qsTr("Couldn't send thread reply. Try again.")
        }
        // Portrait keeps adjacent pages alive outside the clipped viewport.
        function panelInView(index: int): bool {
            return !root.sectionLayout?.isPortrait
                    || (!root.sectionLayout.panelSwitchOngoing && root.sectionLayout.currentIndex === index)
        }

        readonly property bool threadPanelOpen: !!openThreadId || !!newThreadParentMessageId
        readonly property string openThreadId: root.rootStore.openThreadId
        readonly property string openThreadName: root.rootStore.openThreadName
        readonly property string openThreadParentChatId: root.rootStore.openThreadParentChatId
        property int threadPanelRevision: 0
        property int infoTab: ChatInfoPanel.Default
        property bool threadOpenedFromInfo: false
        property string threadNameEditId

        readonly property bool canOpenMainPaneThreadParent: !!mainPaneThreadParentChatId
                                                            && !root.contentLocked
                                                            && !root.allChannelsAreHiddenBecauseNotPermitted

        readonly property string mainPaneThreadParentChatId: {
            if (!infoMessageStore.threadId)
                return ""
            const chatId = infoMessageStore.chatId
            if (chatId && chatId !== root.activeItemId)
                return chatId
            const model = root.rootStore.chatCommunitySectionModule?.model
            if (!model)
                return ""
            const idx = SQUtils.ModelUtils.indexOf(model, "itemId", root.activeItemId)
            if (idx < 0)
                return ""
            return SQUtils.ModelUtils.get(model, idx, "parentChatId") || ""
        }

        function activateMainPaneThreadParent() {
            const parentChatId = mainPaneThreadParentChatId
            root.subsectionHistory.dropLeaf()
            root.rootStore.chatCommunitySectionModule.setActiveItem(parentChatId)
        }

        function showThreadParentConversation() {
            root.showUsersListRequested(false)
            requestCenterPanel()
            if (root.sectionLayout?.isPortrait)
                root.sectionLayout.setCurrentIndex(StatusSectionLayout.CentralPanel)
        }

        function getThreadMessageModule(threadId) {
            const section = root.rootStore.chatCommunitySectionModule
            if (!threadId || !section)
                return null
            section.prepareChatContentModuleForChatId(threadId)
            return section.getChatContentModule()?.messagesModule ?? null
        }

        function editThreadName(threadId, threadName, parentChatId) {
            if (threadId === infoMessageStore.threadId) {
                d.requestCenterPanel()
                if (root.sectionLayout?.isPortrait)
                    root.sectionLayout.setCurrentIndex(StatusSectionLayout.CentralPanel)
                const header = headerContentLoader.item
                if (header instanceof ChatHeaderContentView)
                    header.beginThreadNameEdit(threadId)
                return
            }

            root.rootStore.chatCommunitySectionModule.setActiveItem(parentChatId)
            threadOpenedFromInfo = false
            threadNameEditId = threadId
            openThreadPanel(threadId, threadName, parentChatId)
        }

        property string threadIdToRename: ""
        function openThreadPanel(threadId, threadName, parentChatId = root.activeItemId) {
            if (root.contentLocked || root.channelAccessPending)
                return
            threadPanelRevision++
            root.rootStore.openThreadPanel(threadId, threadName, parentChatId)
            newThreadParentMessageId = ""
            threadDraftNeedsFocus = false
            // Wait for the right panel page to exist before navigating to it.
            if (root.sectionLayout?.isPortrait)
                Backpressure.setTimeout(root, 50, () => {
                    if (d.openThreadId)
                        root.sectionLayout.setCurrentIndex(StatusSectionLayout.RightPanel)
                })
        }

        function renameThreadFromList(threadId, threadName, parentChatId) {
            threadOpenedFromInfo = false
            root.rootStore.chatCommunitySectionModule.setActiveItem(parentChatId)
            threadIdToRename = threadId
            openThreadPanel(threadId, threadName, parentChatId)
        }
        // The thread closes when the active chat changes, so the parent is always the active one
        readonly property string openThreadParentChatName: {
            if (!openThreadId)
                return ""
            const type = root.chatContentModule?.chatDetails.type
            const isChannel = type === Constants.chatType.communityChat || type === Constants.chatType.publicChat
            return (isChannel ? "# " : "") + root.activeItemName
        }

        readonly property string communityId: root.rootStore.isChatSectionModule ? "" : root.rootStore.communityId

        readonly property bool shouldLoadCenterPanel: !root.isPortraitMode ||
                                                      centerPanelRequested ||
                                                      (root.sectionLayout?.currentIndex ?? StatusSectionLayout.LeftPanel) !== StatusSectionLayout.LeftPanel
        property bool centerPanelRequested: false
        property string listOpenedChatId
        property string composerFocusChatId

        // Typing somewhere else while the request waits withdraws it.
        readonly property Item windowFocusItem: root.Window.activeFocusItem
        onWindowFocusItemChanged: {
            if (composerFocusChatId && (windowFocusItem instanceof TextInput || windowFocusItem instanceof TextEdit)
                    && !windowFocusItem.readOnly)
                composerFocusChatId = ""
        }

        // A newly shown section may still be loading its saved conversation.
        readonly property bool sectionReadyForComposerFocus: !SQUtils.Utils.isMobile
                                                             && root.visible
                                                             && !!root.sectionLayout
                                                             && (root.rootStore.chatCommunitySectionModule?.chatsLoaded ?? true)

        readonly property Timer sectionEntryFocusTimer: Timer {
            interval: 0
            running: d.sectionReadyForComposerFocus
            onTriggered: d.focusComposerOnSectionEntry()
        }

        function focusComposerOnSectionEntry() {
            if (!sectionReadyForComposerFocus || root.rootStore.openCreateChat
                    || (root.sectionLayout.isPortrait
                        && root.sectionLayout.currentIndex !== StatusSectionLayout.CentralPanel))
                return

            composerFocusChatId = root.activeItemId
        }

        // Wait for unresolved access and for the composer to replace the skeleton.
        readonly property bool composerFocusReady: !!composerFocusChatId
                                                   && composerFocusChatId === root.activeItemId
                                                   && (!root.chatPermissionsCheckOngoing || root.canPost)
                                                   && !root.rootStore.oneToOneContactDetailsPending
                                                   && root.visible
                                                   && centerPanelLoader.visible
                                                   && root.sectionLayout?.centerPanel === centerPanelLoader
                                                   && panelInView(StatusSectionLayout.CentralPanel)
                                                   && (root.contentLocked || root.allChannelsAreHiddenBecauseNotPermitted
                                                       || centerPanelLoader.item?.readyComposerChatId === composerFocusChatId)

        readonly property Timer composerFocusTimer: Timer {
            interval: 0
            running: d.composerFocusReady
            onTriggered: d.focusRequestedComposer()
        }

        function focusRequestedComposer() {
            if (!composerFocusReady)
                return

            composerFocusChatId = ""
            // A rename can start while the selected conversation is still loading.
            if (headerContentLoader.item?.threadNameEditing
                    || rightPanelLoader.item?.threadNameEditing
                    || threadToolbarHeaderLoader.item?.threadNameEditing)
                return

            if (centerPanelLoader.item instanceof ChatColumnView)
                centerPanelLoader.item.focusComposer()
        }

        function requestCenterPanel() {
            centerPanelRequested = true
        }

        // With no chat open the centre panel shows the landing page
        function openLandingPage() {
            Global.closeCreateChatView()
            root.rootStore.chatCommunitySectionModule.setActiveItem("")
            requestCenterPanel()
            if (root.sectionLayout?.isPortrait)
                root.sectionLayout.setCurrentIndex(StatusSectionLayout.CentralPanel)
        }

        function openChatFromList(chatId: string) {
            listOpenedChatId = chatId
            if (!SQUtils.Utils.isMobile)
                composerFocusChatId = chatId
            requestCenterPanel()

            if (!root.sectionLayout?.isPortrait)
                return

            // Back to the list leaves this chat active, so tapping its selected
            // row does not run the backend activation that clears keepUnread.
            if (root.sectionLayout.currentIndex === StatusSectionLayout.LeftPanel
                    && chatId === root.activeItemId
                    && chatId === (infoMessageStore.threadId || infoMessageStore.chatId)
                    && infoMessageStore.keepUnread)
                infoMessageStore.messageModule.updateKeepUnread(false)

            root.sectionLayout.setCurrentIndex(StatusSectionLayout.CentralPanel)
        }

        // On portrait the toolbar already carries the back button, so it also hosts the thread title
        readonly property bool threadHeaderInToolbar: threadPanelOpen && !!root.sectionLayout?.isPortrait

        function startThread(parentMessageId) {
            if (newThreadParentMessageId === parentMessageId && newThreadParentChatId === root.activeItemId) {
                threadPanelRevision++
                threadDraftNeedsFocus = true
                Qt.callLater(showThreadDraft)
                return
            }
            closeThreadPanel()
            newThreadParentChatId = root.activeItemId
            threadDraft = root.threadReplyStore.getRequest(root.rootStore.chatCommunitySectionModule,
                                                           newThreadParentChatId, parentMessageId)
            threadDraftError = ""
            threadDraftNeedsFocus = true
            newThreadParentMessageId = parentMessageId
            threadOpenedFromInfo = false
            Qt.callLater(showThreadDraft)
        }

        function showThreadDraft() {
            const panel = rightPanelLoader.item?.newThreadPanel
            if (!panel || !newThreadParentMessageId || !threadDraftNeedsFocus)
                return
            const layout = root.sectionLayout
            // The chrome can still be showing a skeleton after the loader finishes.
            if (layout && (layout.rightPanel !== rightPanelLoader || layout.panelSwitchOngoing))
                return
            if (layout?.isPortrait && layout.currentIndex !== StatusSectionLayout.RightPanel) {
                layout.setCurrentIndex(StatusSectionLayout.RightPanel)
                return
            }
            if (!panel.readyForFocus)
                return
            threadDraftNeedsFocus = false
            panel.chatInput.forceInputActiveFocus()
        }

        function closeThreadPanel() {
            newThreadParentMessageId = ""
            threadDraftNeedsFocus = false
            threadDraft = null
            threadPanelRevision++
            threadNameEditId = ""
            threadIdToRename = ""
            root.rootStore.closeThreadPanel()
        }
    }

    // Users related signals
    signal groupMembersUpdateRequested(string membersPubKeysList)

    // Contacts related data:
    property string myPublicKey

    // Community transfer ownership related props:
    required property bool isPendingOwnershipRequest
    signal finaliseOwnershipClicked

    signal communityInfoButtonClicked()
    signal communityManageButtonClicked()
    signal profileButtonClicked()
    signal openAppSearch(string chatId, string threadId)

    signal requestToJoinClicked
    signal invitationPendingClicked

    signal buyStickerPackRequested(string packId, int price)
    signal tokenPaymentRequested(string recipientAddress, string tokenKey, string rawAmount)

    // Unfurling related requests:
    signal setNeverAskAboutUnfurlingAgain(bool neverAskAgain)

    signal openGifPopupRequest(var params, var cbOnGifSelected, var cbOnClose)

    // Contacts related requests:
    signal changeContactNicknameRequest(string pubKey, string nickname, string displayName, bool isEdit)
    signal removeTrustStatusRequest(string pubKey)
    signal dismissContactRequest(string chatId, string contactRequestId)
    signal acceptContactRequest(string chatId, string contactRequestId)

    // Permissions Related requests:
    signal createPermissionRequested(var holdings, int permissionType, bool isPrivate, var channels)
    signal removePermissionRequested(string key)
    signal editPermissionRequested(string key, var holdings, int permissionType, var channels, bool isPrivate)
    signal prepareTokenModelForCommunityChat(string communityId, string chatId)

    // Community access related requests:
    signal spectateCommunityRequested(string communityId)

    // Navigation
    signal showUsersListRequested(bool show)
    signal navToMsgDetailsRequested(bool navigate)
    signal navToMsgListRequested(bool navigate)
    signal supportBotChatRequested()
    signal selfNotesRequested()
    signal inviteToStatusRequested()
    signal connectOrFindRequested()

    Connections {
        target: root.rootStore.stickersStore.stickersModule

        function onStickerPacksLoaded() {
            root.stickersLoaded = true;
        }
    }

    Connections {
        target: root.rootStore.chatCommunitySectionModule
        ignoreUnknownSignals: true

        function onActiveItemChanged() {
            Global.closeCreateChatView()
        }

        function onThreadFollowFailed(threadId: string, followed: bool, error: string) {
            Global.displayToastMessage(followed ? qsTr("Couldn't follow thread") : qsTr("Couldn't unfollow thread"),
                                       error, "warning", false, Constants.ephemeralNotificationType.danger, "")
        }
    }

    readonly property Item headerContent: Loader {
        visible: !root.allChannelsAreHiddenBecauseNotPermitted && !root.channelAccessPending
        id: headerContentLoader
        sourceComponent: root.contentLocked ? joinCommunityHeaderPanelComponent : chatHeaderContentViewComponent
    }

    // Portrait pages share the toolbar row with its back button.
    readonly property Item rightPanelHeaderContent: !root.sectionLayout?.isPortrait ? null :
                                                   d.threadPanelOpen ? root.threadToolbarHeader :
                                                   rightPanelLoader.item?.headerContent ?? null

    readonly property Item threadToolbarHeader: Loader {
        id: threadToolbarHeaderLoader
        active: d.threadHeaderInToolbar
        sourceComponent: RowLayout {
            id: threadToolbar
            readonly property bool threadNameEditing: threadHeaderInToolbarLoader.item?.editing ?? false

            Loader {
                id: threadHeaderInToolbarLoader
                Layout.fillWidth: true
                sourceComponent: threadHeaderComponent
            }
            StatusToolBarButton {
                objectName: "searchThreadToolbarButton"
                visible: !d.newThreadParentMessageId && !threadToolbar.threadNameEditing
                icon.name: "search"
                tooltip.text: qsTr("Search")
                onClicked: root.openAppSearch(d.openThreadParentChatId, d.openThreadId)
            }
        }
    }

    // Title and parent chat of the open thread, shown in the section toolbar
    // (next to its back button) while the thread page is swiped in on portrait
    Component {
        id: threadHeaderComponent

        ThreadHeader {
            id: panelThreadHeader
            objectName: "threadPanelHeader"
            readonly property bool editRequested: !!threadId && d.threadNameEditId === threadId
                                                 && canEdit && !pending && visible
                                                 && (!d.threadHeaderInToolbar || root.sectionLayout.currentIndex === StatusSectionLayout.RightPanel)

            function editRequestedName() {
                if (!editRequested)
                    return
                beginEditing()
                d.threadNameEditId = ""
            }

            onEditRequestedChanged: if (editRequested) Qt.callLater(panelThreadHeader.editRequestedName)
            Component.onCompleted: if (editRequested) Qt.callLater(panelThreadHeader.editRequestedName)

            Timer {
                interval: 0
                running: !!d.threadIdToRename && d.threadIdToRename === panelThreadHeader.threadId && panelThreadHeader.canEdit
                onTriggered: {
                    d.threadIdToRename = ""
                    panelThreadHeader.beginEditing()
                }
            }
            threadId: d.openThreadId
            threadLinkToCopyShare: threadMessageStore.createThreadLink(d.openThreadParentChatId, d.openThreadId)
            // A draft shows the name the thread gets when it is sent.
            threadName: d.newThreadParentMessageId
                        ? rightPanelLoader.item?.newThreadPanel?.threadName || qsTr("New thread")
                        : threadMessageStore.threadName
            muted: threadMessageStore.threadMuted
            onMuteRequested: interval => threadMessageStore.setThreadMuted(interval)
            onUnmuteRequested: threadMessageStore.setThreadMuted(Constants.MutingVariations.Unmuted)
            parentChatName: d.newThreadParentMessageId ? root.activeItemName : d.openThreadParentChatName
            canOpenParentChat: !!d.openThreadParentChatId && !!d.openThreadId && !d.newThreadParentMessageId
            onParentChatRequested: {
                const parentChatId = d.openThreadParentChatId
                d.showThreadParentConversation()
                d.closeThreadPanel()
                d.threadOpenedFromInfo = false
                if (root.activeItemId !== parentChatId)
                    root.rootStore.chatCommunitySectionModule.setActiveItem(parentChatId)
            }
            canEdit: threadMessageStore.canEditThread
            pending: threadMessageStore.threadEditPending
            onEditNameRequested: Qt.callLater(panelThreadHeader.beginEditing)
            deletePending: threadMessageStore.threadDeletePending
            followed: threadMessageStore.threadFollowed
            onFollowRequested: threadMessageStore.setThreadFollowed(true)
            onUnfollowRequested: threadMessageStore.setThreadFollowed(false)
            onDeleteRequested: threadMessageStore.deleteThread()
            onRenameRequested: name => threadMessageStore.editThread(name)
            onMarkAsReadRequested: root.rootStore.chatCommunitySectionModule.markAllMessagesRead(d.openThreadParentChatId, d.openThreadId)

            ChatStores.MessageStore {
                id: threadMessageStore
                objectName: "threadPanelMessageStore"
                messageModule: d.newThreadParentMessageId ? null : d.getThreadMessageModule(d.openThreadId)
                chatSectionModule: root.rootStore.chatCommunitySectionModule
            }

            Connections {
                target: threadMessageStore.messageModule
                function onThreadDeleteFinished(error: string) {
                    panelThreadHeader.deleteFinished(threadMessageStore.threadDeleteErrorMessage(error))
                }
                function onThreadEditFinished(error: string) {
                    panelThreadHeader.editFinished(error)
                }
            }
        }
    }

    readonly property Item leftPanel: Loader {
        id: contactColumnLoader
        // The panel incubates before it is proxied into the chrome, i.e. with
        // no visual parent. Bound it with the chrome geometry for that phase —
        // otherwise the loader falls back to the chat list's implicit height
        // (its full content height), which builds a delegate for every chat
        // only to discard them once the proxy applies the real size. Bound to
        // the slot's box rather than guessed, the adoption writes nothing.
        width: root.sectionLayout?.leftPanelSlotWidth ?? 0
        height: root.sectionLayout?.leftPanelSlotHeight ?? 0
        asynchronous: true
        visible: contactColumnLoader.status === Loader.Ready
        sourceComponent: root.rootStore.chatCommunitySectionModule.isCommunity()?
                             communtiyColumnComponent :
                             contactsColumnComponent
    }

    readonly property Item centerPanel: Loader {
        id: centerPanelLoader
        asynchronous: true
        visible: centerPanelLoader.status === Loader.Ready && !root.channelAccessPending
        active: d.shouldLoadCenterPanel
        sourceComponent: (root.allChannelsAreHiddenBecauseNotPermitted || root.contentLocked) ?
                             joinCommunityCenterPanelComponent : chatColumnViewComponent
        onLoaded: d.requestCenterPanel()
    }

    readonly property bool mainViewShowsThread: !!infoMessageStore.threadId

    onMainViewShowsThreadChanged: {
        if (mainViewShowsThread) {
            // Cancel pending swipe cleanup so it cannot clear the saved Info request.
            d.threadPanelRevision++
        } else if (root.showUsersList && root.sectionLayout?.isPortrait) {
            Qt.callLater(() => {
                if (!root.mainViewShowsThread && root.showRightPanel && root.showUsersList
                        && root.sectionLayout?.currentIndex === StatusSectionLayout.CentralPanel)
                    root.sectionLayout.setCurrentIndex(StatusSectionLayout.RightPanel)
            })
        }
    }

    readonly property bool showRightPanel: {
        // Keep the Info request and tab so the chat can restore them on return.
        if (root.mainViewShowsThread || root.contentLocked)
            return false

        if (d.threadPanelOpen)
            return true

        if (root.rootStore.openCreateChat ||
                !root.showUsersList || !root.chatContentModule)
            return false

        // Info also exposes threads and pins in one-to-one chats.
        return true
    }

    // Until the active chat/content module exists, `showRightPanel` is false
    // only because its answer is not known yet. Let the section chrome keep
    // the user-requested members column in that interval instead of resizing
    // from shown → hidden → shown as this view initializes.
    readonly property bool rightPanelDecisionReady: root.mainViewShowsThread
                                                  || d.threadPanelOpen
                                                  || !root.showUsersList
                                                  || root.contentLocked
                                                  || root.rootStore.openCreateChat
                                                  || root.allChannelsAreHiddenBecauseNotPermitted
                                                  || !!root.chatContentModule

    onNavToMsgDetailsChanged: {
        if (root.navToMsgDetails) {
            d.requestCenterPanel()
            if (root.sectionLayout)
                root.sectionLayout.setCurrentIndex(StatusSectionLayout.CentralPanel)
            root.navToMsgDetailsRequested(false)
        }
    }

    onNavToMsgListChanged: {
        if (root.navToMsgList) {
            root.navigateToMessageList()
        }
    }

    Component.onCompleted: {
        if (root.navToMsgList) {
            root.navigateToMessageList()
        }
    }

    function navigateToMessageList() {
        if (root.sectionLayout)
            root.sectionLayout.setCurrentIndex(StatusSectionLayout.LeftPanel)
        root.navToMsgListRequested(false)
    }

    readonly property Item rightPanel: Loader {
        id: rightPanelLoader
        width: Constants.chatSectionRightColumnWidth
        height: root.sectionLayout?.height ?? 0

        // Loaded only while shown — hiding the members list discards it —
        // and asynchronously behind the skeleton: the members list must
        // never delay a chat switch.
        active: root.showRightPanel
        asynchronous: true

        Loader {
            objectName: "membersPanelSkeleton"
            anchors.fill: parent
            active: rightPanelLoader.active
                    && rightPanelLoader.status !== Loader.Ready
            visible: active
            sourceComponent: MembersListSkeleton {}
        }

        sourceComponent: d.threadPanelOpen ? threadChatPanelComponent : infoPanelComponent
        onLoaded: Qt.callLater(d.showThreadDraft)
    }

    Connections {
        target: root.threadReplyStore
        function onFinished(requestId, chatId, parentMessageId, threadId, threadName, error) {
            if (!d.threadDraft || requestId !== d.threadDraft.requestId
                    || chatId !== d.newThreadParentChatId || parentMessageId !== d.newThreadParentMessageId)
                return
            if (!error) {
                if (d.threadDraft.asThread)
                    d.openThreadPanel(threadId, threadName)
                else
                    d.closeThreadPanel()
            }
        }
    }

    Loader {
        id: threadMentions
        active: !!d.newThreadParentMessageId || rightPanelLoader.item?.currentTab === ChatInfoPanel.Threads
        sourceComponent: MentionResolver {
            sourceModel: names.model
            nameRole: "preferredDisplayName"
            selfPubKey: root.myPublicKey
            selfName: root.rootStore?.name ?? ""
            aliasProvider: pubKey => root.rootStore.generateAlias(pubKey)
            MentionNamesAdaptor {
                id: names
                chatUsersModel: root.usersModel
                contactsModel: root.rootStore.contactsModel
            }
        }
    }

    ModelEntry {
        id: threadParent
        sourceModel: d.newThreadParentMessageId ? infoMessageStore.messagesModel : null
        key: "id"
        value: d.newThreadParentMessageId
        cacheOnRemoval: true
    }

    ChatStores.MessageStore {
        id: infoMessageStore
        messageModule: root.chatContentModule?.messagesModule ?? null
        chatSectionModule: root.rootStore.chatCommunitySectionModule
    }

    Component {
        id: infoPanelComponent

        ChatInfoPanel {
            id: infoPanel
            sectionModule: root.rootStore.chatCommunitySectionModule
            canManageThread: (threadId, parentChatId) =>
                infoMessageStore.chatId === parentChatId && infoMessageStore.canManageThreadById(threadId)
            threadChangesPending: infoMessageStore.threadDeletePending || infoMessageStore.threadEditPending
            headerInToolbar: !!root.sectionLayout?.isPortrait
            visible: rightPanelLoader.status === Loader.Ready
            chatKey: root.chatContentModule?.getMyChatId() ?? ""
            myPublicKey: root.myPublicKey
            membersAvailable: root.chatContentModule?.chatDetails.isUsersListAvailable ?? false
            threadsEnabled: root.threadsFeatureEnabled && !(root.chatContentModule?.messagesModule.threadId ?? "")
            threadsModel: currentTab === ChatInfoPanel.Threads && threadsEnabled
                          ? root.chatContentModule?.messagesModule.threadsModel ?? null : null
            threadMentionResolver: threadMentions.item
            threadsLoading: root.chatContentModule?.messagesModule.threadsLoading ?? false
            threadsError: root.chatContentModule?.messagesModule.threadsError ?? false
            membersContent: membersPanelComponent
            pinsContent: pinsPanelComponent
            requestedTab: d.infoTab
            onTabRequested: tab => d.infoTab = tab
            onLoadThreadsRequested: root.chatContentModule?.messagesModule.loadChatThreads()
            onOpenThreadRequested: threadId => {
                d.threadOpenedFromInfo = true
                const title = SQUtils.ModelUtils.getByKey(threadsModel, "key", threadId, "title")
                d.openThreadPanel(threadId, title)
            }
            onRenameThreadRequested: (threadId, threadName, parentChatId) =>
                d.renameThreadFromList(threadId, threadName, parentChatId)
            onThreadMuteRequested: (threadId, parentChatId, interval) => {
                if (infoMessageStore.chatId === parentChatId)
                    infoMessageStore.setThreadMutedById(threadId, interval)
            }
            onThreadFollowRequested: (threadId, parentChatId, followed) => {
                if (infoMessageStore.chatId === parentChatId)
                    infoMessageStore.setThreadFollowedById(threadId, followed)
            }
            onThreadDeleteRequested: (threadId, parentChatId) => {
                if (infoMessageStore.chatId === parentChatId)
                    infoMessageStore.deleteThreadById(threadId)
            }
        }
    }

    Component {
        id: pinsPanelComponent

        Item {
            PinnedMessagesList {
                id: pinsList
                objectName: "chatInfoPinsList"
                anchors.fill: parent
                spacing: Theme.halfPadding / 2
                store: root.rootStore
                messageStore: infoMessageStore
                chatId: root.chatContentModule?.getMyChatId() ?? ""
                joined: root.joined
                isPinActionAvailable: {
                    if (infoMessageStore.chatType === Constants.chatType.privateGroupChat)
                        return root.rootStore.isUserAllowedToSendMessage
                    if (infoMessageStore.chatType === Constants.chatType.oneToOne)
                        return root.rootStore.isSelfChat || (root.rootStore.oneToOneChatContact?.isContact ?? false)
                    return infoMessageStore.amIChatAdmin || infoMessageStore.isPinMessageAllowedForMembers
                }
                gifUnfurlingEnabled: root.gifUnfurlingEnabled
                neverAskAboutUnfurlingAgain: root.neverAskAboutUnfurlingAgain
                model: SortFilterProxyModel {
                    id: pinsModel
                    sourceModel: root.chatContentModule?.pinnedMessagesModel ?? null
                    filters: SQUtils.SearchFilter {
                        roleName: "unparsedText"
                        searchPhrase: rightPanelLoader.item?.searchText ?? ""
                        enabled: searchPhrase.length > 0
                        syntax: RegExpFilter.FixedString
                    }
                    sorters: RoleSorter { roleName: "timestamp"; sortOrder: Qt.DescendingOrder }
                }
                onUnpinMessageRequested: messageId => infoMessageStore.unpinMessage(messageId)
                onJumpToMessageRequested: messageId => {
                    infoMessageStore.jumpToMessage(messageId)
                    if (root.sectionLayout?.isPortrait)
                        root.sectionLayout.setCurrentIndex(StatusSectionLayout.CentralPanel)
                }
                onSetNeverAskAboutUnfurlingAgain: neverAskAgain => root.setNeverAskAboutUnfurlingAgain(neverAskAgain)
                onOpenGifPopupRequest: (params, cbOnGifSelected, cbOnClose) => root.openGifPopupRequest(params, cbOnGifSelected, cbOnClose)
            }
            StatusBaseText {
                objectName: "chatInfoPinsState"
                anchors.centerIn: parent
                width: parent.width - 2 * Theme.padding
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.WordWrap
                visible: pinsModel.count === 0
                color: Theme.palette.secondaryText
                text: rightPanelLoader.item?.searchText ? qsTr("No pinned messages found") : qsTr("Pinned messages will appear here.")
            }
        }
    }

    Component {
        id: membersPanelComponent

        UserListPanel {
            // async incubation parents the partially-built panel into the
            // scene early — keep it invisible behind the skeleton until ready.
            // Binding the model eagerly is fine: the roster arrives sorted from
            // Nim, so a chat switch pays no sorting.
            visible: rightPanelLoader.status === Loader.Ready

            chatType: root.chatContentModule?.chatDetails.type || Constants.chatType.unknown
            isAdmin: root.chatContentModule?.amIChatAdmin() || false

            headerVisible: false
            searchText: rightPanelLoader.item?.searchText ?? ""
            label: qsTr("Members")
            communityMemberReevaluationStatus: root.communityMemberReevaluationStatus

            usersModel: root.usersModel
            getEmojiHashFn: root.getEmojiHashFn

            onOpenProfileRequested: Global.openProfilePopup(pubKey, null)
            onReviewContactRequestRequested: Global.openReviewContactRequestPopup(pubKey, null)
            onSendContactRequestRequested: Global.openContactRequestPopup(pubKey, null)
            onEditNicknameRequested: Global.openNicknamePopupRequested(pubKey, null)
            onBlockContactRequested: Global.blockContactRequested(pubKey)
            onUnblockContactRequested: Global.unblockContactRequested(pubKey)
            onMarkAsUntrustedRequested: Global.markAsUntrustedRequested(pubKey)
            onRemoveContactRequested: Global.removeContactRequested(pubKey)

            onRemoveNicknameRequested: {
                const oldName = SQUtils.ModelUtils.getByKey(usersModel, "pubKey", pubKey, "localNickname")
                root.changeContactNicknameRequest(pubKey, "", oldName, true)
            }

            onCreateOneToOneChatRequested: {
                Global.changeAppSectionBySectionType(Constants.appSection.chat)
                root.rootStore.chatCommunitySectionModule.createOneToOneChat("", pubKey, "")
            }

            onRemoveTrustStatusRequested: root.removeTrustStatusRequest(pubKey)
            onRemoveContactFromGroupRequested: root.rootStore.removeMemberFromGroupChat(pubKey)

            onMarkAsTrustedRequested: Global.openMarkAsIDVerifiedPopup(pubKey, null)
            onRemoveTrustedMarkRequested: Global.openRemoveIDVerificationDialog(pubKey, null)
        }
    }

    Component {
        id: threadChatPanelComponent

        ColumnLayout {
            id: threadPanel
            readonly property alias newThreadPanel: newThreadLoader.item
            readonly property bool threadNameEditing: threadHeaderLoader.item?.editing ?? false
            spacing: 0

            RowLayout {
                visible: !d.threadHeaderInToolbar
                Layout.fillWidth: true
                Layout.minimumHeight: 64
                Layout.leftMargin: Theme.padding
                Layout.rightMargin: Theme.halfPadding
                spacing: 0

                StatusIcon {
                    Layout.preferredWidth: 16
                    Layout.preferredHeight: 16
                    Layout.rightMargin: Theme.padding
                    icon: "thread"
                    color: Theme.palette.baseColor1
                }

                Loader {
                    id: threadHeaderLoader
                    Layout.fillWidth: true
                    active: !d.threadHeaderInToolbar
                    sourceComponent: threadHeaderComponent
                }

                RowLayout {
                    spacing: 0
                    visible: !threadPanel.threadNameEditing

                    StatusToolBarButton {
                        objectName: "searchThreadButton"
                        visible: !d.newThreadParentMessageId
                        icon.name: "search"
                        tooltip.text: qsTr("Search")
                        onClicked: root.openAppSearch(d.openThreadParentChatId, d.openThreadId)
                    }

                    StatusToolBarButton {
                        objectName: "closeThreadPanelButton"
                        icon.name: "close"
                        tooltip.text: qsTr("Close thread")
                        onClicked: {
                            const returnToInfo = d.threadOpenedFromInfo
                            if (!returnToInfo)
                                root.showUsersListRequested(false)
                            d.closeThreadPanel()
                            d.threadOpenedFromInfo = false
                        }
                    }
                }
            }

            Rectangle {
                visible: !d.threadHeaderInToolbar
                Layout.fillWidth: true
                Layout.preferredHeight: 1
                color: Theme.palette.separator
            }

            ChatInputInlineLinks {
                chatInput: newThreadLoader.item?.chatInput ?? null
                messageStore: infoMessageStore
                contactsModel: root.rootStore.contactsModel
            }

            Loader {
                id: newThreadLoader
                objectName: "newThreadLoader"
                Layout.fillWidth: true
                Layout.fillHeight: true
                active: !!d.newThreadParentMessageId
                visible: active
                onLoaded: Qt.callLater(d.showThreadDraft)
                sourceComponent: NewThreadPanel {
                    focusOnOpen: false
                    onReadyForFocusChanged: if (readyForFocus) Qt.callLater(d.showThreadDraft)
                    threadsEnabledV2: root.threadsFeatureEnabledV2
                    parentMessageText: threadParent.item?.unparsedText ?? ""
                    initialText: d.threadDraft?.text ?? ""
                    initialThreadName: d.threadDraft?.name ?? ""
                    initialMentionsMap: threadMentions.item?.resolveFor(d.threadDraft?.text ?? "", "") ?? ({})
                    pending: (d.threadDraft?.pending ?? false) || d.threadDraftPreparing
                    error: d.threadDraftError || d.threadDraft?.error || ""
                    usersModel: root.usersModel
                    parentMessageContent: Component {
                        MessageView {
                            objectName: "newThreadParentMessage"
                            rootStore: root.rootStore
                            messageStore: infoMessageStore
                            textAppearance: root.textAppearance
                            previewAppearance: root.previewAppearance
                            messageHeaderServices: root.messageHeaderServices
                            chatId: d.newThreadParentChatId
                            messageId: d.newThreadParentMessageId
                            unparsedText: threadParent.item?.unparsedText ?? ""
                            mentionsMap: threadMentions.item?.resolveFor(unparsedText, threadParent.item?.mentionedNames ?? "") ?? ({})
                            senderId: threadParent.item?.senderId ?? ""
                            senderDisplayName: threadParent.item?.senderDisplayName ?? ""
                            senderIcon: threadParent.item?.senderIcon ?? ""
                            senderColorId: threadParent.item?.senderColorId ?? 0
                            messageContentType: threadParent.item?.contentType ?? Constants.messageContentType.messageType
                            messageTimestamp: threadParent.item?.timestamp ?? 0
                            deleted: threadParent.item?.deleted ?? false
                            deletedBy: threadParent.item?.deletedBy ?? ""
                            deletedByContactDisplayName: threadParent.item?.deletedByContactDisplayName ?? ""
                            deletedByContactIcon: threadParent.item?.deletedByContactIcon ?? ""
                            deletedByContactColorId: threadParent.item?.deletedByContactColorId ?? 0
                            isEdited: threadParent.item?.isEdited ?? false
                            paymentRequestModel: threadParent.item?.paymentRequestModel ?? null
                            linkPreviewModel: threadParent.item?.linkPreviewModel ?? null
                            links: threadParent.item?.links ?? ""
                            transactionParams: threadParent.item?.transactionParameters ?? null
                            messageAttachments: threadParent.item?.messageAttachments ?? ""
                            albumMessageImages: threadParent.item?.albumMessageImages ?? ""
                            albumCount: threadParent.item?.albumImagesCount ?? 0
                            formatBalance: (amount, key) => root.rootStore.formatTokenAmount(amount, key)
                            messageImage: threadParent.item?.messageImage ?? ""
                            sticker: threadParent.item?.sticker ?? ""
                            stickerPack: threadParent.item?.stickerPack ?? 0
                            isInPinnedPopup: true
                            isThreadView: true
                            shouldRepeatHeader: true
                        }
                    }
                    canPost: root.canPost && root.rootStore.sectionDetails.joined
                             && !root.rootStore.sectionDetails.amIBanned
                             && root.rootStore.isUserAllowedToSendMessage
                             && !(root.chatContentModule?.chatDetails.blocked ?? false)
                    paymentRequestFeatureEnabled: root.paymentRequestFeatureEnabled
                    areTestNetworksEnabled: root.areTestNetworksEnabled
                    formatBalance: (amount, key) => root.rootStore.formatTokenAmount(amount, key)
                    onSendRequested: (text, threadName, attachments) => d.submitThreadDraft(text, threadName, attachments)
                    onOpenPaymentRequestModal: (onPaymentRequested, callback) =>
                                               Global.openPaymentRequestModalRequested(onPaymentRequested, callback)
                    onStickerSendRequested: (hashId, packId, url, threadName) =>
                                            d.submitThreadSticker(hashId, packId, url, threadName)
                    onOpenGifPopupRequest: (params, cbOnGifSelected, cbOnClose) =>
                                           root.openGifPopupRequest(params, cbOnGifSelected, cbOnClose)
                }
            }

            // Keep a thread's models and bindings together for its entire lifetime.
            Loader {
                Layout.fillWidth: true
                Layout.fillHeight: true
                active: !threadContents.object && !!d.openThreadId
                visible: active
                sourceComponent: MessagesChatSkeleton {}
            }

            Instantiator {
                id: threadContents
                objectName: "threadContentsInstantiator"
                asynchronous: true
                model: d.openThreadId ? [d.openThreadId] : []
                onObjectAdded: (index, object) => object.parent = threadPanel

                delegate: ChatColumnView {
                    textAppearance: root.textAppearance
                    previewAppearance: root.previewAppearance
                    messageHeaderServices: root.messageHeaderServices
                    Layout.fillWidth: true
                    Layout.fillHeight: true

                    required property string modelData
                    threadId: modelData
                    parentModule: root.rootStore.chatCommunitySectionModule
                    rootStore: root.rootStore
                    createChatPropertiesStore: root.createChatPropertiesStore
                    messagesViewEnabled: rightPanelLoader.status === Loader.Ready
                    panelInView: d.panelInView(StatusSectionLayout.RightPanel)
                    areTestNetworksEnabled: root.areTestNetworksEnabled
                    stickersLoaded: root.stickersLoaded
                    reactionEmojiModel: root.reactionEmojiModel
                    viewAndPostHoldingsModel: root.viewAndPostPermissionsModel
                    getTokenByKeyOrGroupKeyFromAllTokens: root.getTokenByKeyOrGroupKeyFromAllTokens
                    canPost: !root.rootStore.chatCommunitySectionModule.isCommunity() || root.canPost
                    amISectionAdmin: root.amISectionAdmin
                    amIBanned: root.sectionItemModel ? root.sectionItemModel.amIBanned : false
                    sendViaPersonalChatEnabled: root.sendViaPersonalChatEnabled
                    messageLinkSharingEnabled: root.messageLinkSharingEnabled
                    threadsFeatureEnabled: root.threadsFeatureEnabled
                    threadsFeatureEnabledV2: root.threadsFeatureEnabledV2
                    disabledTooltipText: root.disabledTooltipText
                    paymentRequestFeatureEnabled: root.paymentRequestFeatureEnabled
                    joined: root.joined
                    gifUnfurlingEnabled: root.gifUnfurlingEnabled
                    neverAskAboutUnfurlingAgain: root.neverAskAboutUnfurlingAgain
                    usersModel: root.usersModel
                    myPublicKey: root.myPublicKey
                    threadName: d.openThreadName

                    onOpenStickerPackPopup: stickerPackId => Global.openPopup(statusStickerPackClickPopup, {packId: stickerPackId})
                    onTokenPaymentRequested: (recipientAddress, tokenKey, rawAmount) =>
                                             root.tokenPaymentRequested(recipientAddress, tokenKey, rawAmount)
                    onSetNeverAskAboutUnfurlingAgain: neverAskAgain => root.setNeverAskAboutUnfurlingAgain(neverAskAgain)
                    onOpenGifPopupRequest: (params, cbOnGifSelected, cbOnClose) =>
                                               root.openGifPopupRequest(params, cbOnGifSelected, cbOnClose)
                    onChangeContactNicknameRequest: root.changeContactNicknameRequest(pubKey, nickname, displayName, isEdit)
                    onRemoveTrustStatusRequest: root.removeTrustStatusRequest(pubKey)
                    onDismissContactRequest: root.dismissContactRequest(chatId, contactRequestId)
                    onAcceptContactRequest: root.acceptContactRequest(chatId, contactRequestId)
                    onSpectateCommunityRequested: communityId => root.spectateCommunityRequested(communityId)
                    onSupportBotChatRequested: root.supportBotChatRequested()
                    onSelfNotesRequested: root.selfNotesRequested()
                    onInviteToStatusRequested: root.inviteToStatusRequested()
                    onConnectOrFindRequested: root.connectOrFindRequested()
                }
            }
        }
    }

    onChatContentModuleChanged: {
        if (!root.chatContentModule || !root.chatContentModule.chatDetails)
            return

        // WORKAROUND: This forces navigation to community details (specific channel) or
        // specific 1:1 chat whenever the active section is set and comes from a in-app link
        // navigation where the ui-state is stored temporaryly in main root store
        //
        // NOTE: It only affects behavior in portrait mode
        if(root.navToMsgDetails) {
            d.requestCenterPanel()
            if (root.sectionLayout)
                root.sectionLayout.setCurrentIndex(StatusSectionLayout.CentralPanel)
            root.navToMsgDetailsRequested(false)
        }
    }

    Connections {
        target: root.sectionLayout

        function onCurrentIndexChanged() {
            if (root.sectionLayout.currentIndex !== StatusSectionLayout.LeftPanel)
                d.requestCenterPanel()
            Qt.callLater(d.showThreadDraft)
        }

        function onRightPanelChanged() {
            Qt.callLater(d.showThreadDraft)
        }

        function onPanelSwitchEnded() {
            Qt.callLater(d.showThreadDraft)
        }

        function onSwiped(previous, current) {
            if (root.mainViewShowsThread)
                return

            if (root.sectionLayout.isPortrait && previous === StatusSectionLayout.CentralPanel
                    && current === StatusSectionLayout.LeftPanel && d.threadDraftNeedsFocus) {
                d.closeThreadPanel()
            }

            // showUsersList is normally cleared by swiping back, but may
            // remain true e.g. by closing app with user list open or in
            // case of dynamic layout change. In that case the flag should be
            // cleared for consistency.
            if (previous === StatusSectionLayout.LeftPanel
                && current === StatusSectionLayout.CentralPanel
                && root.showUsersList) {
                Qt.callLater(() => {
                    if (!root.mainViewShowsThread)
                        root.showUsersListRequested(false)
                })
            }

            if (previous !== StatusSectionLayout.RightPanel)
                return

            // Setting timeout to let the swipe animation to complete. The workaround
            // is needed because SwipeView doesn't expose any API to detect completed
            // swipe action
            const revisionAtSwipe = d.threadPanelRevision
            Backpressure.setTimeout(root, 300, () => {
                if (d.threadPanelRevision !== revisionAtSwipe
                        || root.sectionLayout.currentIndex === StatusSectionLayout.RightPanel)
                    return
                d.closeThreadPanel()
                root.showUsersListRequested(false)
            })
        }
    }

    Component {
        id: chatHeaderContentViewComponent
        ChatHeaderContentView {
            visible: !!root.rootStore.currentChatContentModule()

            rootStore: root.rootStore
            mutualContactsModel: root.mutualContactsModel

            usersModel: root.usersModel
            amIChatAdmin: root.amIChatAdmin
            showMembersButtonHighlighted: root.showUsersList && !d.threadPanelOpen
            threadMuted: infoMessageStore.threadMuted
            canOpenThreadParentChat: d.canOpenMainPaneThreadParent
            onThreadParentChatRequested: {
                d.showThreadParentConversation()
                d.activateMainPaneThreadParent()
            }
            onMuteThreadRequested: interval => infoMessageStore.setThreadMuted(interval)
            onUnmuteThreadRequested: infoMessageStore.setThreadMuted(Constants.MutingVariations.Unmuted)

            onSearchButtonClicked: root.openAppSearch(root.chatContentModule?.getMyChatId() ?? "",
                                                       root.chatContentModule?.messagesModule.threadId ?? "")
            onDisplayEditChannelPopup: {
                // contactColumnLoader is asynchronous — drop the request if
                // the panel is still incubating
                if (!contactColumnLoader.item)
                    return
                Global.openPopup(contactColumnLoader.item.createChannelPopup, {
                    isEdit: true,
                    chatId: chatId,
                    channelName: chatName,
                    channelDescription: chatDescription,
                    channelEmoji: chatEmoji,
                    channelColor: chatColor,
                    categoryId: chatCategoryId,
                    channelPosition: channelPosition,
                    deleteChatConfirmationDialog: deleteDialog,
                    hideIfPermissionsNotMet: hideIfPermissionsNotMet
                });
            }

            onGroupMembersUpdateRequested: root.groupMembersUpdateRequested(membersPubKeysList)
            onShowPinsRequested: {
                d.infoTab = ChatInfoPanel.Pins
                if (d.threadPanelOpen)
                    d.closeThreadPanel()
                root.showUsersListRequested(true)
            }
            onToggleShowMembersRequested: {
                if (d.threadPanelOpen) {
                    d.closeThreadPanel()
                    root.showUsersListRequested(true)
                } else {
                    if (!root.showUsersList)
                        d.infoTab = ChatInfoPanel.Default
                    root.showUsersListRequested(!root.showUsersList)
                }
            }
        }
    }

    Component {
        id: joinCommunityHeaderPanelComponent
        JoinCommunityHeaderPanel {
            readonly property var chatContentModule: root.rootStore.currentChatContentModule() || null
            joinCommunity: false
            color: chatContentModule?.chatDetails.color || "transparent"
            channelName: chatContentModule?.chatDetails.name || ""
            channelDesc: chatContentModule?.chatDetails.description || ""
        }
    }

    Component {
        id: chatColumnViewComponent

        ChatColumnView {
            parentModule: root.rootStore.chatCommunitySectionModule
            rootStore: root.rootStore
            threadName: root.activeItemName

            messagesViewEnabled: centerPanelLoader.status === Loader.Ready
            panelInView: d.panelInView(StatusSectionLayout.CentralPanel)

            areTestNetworksEnabled: root.areTestNetworksEnabled
            createChatPropertiesStore: root.createChatPropertiesStore
            stickersLoaded: root.stickersLoaded
            reactionEmojiModel: root.reactionEmojiModel
            rowPool: root.rowPool
            textAppearance: root.textAppearance
            previewAppearance: root.previewAppearance
            messageHeaderServices: root.messageHeaderServices
            viewAndPostHoldingsModel: root.viewAndPostPermissionsModel
            getTokenByKeyOrGroupKeyFromAllTokens: root.getTokenByKeyOrGroupKeyFromAllTokens
            canPost: !root.rootStore.chatCommunitySectionModule.isCommunity() || root.canPost
            amISectionAdmin: root.amISectionAdmin
            amIBanned: root.sectionItemModel ? root.sectionItemModel.amIBanned : false
            sendViaPersonalChatEnabled: root.sendViaPersonalChatEnabled
            messageLinkSharingEnabled: root.messageLinkSharingEnabled
            threadsFeatureEnabled: root.threadsFeatureEnabled
            threadsFeatureEnabledV2: root.threadsFeatureEnabledV2
            disabledTooltipText: root.disabledTooltipText
            paymentRequestFeatureEnabled: root.paymentRequestFeatureEnabled
            extraLeftPadding: root.extraLeftPadding
            joined: root.joined

            // Unfurling related data:
            gifUnfurlingEnabled: root.gifUnfurlingEnabled
            neverAskAboutUnfurlingAgain: root.neverAskAboutUnfurlingAgain

            // Users related data:
            usersModel: root.usersModel

            // Contacts related data:
            myPublicKey: root.myPublicKey

            onOpenStickerPackPopup: stickerPackId => Global.openPopup(statusStickerPackClickPopup, {packId: stickerPackId})
            onTokenPaymentRequested: root.tokenPaymentRequested(recipientAddress, tokenKey, rawAmount)
            onRenameThreadRequested: (threadId, threadName) => {
                d.threadOpenedFromInfo = false
                d.threadIdToRename = threadId
                d.openThreadPanel(threadId, threadName)
            }
            onOpenThreadRequested: (threadId, threadName, parentMessageId) => {
                const draft = root.threadReplyStore.getRequest(root.rootStore.chatCommunitySectionModule,
                                                              root.activeItemId, parentMessageId)
                if (!threadId || draft)
                    d.startThread(parentMessageId)
                else {
                    d.threadOpenedFromInfo = false
                    d.openThreadPanel(threadId, threadName)
                }
            }

            // Unfurling related requests:
            onSetNeverAskAboutUnfurlingAgain: neverAskAgain => root.setNeverAskAboutUnfurlingAgain(neverAskAgain)

            onOpenGifPopupRequest: (params, cbOnGifSelected, cbOnClose) => root.openGifPopupRequest(params, cbOnGifSelected, cbOnClose)

            // Contacts related requests:
            onChangeContactNicknameRequest: root.changeContactNicknameRequest(pubKey, nickname, displayName, isEdit)
            onRemoveTrustStatusRequest: root.removeTrustStatusRequest(pubKey)
            onDismissContactRequest: root.dismissContactRequest(chatId, contactRequestId)
            onAcceptContactRequest: root.acceptContactRequest(chatId, contactRequestId)

            // Community access related requests:
            onSpectateCommunityRequested: (communityId) => {
                root.spectateCommunityRequested(communityId)
            }

            onSupportBotChatRequested: () => {
                root.supportBotChatRequested()
            }
            onSelfNotesRequested: root.selfNotesRequested()
            onInviteToStatusRequested: root.inviteToStatusRequested()
            onConnectOrFindRequested: root.connectOrFindRequested()
        }
    }

    Component {
        id: joinCommunityCenterPanelComponent

        JoinCommunityCenterPanel {
            joinCommunity: false
            allChannelsAreHiddenBecauseNotPermitted: root.allChannelsAreHiddenBecauseNotPermitted
            name: sectionItemModel.name
            channelName: root.chatContentModule?.chatDetails.name || ""
            viewOnlyHoldingsModel: root.viewOnlyPermissionsModel
            viewAndPostHoldingsModel: root.viewAndPostPermissionsModel
            assetsModel: root.assetsModel
            collectiblesModel: root.collectiblesModel
            getTokenByKeyOrGroupKeyFromAllTokens: root.getTokenByKeyOrGroupKeyFromAllTokens
            requestToJoinState: root.requestToJoinState
            requiresRequest: !root.amIMember
            channelAccessDenied: root.contentLocked
            requirementsMet: root.missingEncryptionKey ||
                             (root.canView && viewOnlyPermissionsModel.count > 0) ||
                             (root.canPost && viewAndPostPermissionsModel.count > 0)
            requirementsCheckPending: root.chatPermissionsCheckOngoing
            missingEncryptionKey: root.missingEncryptionKey
            onRequestToJoinClicked: root.requestToJoinClicked()
            onInvitationPendingClicked: root.invitationPendingClicked()
        }
    }

    Component {
        id: threadListContextMenuComponent

        ThreadContextMenu {
            objectName: "threadListContextMenu"
            threadId: threadMenuData.threadId
            isMobile: SQUtils.Utils.isMobile
            followed: listedThreadMessages.threadFollowed
            muted: listedThreadMessages.threadMuted
            pinned: false
            pinEnabled: false
            deleteEnabled: listedThreadMessages.canEditThread && !listedThreadMessages.threadEditPending &&
                           !listedThreadMessages.threadDeletePending && !listedThreadParentMessages.threadDeletePending
            threadLinkToCopyShare: listedThreadMessages.createThreadLink(listedThreadMessages.chatId, threadMenuData.threadId)
            editEnabled: deleteEnabled
            openHandler: function(threadId) { threadMenuData.threadId = threadId }
            onMuteRequested: interval => listedThreadMessages.setThreadMuted(interval)
            onUnmuteRequested: listedThreadMessages.setThreadMuted(Constants.MutingVariations.Unmuted)
            onFollowRequested: listedThreadMessages.setThreadFollowed(true)
            onUnfollowRequested: listedThreadMessages.setThreadFollowed(false)
            onDeleteRequested: listedThreadParentMessages.deleteThreadById(threadMenuData.threadId)
            onEditNameRequested: d.editThreadName(threadMenuData.threadId, listedThreadMessages.threadName, listedThreadMessages.chatId)
            onMarkAsReadRequested: root.rootStore.chatCommunitySectionModule.markAllMessagesRead(listedThreadMessages.chatId, threadMenuData.threadId)

            QtObject {
                id: threadMenuData
                property string threadId
            }

            ChatStores.MessageStore {
                id: listedThreadMessages
                objectName: "threadListMessageStore"
                messageModule: d.getThreadMessageModule(threadMenuData.threadId)
            }

            ChatStores.MessageStore {
                id: listedThreadParentMessages
                objectName: "threadListParentMessageStore"
                messageModule: d.getThreadMessageModule(listedThreadMessages.chatId)
            }
        }
    }

    Component {
        id: contactsColumnComponent
        ContactsColumnView {
            threadContextMenu: threadListContextMenuComponent
            chatSectionModule: root.rootStore.chatCommunitySectionModule
            store: root.rootStore
            isPortraitMode: root.isPortraitMode

            onAddRemoveGroupMemberClicked: {
                if (headerContentLoader.item && headerContentLoader.item instanceof ChatHeaderContentView) {
                    headerContentLoader.item.addRemoveGroupMember()
                }
            }
            onChatItemClicked: id => d.openChatFromList(id)

            onConnectOrFindRequested: root.connectOrFindRequested()
            onInviteToStatusRequested: root.inviteToStatusRequested()
            onChatToBotRequested: root.supportBotChatRequested()
            onLandingPageRequested: d.openLandingPage()
        }
    }

    Component {
        id: communtiyColumnComponent
        CommunityColumnView {
            threadContextMenu: threadListContextMenuComponent
            communitySectionModule: root.rootStore.chatCommunitySectionModule
            communityData: root.sectionItemModel
            joinedMembersCount: root.joinedMembersCount
            store: root.rootStore
            communitiesStore: root.communitiesStore
            walletAssetsStore: root.walletAssetsStore
            currencyStore: root.currencyStore
            isPendingOwnershipRequest: root.isPendingOwnershipRequest
            ensCommunityPermissionsEnabled: root.ensCommunityPermissionsEnabled
            spectatedPermissionsModel: root.spectatedPermissionsModel

            onInfoButtonClicked: root.communityInfoButtonClicked()
            onManageButtonClicked: root.communityManageButtonClicked()
            onFinaliseOwnershipClicked: root.finaliseOwnershipClicked()
            onChatItemClicked: id => d.openChatFromList(id)

            // Permissions Related requests:
            onCreatePermissionRequested: root.createPermissionRequested(holdings, permissionType, isPrivate, channels)
            onRemovePermissionRequested: root.removePermissionRequested(key)
            onEditPermissionRequested: root.editPermissionRequested(key, holdings, permissionType, channels, isPrivate)
            onPrepareTokenModelForCommunityChatRequested: root.prepareTokenModelForCommunityChat(communityId, chatId)
        }
    }

    onShowUsersListChanged: {
        Qt.callLater(() => {
            if (root.showUsersList && !root.mainViewShowsThread) {
                d.requestCenterPanel()
                root.sectionLayout?.goToNextPanel()
            }
        })
    }

    Component {
        id: statusStickerPackClickPopup
        StatusStickerPackClickPopup {
            store: root.rootStore
            onBuyClicked: root.buyStickerPackRequested(packId, price)
            onClosed: destroy()
        }
    }
}
