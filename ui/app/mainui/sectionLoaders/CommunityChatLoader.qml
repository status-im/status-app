import QtQml
import QtQuick
import SortFilterProxyModel

import StatusQ
import StatusQ.Core
import StatusQ.Core.Theme
import StatusQ.Core.Utils as SQUtils
import StatusQ.Core.Backpressure
import StatusQ.Layout

import utils

import shared.stores as SharedStores
import shared.stores.send

import AppLayouts.stores as AppStores
import AppLayouts.stores.Messaging as MessagingStores
import AppLayouts.Communities.stores
import AppLayouts.Communities.panels
import AppLayouts.Chat.adaptors
import AppLayouts.Chat.panels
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
    required property CommunitiesStore communitiesStore
    required property MessagingStores.MessagingRootStore messagingRootStore
    required property ChatStores.CreateChatPropertiesStore createChatPropertiesStore

    required property ContactsModelAdaptor contactsAdaptor
    required property HandlersManagerLoader popupHandler
    property SortFilterProxyModel reactionEmojiModel
    property DelegatePool rowPool: null
    required property ChatTextAppearance textAppearance
    required property ChatTextAppearance previewAppearance
    required property MessageHeaderServices messageHeaderServices

    // Per-community inputs
    required property string sectionId
    required property var sectionItemModel

    required property bool createChatViewOpened
    required property bool isPortraitMode

    /// The community section is the current one.
    property bool sectionCurrent: false

    /// The app is in front: Inactive (a system sheet on top) still is,
    /// Suspended is not.
    property bool appInFront: Qt.application.state === Qt.ApplicationActive
                              || Qt.application.state === Qt.ApplicationInactive

    /// Mobile gives the UI back while it is not on screen (SectionDropPolicy);
    /// desktop keeps it from the first visit on.
    property bool dropWhenNotShown: SQUtils.Utils.isMobile
    property alias dropDelay: dropPolicy.dropDelay

    /// Whether the section's UI should exist.
    readonly property bool keepLoaded: root.dropWhenNotShown ? dropPolicy.keepLoaded
                                                             : d.visited || root.sectionCurrent

    /// The section's UI went away (a Drop).
    signal uiReleased()

    signal openAppSearchRequested(string chatId, string threadId)
    signal supportBotChatRequested()
    signal inviteToStatusRequested()
    signal connectOrFindRequested()

    LoggingCategory {
        id: dropLog
        name: "status.community.drop"
        defaultLogLevel: LoggingCategory.Warning
    }

    SectionDropPolicy {
        id: dropPolicy
        objectName: "dropPolicy"

        shown: root.sectionCurrent && root.appInFront
        current: root.sectionCurrent
        inBackground: !root.appInFront
        // unsaved settings edits live only in the UI
        held: root.item?.currentIndex === d.settingsViewIndex
    }

    /// The system is short of memory (SystemUtils.memoryPressure).
    function memoryPressure(critical) {
        dropPolicy.memoryPressure(critical)
    }

    onKeepLoadedChanged: console.info(dropLog, root.sectionId, keepLoaded ? "kept" : "dropped")

    // Back-navigation contract for AppMain's back chain. The chrome is
    // interactive while the section item still incubates, so the loader must
    // answer for it during that phase; once loaded, the item leads.
    readonly property bool canGoBack: root.item?.canGoBack
                                      ?? chromeLoader.item?.canGoBack ?? false
    function tryGoBack() {
        if (root.item && typeof root.item.tryGoBack === "function")
            return root.item.tryGoBack()
        return chromeLoader.item?.tryGoBack() ?? false
    }

    asynchronous: true

    // Host-driven gate for the chrome and its skeletons: with one loader
    // instantiated per community, building the full chrome plus four live
    // skeletons for never-visited sections is pure startup waste, but only
    // the host knows which delegate is (or is about to become) the shown
    // one — including during startup, while the app is still covered and
    // nothing is effectively visible yet. Defaults to true so a standalone
    // instance behaves like a plain, always-chromed loader.
    property bool chromeNeeded: true

    // `ChatView.showRightPanel` is temporarily false before it has an active
    // chat/content module. Keep the column at the persisted user preference
    // until that decision is meaningful; otherwise the loading chrome visibly
    // resizes true → false → true while a community starts.
    readonly property bool rightPanelDecisionReady: root.item?.rightPanelDecisionReady ?? false
    readonly property bool showRightPanel: root.rightPanelDecisionReady
                                         ? (root.item?.showRightPanel ?? false)
                                         : root.accountSettingsStore.showUsersList

    readonly property bool panelSwapGateReady: root.item?.sectionDataReady ?? true

    // The section chrome is owned by the loader: it shows instantly with
    // skeleton panels and swaps in the real panels produced by ChatView
    // (LayoutItemProxy retarget) as each one finishes incubating. Each slot is
    // gated on its own readiness flag, not on `root.item`: ChatView's panels
    // exist as soon as the section loads, but an asynchronous one is an empty
    // Loader until it is ready, and retargeting the proxy to it releases the
    // skeleton (setParentItem(null) + setVisible(false)) and paints nothing.
    // The chrome is hidden while ChatLayout shows a full-page view
    // (join/banned/offline community view or the community settings page).
    Loader {
        id: chromeLoader

        anchors.fill: parent
        active: root.chromeNeeded

        onLoaded: d.restoreShownPanel()

        sourceComponent: StatusSectionLayout {
            objectName: "sectionChrome"

            userUID: root.userUID
            sectionName: root.sectionName

            visible: !root.item || !root.item.ownsFullPage

            headerContent: headerGate.up ? root.item.headerContent : headerSkeleton
            leftPanel: leftPanelGate.up ? root.item.leftPanel : channelsSkeleton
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
    }

    // The panel shown is part of the section's view state: it outlives the UI.
    // The right panel (a thread, the members) comes back as the chat.
    Connections {
        target: chromeLoader.item

        function onCurrentIndexChanged() {
            const panel = Math.min(chromeLoader.item.currentIndex, StatusSectionLayout.CentralPanel)

            if (d.chatRootStore)
                d.chatRootStore.setShownPanel(panel)
            else
                d.unsavedShownPanel = panel
        }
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
        active: root.chromeNeeded && !headerGate.up
        visible: active
        sourceComponent: ChatHeaderSkeleton {}
    }

    Loader {
        id: channelsSkeleton
        objectName: "leftPanelSkeleton"
        active: root.chromeNeeded && !leftPanelGate.up
        visible: active

        sourceComponent: CommunityChannelsSkeleton {
            // The community identity is known before the section loads, so
            // the real header shows immediately above the skeleton rows
            name: root.sectionItemModel?.name ?? ""
            membersCount: root.sectionItemModel?.joinedMembersCount ?? 0
            image: root.sectionItemModel?.image ?? ""
            color: root.sectionItemModel?.color ?? "transparent"

            onCommunityMenuRequested: button => Global.communityMenuRequested(root.sectionItemModel, button)
        }
    }

    Loader {
        id: chatSkeleton
        objectName: "centerPanelSkeleton"
        active: root.chromeNeeded && !centerPanelGate.up
        visible: active

        sourceComponent: MessagesChatSkeleton {
            anchors.fill: parent
            anchors.margins: Theme.padding
            anchors.leftMargin: Theme.xlPadding
            anchors.rightMargin: Theme.xlPadding
        }
    }

    Loader {
        id: membersSkeleton
        objectName: "rightPanelSkeleton"
        active: root.chromeNeeded && !rightPanelGate.up
        visible: active

        sourceComponent: MembersListSkeleton {}
    }

    // The active channel's members, from the community roster
    ChannelMembersAdaptor {
        id: channelMembers

        rosterModel: d.chatRootStore?.usersStore.rosterModel ?? null
        chatId: d.chatRootStore?.activeChatContentModule?.chatDetails.id ?? ""
    }

    Component {
        id: chatRootStoreComp

        ChatStores.RootStore {
            contactsStore: root.contactsStore
            currencyStore: root.currencyStore
            communityTokensStore: root.communityTokensStore
            openCreateChat: root.createChatViewOpened
            networkConnectionStore: root.networkConnectionStore
            isChatSectionModule: false
            communityId: root.sectionId
        }
    }

    QtObject {
        id: d

        // Read after the switch that raised the request, once the target section is current.
        readonly property bool navToMsgDetailsRequested: root.sectionCurrent && root.rootStore.navToMsgDetails
        property bool navToMsgDetails: false
        onNavToMsgDetailsRequestedChanged: Qt.callLater(d.updateNavToMsgDetails)

        function updateNavToMsgDetails() : void {
            // Off first, so a request raised before the last one was cleared still shows as a change
            d.navToMsgDetails = false
            d.navToMsgDetails = d.navToMsgDetailsRequested
        }

        readonly property url url: QmlCompiler.chatUrl
        property ChatStores.RootStore chatRootStore: null
        property var newCommunityStore: null
        property int pendingSettingsSection: -1
        property int pendingSettingsSubsection: -1
        property bool showUsersPanel: root.accountSettingsStore.showUsersList
        property int pendingViewIndex: -1
        readonly property int channelsViewIndex: 0
        readonly property int settingsViewIndex: 1
        property bool visited: false
        property bool uiStarted: false
        // chosen while there were no stores to keep it
        property int unsavedShownPanel: -1

        function restoreShownPanel() {
            if (!chromeLoader.item || !d.chatRootStore)
                return
            if (d.unsavedShownPanel !== -1) {
                d.chatRootStore.setShownPanel(d.unsavedShownPanel)
                d.unsavedShownPanel = -1
                return
            }
            chromeLoader.item.setCurrentIndex(d.chatRootStore.shownPanel)
        }

        // The view switch may arrive while the section still incubates —
        // queue it and replay on load, like the settings subsection below
        function openCommunityView(index) {
            if (root.item) {
                root.item.currentIndex = index
                return
            }
            pendingViewIndex = index
        }

        // The portrait chrome animates panel switches and brackets them with
        // panelSwitchStarted/Ended: a panel that becomes ready mid-slide
        // keeps its skeleton (via its PanelSwapGate) until the slide ends,
        // or the swap frame stutters it.
        property bool panelSwitchOngoing: false

        function clearStores() {
            pendingSettingsSection = -1
            pendingSettingsSubsection = -1
            pendingViewIndex = -1
            if (d.chatRootStore) {
                d.chatRootStore.destroy()
                d.chatRootStore = null
            }
            if (d.newCommunityStore) {
                d.newCommunityStore.destroy()
                d.newCommunityStore = null
            }
        }

        function createStores() {
            if (!d.chatRootStore)
                d.chatRootStore = chatRootStoreComp.createObject(root)
            if (!d.newCommunityStore)
                d.newCommunityStore = root.messagingRootStore.createCommunityRootStore(root, root.sectionId)
        }

        function applyPendingCommunitySettingsSubsection() {
            if (!root.item ||
                    pendingSettingsSection === -1 ||
                    pendingSettingsSubsection === -1) {
                return
            }

            root.item.switchToCommunitySettingsSubsection(pendingSettingsSection,
                                                          pendingSettingsSubsection)
            pendingSettingsSection = -1
            pendingSettingsSubsection = -1
        }

        function openCommunitySettingsSubsection(subsection, subsectionItem) {
            pendingSettingsSection = subsection
            pendingSettingsSubsection = subsectionItem
            applyPendingCommunitySettingsSubsection()
        }
    }

    function loadSection() {
        if (!root.active)
            return
        d.visited = true
        if (!!root.item)
            return
        d.uiStarted = true
        d.createStores()
        d.restoreShownPanel()
        setSource(d.url, {
            isChatView:                     false,
            visible:                        false,
            sectionLayout:                  Qt.binding(() => chromeLoader.item),
            showUsersList:                  Qt.binding(() => d.showUsersPanel),
            reactionEmojiModel:             Qt.binding(() => root.reactionEmojiModel),
            sectionItemModel:               Qt.binding(() => root.sectionItemModel),
            createChatPropertiesStore:      Qt.binding(() => root.createChatPropertiesStore),
            communitiesStore:               Qt.binding(() => root.communitiesStore),
            communitySettingsDisabled:      Qt.binding(() => !root.advancedStore.isManageCommunityOnTestModeEnabled
                                                         && (root.rootStore.isProduction && root.networksStore.areTestNetworksEnabled)),
            newCommunityStore:              Qt.binding(() => d.newCommunityStore),
            rootStore:                      Qt.binding(() => d.chatRootStore),
            threadReplyStore:               Qt.binding(() => root.messagingRootStore.threadReplyStore),
            tokensStore:                    Qt.binding(() => root.tokensStore),
            transactionStore:               Qt.binding(() => root.transactionStore),
            walletAssetsStore:              Qt.binding(() => root.walletAssetsStore),
            currencyStore:                  Qt.binding(() => root.currencyStore),
            networksStore:                  Qt.binding(() => root.networksStore),
            advancedStore:                  Qt.binding(() => root.advancedStore),
            utilsStore:                     Qt.binding(() => root.utilsStore),
            messageLinkSharingEnabled:      Qt.binding(() => root.featureFlagsStore.messageLinkSharingEnabled),
            threadsFeatureEnabled:          Qt.binding(() => root.featureFlagsStore.threadsEnabled),
            threadsFeatureEnabledV2:        Qt.binding(() => root.featureFlagsStore.threadsEnabledV2),
            paymentRequestFeatureEnabled:   Qt.binding(() => root.featureFlagsStore.paymentRequestEnabled),
            extraLeftPadding:               Qt.binding(() => root.isPortraitMode ? SQUtils.Utils.swipeIndicatorWidth : 0),
            mutualContactsModel:            Qt.binding(() => root.contactsAdaptor.mutualContacts),
            gifUnfurlingEnabled:            Qt.binding(() => root.sharedRootStore.gifUnfurlingEnabled),
            neverAskAboutUnfurlingAgain:    Qt.binding(() => root.sharedRootStore.neverAskAboutUnfurlingAgain),
            usersModel:                     Qt.binding(() => channelMembers.model),
            myPublicKey:                    Qt.binding(() => root.contactsStore.myPublicKey),
            navToMsgDetails:                Qt.binding(() => d.navToMsgDetails),
            leftPanelWidthOverride:         Qt.binding(() => root.leftPanelWidthOverride),
            rowPool:                        Qt.binding(() => root.rowPool),
            textAppearance:                 Qt.binding(() => root.textAppearance),
            previewAppearance:              Qt.binding(() => root.previewAppearance),
            messageHeaderServices:          Qt.binding(() => root.messageHeaderServices),
        })
    }

    onLoaded: {
        root.item.visible = true
        if (d.pendingViewIndex !== -1) {
            root.item.currentIndex = d.pendingViewIndex
            d.pendingViewIndex = -1
        }
        d.applyPendingCommunitySettingsSubsection()
    }
    
    onActiveChanged: {
        if (root.active) {
            loadSection()
            return
        }
        d.clearStores()
        if (d.uiStarted) {
            d.uiStarted = false
            root.uiReleased()
        }
    }

    Component.onCompleted: {
        d.updateNavToMsgDetails()
        Qt.callLater(() => QmlCompiler.precompile(QmlCompiler.chatUrl))
        loadSection()
    }

    Connections {
        target: Global
        function onSwitchToCommunitySettings(communityId) {
            if (communityId !== root.sectionId)
                return
            d.openCommunityView(d.settingsViewIndex)
        }
        function onSwitchToCommunityChannelsView(communityId) {
            if (communityId !== root.sectionId)
                return
            d.openCommunityView(d.channelsViewIndex)
        }
        function onSwitchToCommunitySettingsSubsection(communityId, subsection, subsectionItem) {
            if (communityId !== root.sectionId)
                return
            d.openCommunitySettingsSubsection(subsection, subsectionItem)
        }
    }

    Connections {
        target: root.rootStore

        function onCommunityMembershipRequestsRequested(communityId: string) {
            if (communityId !== root.sectionId)
                return
            d.openCommunitySettingsSubsection(Constants.CommunitySettingsSections.Members,
                                              Constants.CommunityMembershipSubSections.MembershipRequests)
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
            root.rootStore.setNavToMsgDetailsFlag(navigate)
        }
        function onSupportBotChatRequested() {
            root.supportBotChatRequested()
        }
        function onSelfNotesRequested() {
            root.contactsStore.joinPrivateChat(root.contactsStore.myPublicKey)
        }
        function onInviteToStatusRequested() {
            root.inviteToStatusRequested()
        }
        function onConnectOrFindRequested() {
            root.connectOrFindRequested()
        }
    }
}
