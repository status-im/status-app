import QtQml
import QtQuick
import SortFilterProxyModel

import StatusQ
import StatusQ.Core.Theme
import StatusQ.Core.Utils as SQUtils
import StatusQ.Layout
import StatusQ.Core.Backpressure

import AppLayouts.Chat.panels

import utils

import shared.stores as SharedStores
import shared.stores.send

import AppLayouts.stores as AppStores
import AppLayouts.Chat.stores as ChatStores
import AppLayouts.Profile.stores as ProfileStores
import AppLayouts.Wallet.stores as WalletStores

import mainui.adaptors

StatusSectionLoader {
    id: root

    // Stores
    required property AppStores.RootStore rootStore
    required property AppStores.ContactsStore contactsStore
    required property AppStores.AccountSettingsStore accountSettingsStore
    required property AppStores.FeatureFlagsStore featureFlagsStore
    required property SharedStores.RootStore sharedRootStore
    property SharedStores.UtilsStore utilsStore
    required property SharedStores.CurrenciesStore currencyStore
    required property SharedStores.CommunityTokensStore communityTokensStore
    required property SharedStores.NetworkConnectionStore networkConnectionStore
    required property SharedStores.NetworksStore networksStore
    required property TransactionStore transactionStore
    required property WalletStores.TokensStore tokensStore
    required property WalletStores.WalletAssetsStore walletAssetsStore
    required property ProfileStores.AdvancedStore advancedStore
    required property ChatStores.CreateChatPropertiesStore createChatPropertiesStore

    // Adaptors / shared loaders / handlers
    required property ContactsModelAdaptor contactsAdaptor
    required property HandlersManagerLoader popupHandler
    property SortFilterProxyModel reactionEmojiModel
    property DelegatePool rowPool: null
    required property ChatTextAppearance textAppearance
    required property ChatTextAppearance previewAppearance
    required property MessageHeaderServices messageHeaderServices

    // Inputs
    required property bool createChatViewOpened
    required property bool isPortraitMode
    property bool activityCenterOpen: false

    property bool navToMsgDetails: root.rootStore.navToMsgDetails

    // Bridges the chat profile button to the global app-section navigation.
    signal openAppSearchRequested(string chatId, string threadId)

    signal supportBotChatRequested()
    // From the list header and landing page standing in while the section loads
    signal inviteToStatusRequested()
    signal connectOrFindRequested()
    signal termsOfUseRequested()
    signal privacyPolicyRequested()

    // Back-navigation contract for AppMain's back chain. The chrome is
    // interactive while the section item still incubates, so the loader must
    // answer for it during that phase; once loaded, the item leads.
    readonly property bool canGoBack: root.item?.canGoBack ?? sectionLayout.canGoBack
    function tryGoBack() {
        if (root.item && typeof root.item.tryGoBack === "function")
            return root.item.tryGoBack()
        return sectionLayout.tryGoBack()
    }

    asynchronous: true

    // See CommunityChatLoader: before ChatView has an active chat/content
    // module, false means “not decided” rather than “hide the members panel”.
    readonly property bool rightPanelDecisionReady: root.item?.rightPanelDecisionReady ?? false
    // The landing page has no chat whose members or threads to list
    readonly property bool showRightPanel: !d.showLandingPage
                                         && (root.rightPanelDecisionReady
                                             ? (root.item?.showRightPanel ?? false)
                                             : root.accountSettingsStore.showUsersList)


    readonly property real leftPanelWidth: sectionLayout.leftPanelSlotWidth
    readonly property bool panelSwapGateReady: root.item?.sectionDataReady ?? true
    readonly property bool messengerChatVisible: root.visible && !root.createChatViewOpened
                                                 && !root.activityCenterOpen
                                                 && (root.item?.activeChatContentVisible ?? false)
                                                 && root.item?.sectionDataReady
                                                 && centerPanelGate.up
                                                 && root.item?.centerPanel?.status === Loader.Ready
                                                 && (!sectionLayout.isPortrait ||
                                                     (!sectionLayout.panelSwitchOngoing &&
                                                      sectionLayout.currentIndex === StatusSectionLayout.CentralPanel))

    // The section chrome is owned by the loader: it shows instantly with
    // skeleton panels and swaps in the real panels produced by ChatView
    // (LayoutItemProxy retarget) as each one finishes incubating. Each slot is
    // gated on its own readiness flag, not on `root.item`: ChatView's panels
    // exist as soon as the section loads, but an asynchronous one is an empty
    // Loader until it is ready, and retargeting the proxy to it releases the
    // skeleton (setParentItem(null) + setVisible(false)) and paints nothing.
    StatusSectionLayout {
        id: sectionLayout
        objectName: "sectionChrome"

        anchors.fill: parent

        userUID: root.userUID
        sectionName: root.sectionName

        headerContent: headerGate.up ? root.item.headerContent : headerSkeleton
        leftPanel: leftPanelGate.up ? root.item.leftPanel : listSkeleton
        centerPanel: centerPanelGate.up ? root.item.centerPanel : chatSkeleton
        rightPanel: rightPanelGate.up ? root.item.rightPanel : membersSkeleton
        showRightPanel: root.showRightPanel
        rightPanelHeaderContent: root.item?.rightPanelHeaderContent ?? null
        subsectionHistory: root.item?.viewSubsectionHistory ?? null
        contentHistory: root.item?.viewContentHistory ?? null
        landscapeBackButtonVisible: headerGate.up && (contentHistory?.canGoBackToParentChat ?? false)

        leftPanelWidthOverride: root.leftPanelWidthOverride

        onBackButtonClicked: tryGoBack()
        onPanelSwitchStarted: d.panelSwitchOngoing = true
        onPanelSwitchEnded: d.panelSwitchOngoing = false
    }

    // One gate per chrome slot: skeleton→panel promotion waits out the
    // chrome's panel-switch animation.
    PanelSwapGate {
        id: headerGate
        ready: root.panelSwapGateReady && (root.item?.headerReady ?? false)
        switchOngoing: d.panelSwitchOngoing
    }

    PanelSwapGate {
        id: leftPanelGate
        ready: root.panelSwapGateReady && (root.item?.leftPanelReady ?? false)
        switchOngoing: d.panelSwitchOngoing
    }

    PanelSwapGate {
        id: centerPanelGate
        ready: root.panelSwapGateReady && (root.item?.centerPanelReady ?? false)
        switchOngoing: d.panelSwitchOngoing
    }

    PanelSwapGate {
        id: rightPanelGate
        ready: root.panelSwapGateReady && (root.item?.rightPanelReady ?? false)
        switchOngoing: d.panelSwitchOngoing
    }

    // Skeleton slot items carry the same page paddings as the real panels.
    // Each skeleton lives behind a Loader gated on its slot: an alive
    // invisible skeleton re-evaluates its tile geometry bindings on every
    // resize for the lifetime of the section.
    Loader {
        id: headerSkeleton
        objectName: "headerSkeleton"
        active: !headerGate.up
        visible: active
        sourceComponent: ChatHeaderSkeleton {}
    }

    Loader {
        id: listSkeleton
        objectName: "leftPanelSkeleton"
        active: !leftPanelGate.up
        visible: active

        // The real header: invite and start-chat act app-globally, so they
        // remain functional while the section incubates
        sourceComponent: MessagesListSkeleton {
            createChatOpened: root.createChatViewOpened

            onStartChatClicked: {
                if (root.createChatViewOpened) {
                    Global.closeCreateChatView()
                } else {
                    Global.openCreateChatView()
                }
            }
            onInviteToStatusRequested: root.inviteToStatusRequested()
            onChatToBotRequested: d.requestSupportBotChat()
        }
    }

    Loader {
        id: chatSkeleton
        objectName: "centerPanelSkeleton"
        active: !centerPanelGate.up
        visible: active

        // No chat to load: the landing page it ends on is there from the start
        sourceComponent: d.showLandingPage ? landingPage : messagesSkeleton

        Component {
            id: messagesSkeleton

            MessagesChatSkeleton {
                anchors.fill: parent
                anchors.margins: Theme.padding
                anchors.leftMargin: Theme.xlPadding
                anchors.rightMargin: Theme.xlPadding
            }
        }

        Component {
            id: landingPage

            EmptyChatPanel {
                anchors.fill: parent

                onInviteToStatusRequested: root.inviteToStatusRequested()
                onConnectOrFindRequested: root.connectOrFindRequested()
                onSupportBotChatRequested: d.requestSupportBotChat()
                onSelfNotesRequested: d.requestSelfNotes()
                onTermsOfUseRequested: root.termsOfUseRequested()
                onPrivacyPolicyRequested: root.privacyPolicyRequested()
            }
        }
    }

    Loader {
        id: membersSkeleton
        objectName: "rightPanelSkeleton"
        active: !rightPanelGate.up
        visible: active

        sourceComponent: MembersListSkeleton {}
    }

    // Later, when the rest of the app has the store too
    onContactsStoreChanged: {
        Qt.callLater(d.runHeldRequest)
    }

    onNavToMsgDetailsChanged: {
        if (root.navToMsgDetails) {
            ++d.navigationRequestSerial
            if (!d.openingSettled)
                d.requestedChatOnOpening = true
        }
    }

    Component {
        id: chatRootStoreComp

        ChatStores.RootStore {
            contactsStore: root.contactsStore
            currencyStore: root.currencyStore
            communityTokensStore: root.communityTokensStore
            openCreateChat: root.createChatViewOpened
            networkConnectionStore: root.networkConnectionStore
            isChatSectionModule: true
        }
    }

    QtObject {
        id: d

        property ChatStores.RootStore chatRootStore: null
        property bool showUsersPanel: root.accountSettingsStore.showUsersList

        // The portrait chrome animates panel switches and brackets them with
        // panelSwitchStarted/Ended: a panel that becomes ready mid-slide
        // keeps its skeleton (via its PanelSwapGate) until the slide ends,
        // or the swap frame stutters it.
        property bool panelSwitchOngoing: false

        readonly property var chatSection: d.chatRootStore?.chatCommunitySectionModule ?? null
        readonly property bool chatsReady: d.chatSection?.chatsLoaded ?? false
        readonly property bool showLandingPage: d.chatsReady ? !d.chatSection.activeItem?.id
                                                            : root.accountSettingsStore.chatLandingPage
        property bool openedOnLandingPage: false
        // ChatView can consume the navigation request before the chats are ready.
        property bool requestedChatOnOpening: false
        property int navigationRequestSerial: 0
        // Decide once the chat section has applied its initial selection.
        property bool openingSettled: false
        // A window still without a size counts as portrait, whatever the device
        readonly property bool chromeSized: sectionLayout.width > 0

        onShowLandingPageChanged: Qt.callLater(d.updateLandingPage)
        onChatsReadyChanged: Qt.callLater(d.updateLandingPage)

        // Later, when the mode has followed the size
        onChromeSizedChanged: Qt.callLater(d.updateLandingPage)

        function updateLandingPage() : void {
            if (d.chatsReady && root.accountSettingsStore.chatLandingPage !== d.showLandingPage)
                root.accountSettingsStore.setChatLandingPage(d.showLandingPage)

            if (d.openingSettled || !d.chromeSized)
                return
            d.openingSettled = d.chatsReady
            if (!root.isPortraitMode)
                return
            if (!d.showLandingPage) {
                if (d.chatsReady && d.openedOnLandingPage && !d.requestedChatOnOpening
                        && sectionLayout.currentIndex === StatusSectionLayout.CentralPanel)
                    sectionLayout.jumpToIndex(StatusSectionLayout.LeftPanel)
                return
            }
            if (d.openedOnLandingPage || sectionLayout.currentIndex !== StatusSectionLayout.LeftPanel)
                return
            d.openedOnLandingPage = true
            sectionLayout.jumpToIndex(StatusSectionLayout.CentralPanel)
            // A set members-list flag would slide the view on to the right panel
            if (d.showUsersPanel) {
                d.showUsersPanel = false
                root.accountSettingsStore.setShowUsersList(false)
            }
        }

        // The latest tile request made before the contacts store, which comes with the session
        property var heldRequest: null

        function withContactsStore(request) : void {
            d.heldRequest = root.contactsStore ? null : request
            if (root.contactsStore)
                request()
        }

        function runHeldRequest() : void {
            if (d.heldRequest)
                d.withContactsStore(d.heldRequest)
        }

        function requestSupportBotChat() : void {
            d.withContactsStore(() => root.supportBotChatRequested())
        }

        function requestSelfNotes() : void {
            d.withContactsStore(() => root.contactsStore.joinPrivateChat(root.contactsStore.myPublicKey))
        }
    }

    Component.onCompleted: {
        if (root.navToMsgDetails)
            d.requestedChatOnOpening = true
        Qt.callLater(() => QmlCompiler.precompile(QmlCompiler.chatUrl))
        // A later start shows the section before its chats are loaded
        d.updateLandingPage()
        loadSection()
    }

    function loadSection() {
        if (!root.active)
            return
        if (!!root.item)
            return
        if (!d.chatRootStore)
            d.chatRootStore = chatRootStoreComp.createObject(root)
        d.updateLandingPage()
        setSource(QmlCompiler.chatUrl, {
            visible: false,
            isChatView: true,
            sectionLayout: sectionLayout,
            showUsersList:                  Qt.binding(() => d.showUsersPanel),
            rootStore:                      Qt.binding(() => d.chatRootStore),
            threadReplyStore:               Qt.binding(() => root.rootStore.messagingRootStore.threadReplyStore),
            createChatPropertiesStore:      Qt.binding(() => root.createChatPropertiesStore),
            tokensStore:                    Qt.binding(() => root.tokensStore),
            transactionStore:               Qt.binding(() => root.transactionStore),
            walletAssetsStore:              Qt.binding(() => root.walletAssetsStore),
            currencyStore:                  Qt.binding(() => root.currencyStore),
            networksStore:                  Qt.binding(() => root.networksStore),
            advancedStore:                  Qt.binding(() => root.advancedStore),
            utilsStore:                     Qt.binding(() => root.utilsStore),
            reactionEmojiModel:             Qt.binding(() => root.reactionEmojiModel),
            sendViaPersonalChatEnabled:     Qt.binding(() => root.featureFlagsStore.sendViaPersonalChatEnabled),
            disabledTooltipText:            Qt.binding(() => !root.networkConnectionStore.walletReadyForTransactionsEnabled
                                                   ? root.networkConnectionStore.walletReadyForTransactionsToolTipText : ""),
            messageLinkSharingEnabled:      Qt.binding(() => root.featureFlagsStore.messageLinkSharingEnabled),
            threadsFeatureEnabled:          Qt.binding(() => root.featureFlagsStore.threadsEnabled),
            threadsFeatureEnabledV2:        Qt.binding(() => root.featureFlagsStore.threadsEnabledV2),
            paymentRequestFeatureEnabled:   Qt.binding(() => root.featureFlagsStore.paymentRequestEnabled),
            extraLeftPadding:               Qt.binding(() => root.isPortraitMode ? SQUtils.Utils.swipeIndicatorWidth : 0),
            isPortraitMode:                 Qt.binding(() => root.isPortraitMode),
            mutualContactsModel:            Qt.binding(() => root.contactsAdaptor.mutualContacts),
            gifUnfurlingEnabled:            Qt.binding(() => root.sharedRootStore.gifUnfurlingEnabled),
            neverAskAboutUnfurlingAgain:    Qt.binding(() => root.sharedRootStore.neverAskAboutUnfurlingAgain),
            usersModel:                     Qt.binding(() => d.chatRootStore.activeChatType === Constants.chatType.oneToOne ? root.contactsAdaptor.mutualContacts
                                                                                                                            : d.chatRootStore.usersStore.usersModel),
            myPublicKey:                    Qt.binding(() => root.contactsStore.myPublicKey),
            navToMsgDetails:                Qt.binding(() => root.rootStore.navToMsgDetails),
            navToMsgList:                   Qt.binding(() => root.rootStore.navToMsgList),
            leftPanelWidthOverride:         Qt.binding(() => root.leftPanelWidthOverride),
            rowPool:                        Qt.binding(() => root.rowPool),
            textAppearance:                 Qt.binding(() => root.textAppearance),
            previewAppearance:              Qt.binding(() => root.previewAppearance),
            messageHeaderServices:          Qt.binding(() => root.messageHeaderServices),
        })
    }

    onLoaded: {
        item.visible = true
        // ChatView can emit its acknowledgment before this loader connects to it.
        if (root.navToMsgDetails) {
            sectionLayout.setCurrentIndex(StatusSectionLayout.CentralPanel)
            root.rootStore.setNavToMsgDetailsFlag(false)
        }
    }

    onActiveChanged: {
        if (root.active) {
            loadSection()
            return
        }
        if (!!d.chatRootStore) {
            d.chatRootStore.destroy()
            d.chatRootStore = null
        }
    }

    Connections {
        target: root.item
        ignoreUnknownSignals: true

        function onShowUsersListRequested(show) {
            d.showUsersPanel = show //optimistic; update settings after a short delay to avoid jank from the panel resize
            Backpressure.setTimeout(root, 300, () => {
                root.accountSettingsStore.setShowUsersList(show)
            })
        }
        function onProfileButtonClicked() {
            Global.changeAppSectionBySectionType(Constants.appSection.profile)
        }
        function onOpenAppSearch(chatId, threadId) { root.openAppSearchRequested(chatId, threadId) }
        function onBuyStickerPackRequested(packId, price) {
            root.popupHandler.buyStickerPack(packId, price)
        }
        function onTokenPaymentRequested(recipientAddress, tokenKey, rawAmount) {
            root.popupHandler.openTokenPaymentRequest(recipientAddress, tokenKey, rawAmount)
        }
        function onSetNeverAskAboutUnfurlingAgain(neverAskAgain) {
            root.sharedRootStore.setNeverAskAboutUnfurlingAgain(neverAskAgain)
        }
        function onOpenGifPopupRequest(params, cbOnGifSelected, cbOnClose) {
            root.popupHandler.openGifs(params, cbOnGifSelected, cbOnClose)
        }
        function onGroupMembersUpdateRequested(membersPubKeysList) {
            d.chatRootStore.usersStore.groupMembersUpdateRequested(membersPubKeysList)
        }
        function onChangeContactNicknameRequest(pubKey, nickname, displayName, isEdit) {
            root.contactsStore.changeContactNickname(pubKey, nickname, displayName, isEdit)
        }
        function onRemoveTrustStatusRequest(pubKey) { root.contactsStore.removeTrustStatus(pubKey) }
        function onDismissContactRequest(chatId, contactRequestId) {
            root.contactsStore.dismissContactRequest(chatId, contactRequestId)
        }
        function onAcceptContactRequest(chatId, contactRequestId) {
            root.contactsStore.acceptContactRequest(chatId, contactRequestId)
        }
        function onNavToMsgDetailsRequested(navigate) {
            if (!navigate && !d.openingSettled)
                d.requestedChatOnOpening = true
            if (navigate) {
                root.rootStore.setNavToMsgDetailsFlag(true)
                return
            }
            const serial = d.navigationRequestSerial
            // Reset after the bound ChatView property finishes updating.
            Backpressure.setTimeout(root, 0, () => {
                if (serial === d.navigationRequestSerial && root.navToMsgDetails)
                    root.rootStore.setNavToMsgDetailsFlag(false)
            })
        }
        function onNavToMsgListRequested(navigate) {
            root.rootStore.setNavToMsgListFlag(navigate)
        }
        function onSupportBotChatRequested() {
            root.supportBotChatRequested()
        }
        function onSelfNotesRequested() {
            d.requestSelfNotes()
        }
        function onInviteToStatusRequested() {
            root.inviteToStatusRequested()
        }
        function onConnectOrFindRequested() {
            root.connectOrFindRequested()
        }
    }
}
