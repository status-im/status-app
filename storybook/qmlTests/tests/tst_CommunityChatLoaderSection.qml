import QtQuick
import QtQuick.Controls as QC
import QtTest

import StatusQ
import StatusQ.Components
import StatusQ.Core
import StatusQ.Core.Theme
import StatusQ.Core.Utils as SQUtils
import StatusQ.Layout
import utils

import Models

import shared.stores as SharedStores
import shared.stores.send as SendStores

import AppLayouts.stores as AppStores
import AppLayouts.Chat.stores as ChatStores
import AppLayouts.Communities.stores as CommunitiesStores
import AppLayouts.Profile.stores as ProfileStores
import AppLayouts.Wallet.stores as WalletStores
import AppLayouts.stores.Messaging as MessagingStores

import mainui.adaptors
import mainui.sectionLoaders

// Regression tests for the chrome-inverted CommunityChatLoader driven by the
// configurable CommunitySectionMock: join-state routing (joined / token-gated
// / banned / owner-offline), private channels and their members, and section
// load cost guards.
Item {
    id: root

    readonly property ChatTextAppearance textAppearance: MessageTextAppearance { theme: root.Theme }
    readonly property ChatTextAppearance previewAppearance: ReplyTextAppearance { theme: root.Theme }
    readonly property MessageHeaderServices messageHeaderServices: StatusMessageHeaderServices { theme: root.Theme }

    width: 1000
    height: 700

    // AppMain's wiring: the loader is active while it keeps its UI
    property bool wired: false
    property bool mainReady: true

    CommunitySectionMock { id: mock }
    SignalSpy { id: menuSpy; target: Global; signalName: "communityMenuRequested" }

    AppStores.RootStore { id: appRootStoreMock }
    AppStores.ContactsStore { id: contactsStoreMock }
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
    CommunitiesStores.CommunitiesStore { id: communitiesStoreMock }
    MessagingStores.MessagingRootStore { id: messagingRootStoreMock }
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
        anchors.fill: parent
        active: false

        sourceComponent: CommunityChatLoader {
            textAppearance: root.textAppearance
            previewAppearance: root.previewAppearance
            messageHeaderServices: root.messageHeaderServices
            active: root.wired ? root.mainReady && keepLoaded : true

            userUID: "0xdeadbeef"
            sectionName: "community_%1".arg(sectionId)

            rootStore: appRootStoreMock
            contactsStore: contactsStoreMock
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
            communitiesStore: communitiesStoreMock
            messagingRootStore: messagingRootStoreMock
            createChatPropertiesStore: createChatPropertiesStoreMock
            contactsAdaptor: contactsAdaptorMock
            popupHandler: null
            sectionId: mock.communityId
            sectionItemModel: mock.sectionItemModel
            createChatViewOpened: false
            isPortraitMode: false
        }
    }

    TestCase {
        name: "CommunityChatLoaderSection"
        when: windowShown

        function init() {
            // a store call the stub lacks
            failOnWarning(/is not a function/)
            // a MentionResolver writing its cache from inside a binding
            failOnWarning(/Binding loop detected for property "mentionsMap"/)

            // baseline config: joined member of a token-gated community with
            // categories, one private channel per category and permissions
            mock.joined = true
            mock.memberRole = Constants.memberRole.none
            mock.amIBanned = false
            mock.requestToJoinState = Constants.RequestToJoinState.None
            mock.requiresTokenPermissionToJoin = true
            mock.isWaitingOnNewCommunityOwnerToConfirmRequestToRejoin = false
            mock.membersCount = 50
            mock.categoriesCount = 2
            mock.channelsPerCategory = 5
            mock.uncategorizedChannelsCount = 2
            mock.privateChannelsPerCategory = 1
            mock.privateChannelMembersCount = 10
            mock.messagesPerChannel = 150
            mock.canViewPrivateChannels = true
            mock.canPostInPrivateChannels = true
            mock.chatsLoaded = true
            mock.sectionModule.viewState.shownPanel = 0
            mock.install()
        }

        function cleanup() {
            harness.active = false
            root.wired = false
            root.mainReady = true
            mock.uninstall()
            contactsStoreMock.myPublicKey = "0xdeadbeef"
            appRootStoreMock.navToMsgDetails = false
            root.height = 700
        }

        // walks `data` so non-visual children (popups, tooltips) are found too, plus the
        // children of non-visual objects and what a Loader loaded outside the item tree
        function findAllInDataByTypePrefix(obj, prefix, out) {
            if (!obj)
                return out
            if (obj.toString().indexOf(prefix) === 0)
                out.push(obj)
            const list = obj.data ?? obj.children ?? []
            for (let i = 0; i < list.length; ++i)
                findAllInDataByTypePrefix(list[i], prefix, out)
            if (obj instanceof Loader && obj.item && obj.item.parent !== obj)
                findAllInDataByTypePrefix(obj.item, prefix, out)
            return out
        }

        function findChildByTypePrefix(item, prefix) {
            if (!item)
                return null
            if (item.toString().indexOf(prefix) === 0)
                return item
            const list = item.children
            for (let i = 0; i < list.length; ++i) {
                const found = findChildByTypePrefix(list[i], prefix)
                if (found)
                    return found
            }
            return null
        }

        function loadSection() {
            harness.active = true
            const loader = harness.item
            verify(!!loader)
            tryVerify(() => loader.status === Loader.Ready, 10000)
            return loader
        }

        function test_communityHeaderMenu_data() {
            return [
                { tag: "loading", loaded: false },
                { tag: "loaded", loaded: true }
            ]
        }

        function test_communityHeaderMenu(data) {
            mock.chatsLoaded = data.loaded
            const loader = loadSection()
            const panel = data.loaded ? loader.item.leftPanel : findChild(loader, "leftPanelSkeleton")
            const chrome = findChild(loader, "sectionChrome")
            tryVerify(() => chrome.leftPanel === panel, 10000)
            waitForRendering(panel)
            const button = findChild(panel, "communityMenuButton")
            verify(!!button)
            compare(button.icon.name, "more-v")
            const search = findChild(panel, "searchButton")
            verify(button.x > search.x)
            menuSpy.clear()
            mouseClick(button)
            compare(menuSpy.count, 1)
            compare(menuSpy.signalArguments[0][0], loader.sectionItemModel)
            compare(menuSpy.signalArguments[0][1], button)
            mouseClick(search)
            verify(search.checked)
        }

        // Joined member: skeleton chrome first, then the real paneled chat
        // view with the categorized channels list.
        function test_joinedCommunityLoadsRealSectionAfterSkeleton() {
            harness.active = true
            const loader = harness.item
            verify(!!loader)

            // while incubating, the loader-owned chrome shows the skeleton
            const skeleton = findChildByTypePrefix(loader, "CommunityChannelsSkeleton")
            verify(!!skeleton)
            verify(skeleton.visible)

            tryVerify(() => loader.status === Loader.Ready, 10000)
            verify(!loader.item.ownsFullPage,
                   "a joined member must get the paneled chat view")
            tryVerify(() => loader.item.leftPanel !== null, 10000)

            const chatList = findChild(loader, "chatListItems")
            verify(!!chatList)
            // category headers and channels are both rows of the list
            const rows = mock.uncategorizedChannelsCount + mock.categoriesCount
                       + mock.categoriesCount * mock.channelsPerCategory
            tryCompare(chatList, "count", rows)
        }

        // The model build is intentionally deferred until section navigation
        // settles. Its real QML panels may finish incubating first, but must
        // remain behind the loader-owned skeleton instead of exposing
        // ChatColumnView's EmptyChatPanel for that interval.
        function test_skeletonWaitsForDeferredCommunityModel() {
            mock.chatsLoaded = false
            harness.active = true
            const loader = harness.item
            verify(!!loader)

            tryVerify(() => loader.status === Loader.Ready, 10000)
            const chrome = findChild(loader, "sectionChrome")
            const skeleton = findChild(loader, "centerPanelSkeleton")
            verify(!!chrome)
            verify(!!skeleton)
            tryVerify(() => loader.item.centerPanelReady, 10000,
                      "the QML center panel should finish while data remains deferred")
            verify(chrome.centerPanel === skeleton,
                   "the center skeleton must cover the deferred model build")

            mock.chatsLoaded = true
            tryVerify(() => chrome.centerPanel === loader.item.centerPanel, 10000,
                      "the real center panel should replace the skeleton once data is ready")
        }

        // The channels column and the message view incubate off the critical
        // path, so the loader-owned chrome keeps painting its skeletons while
        // they build and each slot swaps on its own panel's readiness. Both
        // panels finish within a single incubation slice here — virtualized
        // lists and the latched message model are that cheap — so what is
        // pinned is the contract, not a timing window.
        function test_panelsIncubateAsynchronously() {
            mock.categoriesCount = 10
            mock.channelsPerCategory = 20
            mock.messagesPerChannel = 2000
            mock.install()

            harness.active = true
            const loader = harness.item
            verify(!!loader)
            verify(findChildByTypePrefix(loader, "CommunityChannelsSkeleton").visible)

            tryVerify(() => loader.status === Loader.Ready, 10000)
            const view = loader.item
            verify(view.leftPanel.asynchronous,
                   "the channels column must incubate asynchronously")
            verify(view.centerPanel.asynchronous,
                   "the message view must incubate asynchronously")

            tryVerify(() => view.headerReady && view.leftPanelReady
                            && view.centerPanelReady, 60000,
                      "every panel must finish incubating")
            tryVerify(() => !findChildByTypePrefix(loader, "CommunityChannelsSkeleton"),
                      10000, "no slot may keep its skeleton once its panel is ready")
        }

        function test_memberChannelsListVirtualized() {
            mock.categoriesCount = 10
            mock.channelsPerCategory = 20
            mock.install()

            const loader = loadSection()
            const lv = findChild(loader, "chatListItems")
            verify(!!lv)
            const rows = mock.uncategorizedChannelsCount + mock.categoriesCount
                       + mock.categoriesCount * mock.channelsPerCategory
            tryCompare(lv, "count", rows)
            waitForRendering(lv)

            tryVerify(() => lv.contentItem.children.length > 0, 10000,
                      "some channel rows must be built")
            const created = lv.contentItem.children.length
            verify(created < 60,
                   "member channels list must be virtualized, got " + created
                   + " of " + lv.count)
        }

        // Admins get the same virtualized list — reordering works within the
        // viewport, so the whole list no longer needs to be expanded for DnD.
        function test_adminChannelsListVirtualized() {
            mock.memberRole = Constants.memberRole.owner
            mock.categoriesCount = 10
            mock.channelsPerCategory = 20
            mock.install()

            const loader = loadSection()
            const lv = findChild(loader, "chatListItems")
            verify(!!lv)
            const rows = mock.uncategorizedChannelsCount + mock.categoriesCount
                       + mock.categoriesCount * mock.channelsPerCategory
            tryCompare(lv, "count", rows)
            waitForRendering(lv)

            tryVerify(() => lv.contentItem.children.length > 0, 10000,
                      "some channel rows must be built")
            const created = lv.contentItem.children.length
            verify(created < 60,
                   "admin channels list must be virtualized, got " + created
                   + " of " + lv.count)
        }
        // The rows the view has actually laid out, in model order. Walking
        // contentItem.children instead would also pick up delegates the view
        // is still incubating for its cache buffer: those are already
        // parented, visible and sized, but not yet positioned, so they sit at
        // y 0 on top of the real first row. itemAtIndex only ever returns
        // placed delegates.
        function placedRows(lv) {
            const out = []
            for (let i = 0; i < lv.count; ++i) {
                const row = lv.itemAtIndex(i)
                if (row)
                    out.push(row)
            }
            return out
        }

        function placedChatRows(lv) {
            return placedRows(lv).filter(row => !row.isCategory)
        }

        function clickableChatRow(lv) {
            return placedChatRows(lv).find(row => row.chatId !== mock.activeChatId) ?? null
        }

        function test_clickSelectsChannel() {
            const loader = loadSection()
            const lv = findChild(loader, "chatListItems")
            verify(!!lv)
            tryVerify(() => lv.count > 0, 10000)
            waitForRendering(lv)

            const row = clickableChatRow(lv)
            verify(!!row, "a non-active channel row must exist")
            const clickedId = row.chatId
            mouseClick(row)
            tryVerify(() => mock.activeChatId === clickedId, 5000,
                      "clicking a channel must select it, active: " + mock.activeChatId)
        }

        function test_membershipRequestsAskedWhileLoadingOpenOnceLoaded() {
            mock.memberRole = Constants.memberRole.owner
            mock.install()

            harness.active = true
            const loader = harness.item
            verify(!!loader)
            verify(loader.status !== Loader.Ready, "the section must still be loading")
            appRootStoreMock.communityMembershipRequestsRequested(mock.communityId)

            tryVerify(() => loader.status === Loader.Ready, 10000)
            tryCompare(loader.item, "currentIndex", 1)
        }

        function test_membershipRequestsOfAnotherCommunityAreIgnored() {
            mock.memberRole = Constants.memberRole.owner
            mock.install()

            harness.active = true
            const loader = harness.item
            verify(!!loader)
            appRootStoreMock.communityMembershipRequestsRequested("0xanother")

            tryVerify(() => loader.status === Loader.Ready, 10000)
            compare(loader.item.currentIndex, 0)
        }

        function test_navigationRequestWaitsUntilTheSectionIsCurrent() {
            const loader = loadSection()

            appRootStoreMock.setNavToMsgDetailsFlag(true)
            wait(50)
            verify(appRootStoreMock.navToMsgDetails)
            verify(!loader.item.navToMsgDetails)

            loader.sectionCurrent = true
            tryCompare(appRootStoreMock, "navToMsgDetails", false)
        }

        function test_clickSelectsChannelAsAdmin() {
            mock.memberRole = Constants.memberRole.owner
            mock.install()

            const loader = loadSection()
            const lv = findChild(loader, "chatListItems")
            verify(!!lv)
            tryVerify(() => lv.count > 0, 10000)
            waitForRendering(lv)

            const row = clickableChatRow(lv)
            verify(!!row, "a non-active channel row must exist")
            const clickedId = row.chatId
            mouseClick(row)
            tryVerify(() => mock.activeChatId === clickedId, 5000,
                      "clicking a channel must select it, active: " + mock.activeChatId)
        }

        function test_clickTogglesCategory() {
            const loader = loadSection()
            const lv = findChild(loader, "chatListItems")
            verify(!!lv)
            tryVerify(() => lv.count > 0, 10000)
            waitForRendering(lv)

            const categoryRow = placedRows(lv).find(row => row.isCategory)
            verify(!!categoryRow, "a category row must exist")
            // every row hosts both item types; only category rows show theirs
            const category = categoryRow.item
            verify(!!category)
            verify(category.opened)
            mouseClick(categoryRow)
            tryVerify(() => !category.opened, 5000,
                      "clicking a category must collapse it")
        }

        // Rows keep materializing while the panels incubate asynchronously;
        // a drag choreographed against rows that then shift mid-gesture never
        // crosses its reorder threshold. Settle = row count and the top row's
        // scene position unchanged between two consecutive polls.
        // The drag's synthesized mouse-move pacing collapses while the other
        // panels are still incubating (event-loop starvation coalesces the
        // moves); wait for every panel to be real before starting a gesture.
        function waitForSectionReady(loader) {
            tryVerify(() => !!loader.item
                          && loader.item.headerReady
                          && loader.item.leftPanelReady
                          && loader.item.centerPanelReady
                          && loader.item.rightPanelReady, 60000,
                      "all panels must be ready before gesture tests")
            // panels flip visible on Ready — a full render pass must deliver
            // their geometry and pointer state before gestures are synthesized
            waitForRendering(loader.item)
        }

        function waitForStableRows(lv) {
            let prevCount = -1
            let prevY = -1e9
            tryVerify(() => {
                const rows = placedChatRows(lv)
                if (rows.length < 2) {
                    prevCount = -1
                    return false
                }
                const y = rows[0].mapToItem(null, 0, 0).y
                const stable = rows.length === prevCount && y === prevY
                prevCount = rows.length
                prevY = y
                return stable
            }, 10000, "chat rows must settle before dragging")
        }

        // Drags `row` vertically by `dy` in the STATIC list's coordinates
        // (the dragged row moves — item-relative coordinates would chase it).
        function dragRowVertically(lv, row, dy) {
            const start = row.mapToItem(lv, row.width / 2, row.height / 2)
            mousePress(lv, start.x, start.y)
            for (let step = 1; step <= 8; ++step)
                mouseMove(lv, start.x, start.y + (dy * step) / 8, 20)
            // a frame between the last move and the release lets the drop
            // target process the final position before the drop lands
            waitForRendering(lv)
            mouseRelease(lv, start.x, start.y + dy)
            waitForRendering(lv)
        }

        function test_adminDragReordersToAdjacentRow() {
            mock.memberRole = Constants.memberRole.owner
            // gesture test: the message payload is irrelevant and its
            // incubation churn under the drag destabilizes the synthesized
            // mouse sequence
            mock.messagesPerChannel = 1
            mock.install()
            mock.sectionModule.lastReorder = null

            const loader = loadSection()
            const lv = findChild(loader, "chatListItems")
            verify(!!lv)
            tryVerify(() => lv.count > 0, 10000)
            waitForRendering(lv)
            waitForSectionReady(loader)
            waitForStableRows(lv)

            const rows = placedChatRows(lv)
            verify(rows.length >= 2)
            const first = rows[0]
            const second = rows[1]
            const firstId = first.chatId
            const rowH = first.height
            // read before the gesture: the mock renumbers positions when it
            // applies the reorder
            const targetPosition = second.position

            // press on the first row and drag to the middle of the second row
            dragRowVertically(lv, first, rowH * 1.2)

            tryVerify(() => !!mock.sectionModule.lastReorder, 3000,
                      "drag one row down must trigger a reorder")
            compare(mock.sectionModule.lastReorder.chatId, firstId)
            compare(mock.sectionModule.lastReorder.to, targetPosition,
                    "reorder target must be the adjacent row's position")
        }

        function test_adminDragReordersUpward() {
            mock.memberRole = Constants.memberRole.owner
            // gesture test: the message payload is irrelevant and its
            // incubation churn under the drag destabilizes the synthesized
            // mouse sequence
            mock.messagesPerChannel = 1
            // overflow the viewport: the list only tries to steal drags for
            // flicking when it has somewhere to scroll
            mock.categoriesCount = 4
            mock.channelsPerCategory = 6
            mock.install()
            mock.sectionModule.lastReorder = null

            const loader = loadSection()
            const lv = findChild(loader, "chatListItems")
            verify(!!lv)
            tryVerify(() => lv.count > 0, 10000)
            waitForRendering(lv)
            waitForSectionReady(loader)
            waitForStableRows(lv)

            const rows = placedChatRows(lv)
            verify(rows.length >= 2)
            const first = rows[0]
            const second = rows[1]
            const secondId = second.chatId
            const rowH = second.height
            // read before the gesture: the mock renumbers positions when it
            // applies the reorder
            const targetPosition = first.position

            dragRowVertically(lv, second, -rowH * 1.2)

            tryVerify(() => !!mock.sectionModule.lastReorder, 3000,
                      "drag one row up must trigger a reorder")
            compare(mock.sectionModule.lastReorder.chatId, secondId)
            compare(mock.sectionModule.lastReorder.to, targetPosition,
                    "reorder target must be the adjacent row's position")
        }

        // The admin banners live below the channels as the list footer, so
        // they scroll with the content instead of an outer ScrollView.
        function test_adminSeesBannersAsListFooter() {
            mock.memberRole = Constants.memberRole.owner
            mock.install()

            const loader = loadSection()
            tryVerify(() => !!findChild(loader, "chatListItems"), 10000,
                      "the channels panel must instantiate the list")
            const lv = findChild(loader, "chatListItems")
            tryVerify(() => lv.count > 0, 10000)
            tryVerify(() => !!lv.footerItem, 5000,
                      "admin list must instantiate the banner footer")
            lv.positionViewAtEnd()
            waitForRendering(lv)
            tryVerify(() => !!findChildByTypePrefix(lv.footerItem, "WelcomeBannerPanel")?.visible,
                      5000, "the footer must show the welcome banner")
        }

        function test_memberHasNoBannerFooter() {
            const loader = loadSection()
            const lv = findChild(loader, "chatListItems")
            verify(!!lv)
            tryVerify(() => lv.count > 0, 10000)
            verify(!lv.footerItem, "members must not get the admin banner footer")
        }

        function categoryRow(loader) {
            const lv = findChild(loader, "chatListItems")
            verify(!!lv)
            tryVerify(() => lv.count > 0, 10000)
            waitForRendering(lv)
            const row = placedRows(lv).find(r => r.isCategory)
            verify(!!row, "a category row must exist")
            verify(!!row.item)
            row.item.highlighted = true
            return row
        }

        function chatList(loader) {
            const list = findChild(loader, "statusChatListAndCategoriesChatList")
            verify(!!list, "the community chat list must be built")
            return list
        }

        function verifyCategoryAdminActions(loader, admin) {
            const menu = chatList(loader).categoryPopupMenu.createObject(loader)
            verify(!!menu)
            const editItem = findChild(menu, "editCategoryMenuItem")
            const deleteItem = findChild(menu, "deleteCategoryMenuItem")
            verify(!!editItem)
            verify(!!deleteItem)
            compare(editItem.enabled, admin)
            compare(deleteItem.enabled, admin)
            compare(menu.opened, false)
            menu.destroy()
        }

        function verifyChannelListAdminActions(loader, admin) {
            const lv = findChild(loader, "chatListItems")
            const channel = placedRows(lv).find(row => !row.isCategory)
            verify(!!channel, "a channel row must exist")
            const menu = chatList(loader).popupMenu.createObject(loader)
            verify(!!menu)
            menu.openHandler(channel.chatId)
            compare(menu.isCommunityChat, true)
            compare(menu.amIChatAdmin, admin)
            compare(findChild(menu, "editChannelMenuItem").enabled, admin)
            compare(findChild(menu, "deleteOrLeaveMenuItem").enabled, admin)
            compare(menu.opened, false)
            menu.destroy()
        }

        function test_memberCannotCreateChannelsOrCategories() {
            const loader = loadSection()
            tryVerify(() => loader.item.leftPanel !== null, 10000)

            verify(!findChild(loader, "createChannelOrCategoryBtn"),
                   "a member must not get Create channel or category")

            const row = categoryRow(loader)
            const addButton = findChild(row.item, "categoryItemButtonAdd")
            const moreButton = findChild(row.item, "categoryItemButtonMore")
            verify(!!addButton)
            verify(!!moreButton)
            compare(addButton.visible, false)
            tryCompare(moreButton, "visible", true)

            compare(chatList(loader).showCategoryActionButtons, false)
            mouseClick(row, row.width / 2, row.height / 2, Qt.RightButton)
            tryVerify(() => !!findChild(loader, "editCategoryMenuItem"), 2000,
                      "member right-click must open the category menu")
            const editFromClick = findChild(loader, "editCategoryMenuItem")
            const deleteFromClick = findChild(loader, "deleteCategoryMenuItem")
            compare(editFromClick.enabled, false)
            compare(deleteFromClick.enabled, false)
            verifyCategoryAdminActions(loader, false)
            verifyChannelListAdminActions(loader, false)
        }

        function test_ownerSeesChannelAndCategoryActions() {
            mock.memberRole = Constants.memberRole.owner
            mock.install()

            const loader = loadSection()
            tryVerify(() => loader.item.leftPanel !== null, 10000)

            const createButton = findChild(loader, "createChannelOrCategoryBtn")
            verify(!!createButton, "an owner must get Create channel or category")
            tryCompare(createButton, "visible", true)

            const row = categoryRow(loader)
            const addButton = findChild(row.item, "categoryItemButtonAdd")
            const moreButton = findChild(row.item, "categoryItemButtonMore")
            verify(!!addButton)
            verify(!!moreButton)
            tryCompare(addButton, "visible", true)
            tryCompare(moreButton, "visible", true)

            compare(chatList(loader).showCategoryActionButtons, true)
            verifyCategoryAdminActions(loader, true)
            verifyChannelListAdminActions(loader, true)
        }
        function test_sectionLoadCostBoundedWithScale() {
            function measureSectionLoad() {
                mock.install()
                harness.active = true
                const loader = harness.item
                tryVerify(() => loader.status === Loader.Ready, 10000)
                tryVerify(() => !!findChild(loader, "chatListItems"), 10000)
                waitForRendering(loader)
                const lv = findChild(loader, "chatListItems")
                const result = { rows: lv.contentItem.children.length }
                harness.active = false
                return result
            }

            measureSectionLoad() // warmup: first load pays QML compilation

            mock.membersCount = 2000
            mock.categoriesCount = 10
            mock.channelsPerCategory = 20
            mock.privateChannelsPerCategory = 4
            mock.messagesPerChannel = 2000
            const large = measureSectionLoad()

            verify(large.rows < 60,
                   "only viewport+cache channel rows may be built, got " + large.rows)
        }

        // Somebody outside the loaded roster: the channel's member list cannot
        // name them, as when the roster is not held.
        readonly property string strangerKey: "0x04" + "f".repeat(128)

        function chatInput(loader) {
            const input = findChildByTypePrefix(loader, "StatusChatInput")
            verify(!!input)
            return input
        }

        function inputMentionNames(input) {
            return SQUtils.ModelUtils.modelToFlatArray(input.textInput.mentionsModel, "name")
        }

        // The input takes the active chat's state a turn after the section is
        // ready, and what is typed before that belongs to no chat: a draft to
        // recognise the chat's state by, waited for and then cleared.
        function loadSectionWithInput() {
            mock.d.contentModuleFor(mock.activeChatId).inputAreaModule.preservedProperties.text = "loaded"
            const loader = loadSection()
            const input = chatInput(loader)
            tryCompare(input.textInput, "text", "loaded")
            input.textInput.clear()
            return loader
        }

        // as the message's edit menu does
        function startEdit(loader, messageId) {
            const messagesView = findChildByTypePrefix(loader, "ChatMessagesView")
            verify(!!messagesView)
            messagesView.editModeChanged(true, messageId)
        }

        function test_editShowsMentionNamesWithoutTheRoster() {
            const loader = loadSectionWithInput()
            const contentModule = mock.d.contentModuleFor(mock.activeChatId)
            const messages = contentModule.messagesModel
            const own = SQUtils.ModelUtils.get(messages, 1)
            verify(own.amISender)
            messages.setProperty(1, "unparsedText", "hi @" + strangerKey)
            messages.setProperty(1, "mentionedNames", JSON.stringify({ [strangerKey]: "Xena" }))

            startEdit(loader, own.id)

            const input = chatInput(loader)
            compare(inputMentionNames(input), ["@Xena"])
            // the deferred jump to the edited message runs before the teardown
            tryCompare(contentModule.messagesModule, "jumpedToMessageId", own.id)
        }

        function test_restoredDraftKeepsItsMentionNames() {
            const loader = loadSectionWithInput()
            const input = chatInput(loader)
            const draftChatId = mock.activeChatId
            // as picked from the suggestions: the pill's name carries the "@"
            input.textInput.insertMention(0, "@Xena", strangerKey)
            compare(inputMentionNames(input), ["@Xena"])

            mock.setActiveChat("channel-u-1")
            tryVerify(() => inputMentionNames(input).length === 0)
            mock.setActiveChat(draftChatId)
            tryVerify(() => inputMentionNames(input).length === 1)
            compare(inputMentionNames(input), ["@Xena"])
        }

        // the input's own mention names; the message list holds names of its own
        function inputMentionNamesBuilt(columnView) {
            const all = findAllInDataByTypePrefix(columnView, "MentionNamesAdaptor", [])
            const list = findAllInDataByTypePrefix(columnView, "ChatMessagesView", [])
                .reduce((out, view) => findAllInDataByTypePrefix(view, "MentionNamesAdaptor", out), [])
            return all.length - list.length
        }

        // leaves the chat and comes back with a plain draft, so both restores have run
        function revisitWithPlainDraft(input) {
            const draftChatId = mock.activeChatId
            input.textInput.insert(0, "hello")
            mock.setActiveChat("channel-u-1")
            tryCompare(input.textInput, "text", "")
            mock.setActiveChat(draftChatId)
            tryCompare(input.textInput, "text", "hello")
        }

        // the sticker pack popup reads the network state through the section's chat store
        function test_stickerPackPopupGetsTheNetworkStore() {
            failOnWarning(/TypeError/)
            const loader = loadSectionWithInput()
            const columnView = findChildByTypePrefix(loader, "ChatColumnView")
            verify(!!columnView)

            let request = null
            const capture = (component, params) => request = { component, params }
            Global.openPopupRequested.connect(capture)
            columnView.openStickerPackPopup("pack-1")
            Global.openPopupRequested.disconnect(capture)
            verify(!!request)

            const popup = createTemporaryObject(request.component, root, request.params)
            verify(!!popup)
            compare(popup.store.networkConnectionStore, networkConnectionStoreMock)
        }

        // the input's own mention names cover a contacts-wide model: built on the first edit
        function test_inputMentionNamesBuiltOnFirstUse() {
            const loader = loadSectionWithInput()
            const columnView = findChildByTypePrefix(loader, "ChatColumnView")
            const input = chatInput(loader)
            revisitWithPlainDraft(input)
            input.textInput.clear()
            compare(inputMentionNamesBuilt(columnView), 0)

            const contentModule = mock.d.contentModuleFor(mock.activeChatId)
            const own = SQUtils.ModelUtils.get(contentModule.messagesModel, 1)
            contentModule.messagesModel.setProperty(1, "unparsedText", "hi @" + strangerKey)
            startEdit(loader, own.id)
            compare(inputMentionNamesBuilt(columnView), 1)
            tryCompare(contentModule.messagesModule, "jumpedToMessageId", own.id)
        }

        function test_restoringDraftWithoutMentionsBuildsNoMentionNames() {
            const loader = loadSectionWithInput()
            const columnView = findChildByTypePrefix(loader, "ChatColumnView")
            revisitWithPlainDraft(chatInput(loader))
            compare(inputMentionNamesBuilt(columnView), 0)
        }

        // leaves the draft's chat and comes back, so its draft is restored
        function revisitChat(input) {
            const draftChatId = mock.activeChatId
            mock.setActiveChat("channel-u-1")
            tryVerify(() => inputMentionNames(input).length === 0)
            mock.setActiveChat(draftChatId)
            tryVerify(() => inputMentionNames(input).length === 1)
        }

        function test_restoredDraftNamesSelfWithTheCurrentName() {
            contactsStoreMock.myPublicKey = strangerKey
            const loader = loadSectionWithInput()
            const chatRootStore = findChildByTypePrefix(loader, "ChatColumnView").rootStore
            chatRootStore.name = "Old Me"
            const input = chatInput(loader)
            input.textInput.insertMention(0, "@Old Me", strangerKey)

            chatRootStore.name = "New Me"
            revisitChat(input)
            compare(inputMentionNames(input), ["@New Me"])
        }

        function test_restoredDraftNamesAKeyThatBecameNameable() {
            const loader = loadSectionWithInput()
            const input = chatInput(loader)
            // nobody could name them when the draft was written
            input.textInput.insertMention(0, "@" + strangerKey, strangerKey)

            findChildByTypePrefix(loader, "ChatColumnView").rootStore.contactsModel = namedStranger
            revisitChat(input)
            compare(inputMentionNames(input), ["@Xena"])
        }

        // as the section is dropped: the UI goes, chrome and all
        function dropAndRestore(loader) {
            loader.active = false
            loader.chromeNeeded = false
            tryVerify(() => !loader.item)

            loader.chromeNeeded = true
            loader.active = true
            tryVerify(() => loader.status === Loader.Ready, 10000)
        }

        Component {
            id: releasedSpyComp
            SignalSpy { signalName: "uiReleased" }
        }

        function test_aDropReleasesTheUiOnce() {
            const loader = loadSection()
            const spy = createTemporaryObject(releasedSpyComp, root, { target: loader })

            dropAndRestore(loader)

            compare(spy.count, 1)
        }

        function test_nothingButADropReleasesTheUi() {
            const loader = loadSection()
            const spy = createTemporaryObject(releasedSpyComp, root, { target: loader })

            loader.sectionCurrent = true
            loader.sectionCurrent = false
            loader.chromeNeeded = false
            loader.chromeNeeded = true
            mock.setActiveChat("channel-u-1")

            compare(spy.count, 0)
        }

        // ---- when the UI is dropped (AppMain's wiring) ---------------------

        function wiredLoader(props) {
            root.wired = true
            harness.active = true
            const loader = harness.item
            verify(!!loader)
            for (const name in props ?? {})
                loader[name] = props[name]
            return loader
        }

        function showSection(loader) {
            loader.sectionCurrent = true
            tryVerify(() => loader.status === Loader.Ready, 10000)
        }

        function test_aLeftCommunityDropsAfterTheDelay() {
            const loader = wiredLoader({ dropWhenNotShown: true, dropDelay: 50 })
            showSection(loader)

            loader.sectionCurrent = false

            tryVerify(() => !loader.item)
            verify(!loader.active)
        }

        function test_theCurrentCommunityStaysInTheBackground() {
            const loader = wiredLoader({ dropWhenNotShown: true, dropDelay: 50 })
            showSection(loader)

            loader.appInFront = false

            verify(!findChild(loader, "dropPolicy").dropPending)
            verify(loader.keepLoaded)
        }

        function test_goingToTheBackgroundDropsACommunityTheUserLeft() {
            const loader = wiredLoader({ dropWhenNotShown: true, dropDelay: 60000 })
            showSection(loader)
            loader.sectionCurrent = false

            loader.appInFront = false

            tryVerify(() => !loader.item)
        }

        // pressure handled on the way back, before the app is in front
        function test_memoryPressureInTheBackgroundKeepsTheCurrentCommunity() {
            const loader = wiredLoader({ dropWhenNotShown: true })
            showSection(loader)
            loader.appInFront = false

            loader.memoryPressure(true)

            verify(loader.keepLoaded)
            verify(!!loader.item)
        }

        function test_aBackgroundTrimDropsOnlyACommunityTheUserLeft() {
            const loader = wiredLoader({ dropWhenNotShown: true })
            showSection(loader)
            loader.appInFront = false

            loader.memoryPressure(false)
            verify(loader.keepLoaded)

            loader.sectionCurrent = false
            loader.memoryPressure(false)
            tryVerify(() => !loader.item)
        }

        function test_desktopKeepsTheUiOfAVisitedCommunity() {
            const loader = wiredLoader({ dropWhenNotShown: false, dropDelay: 50 })
            showSection(loader)

            loader.sectionCurrent = false
            loader.memoryPressure(true)

            verify(loader.keepLoaded)
            verify(!!loader.item)
        }

        // left while it still incubates: the visit counts from the start
        function test_desktopKeepsACommunityLeftWhileItLoads() {
            const loader = wiredLoader({ dropWhenNotShown: false })

            loader.sectionCurrent = true
            verify(loader.status === Loader.Loading)
            loader.sectionCurrent = false

            verify(loader.active)
            tryVerify(() => loader.status === Loader.Ready, 10000)
        }

        // a drop mid-incubation frees what was built
        function test_aDropWhileLoadingReleasesTheUi() {
            const loader = wiredLoader({ dropWhenNotShown: true, dropDelay: 0 })
            const spy = createTemporaryObject(releasedSpyComp, root, { target: loader })

            loader.sectionCurrent = true
            verify(loader.status === Loader.Loading)
            loader.sectionCurrent = false

            tryVerify(() => !loader.active)
            compare(spy.count, 1)
        }

        // unsaved settings edits live only in the UI
        function test_theSettingsViewHoldsTheCommunity() {
            const loader = wiredLoader({ dropWhenNotShown: true, dropDelay: 50 })
            showSection(loader)
            Global.switchToCommunitySettings(loader.sectionId)
            compare(loader.item.currentIndex, 1)

            loader.sectionCurrent = false
            loader.appInFront = false

            verify(loader.keepLoaded)
            verify(!!loader.item)
        }

        function test_aCommunityLeftBeforeTheAppIsReadyIsNotLoaded() {
            root.mainReady = false
            const loader = wiredLoader({ dropWhenNotShown: false })

            loader.sectionCurrent = true
            loader.sectionCurrent = false
            root.mainReady = true

            verify(!loader.active)
        }

        function test_theDraftSurvivesADrop() {
            const loader = loadSectionWithInput()
            const preserved = mock.d.contentModuleFor(mock.activeChatId).inputAreaModule.preservedProperties
            chatInput(loader).textInput.insert(0, "draft")
            preserved.replyMessageId = "reply-1"

            dropAndRestore(loader)

            compare(preserved.text, "draft")
            compare(preserved.replyMessageId, "reply-1")
            tryCompare(chatInput(loader).textInput, "text", "draft")
        }

        function test_theShownPanelSurvivesADrop() {
            const loader = loadSection()
            const chrome = findChild(loader, "sectionChrome")
            verify(!!chrome)
            chrome.setCurrentIndex(StatusSectionLayout.CentralPanel)
            compare(mock.sectionModule.viewState.shownPanel, StatusSectionLayout.CentralPanel)

            dropAndRestore(loader)

            const rebuilt = findChild(loader, "sectionChrome")
            verify(!!rebuilt)
            verify(rebuilt !== chrome, "built again")
            compare(rebuilt.currentIndex, StatusSectionLayout.CentralPanel)
        }

        // chosen while the chrome stood before the section loaded
        function test_aPanelChosenBeforeTheSectionLoadsIsKept() {
            root.mainReady = false
            const loader = wiredLoader({ dropWhenNotShown: false })
            loader.sectionCurrent = true
            const chrome = findChild(loader, "sectionChrome")
            verify(!!chrome)

            chrome.setCurrentIndex(StatusSectionLayout.CentralPanel)
            root.mainReady = true
            tryVerify(() => loader.status === Loader.Ready, 10000)

            compare(chrome.currentIndex, StatusSectionLayout.CentralPanel)
            compare(mock.sectionModule.viewState.shownPanel, StatusSectionLayout.CentralPanel)
        }

        // the thread or members page is no panel to come back to
        function test_theRightPanelComesBackAsTheChat() {
            const loader = loadSection()
            findChild(loader, "sectionChrome").setCurrentIndex(StatusSectionLayout.RightPanel)

            compare(mock.sectionModule.viewState.shownPanel, StatusSectionLayout.CentralPanel)
        }

        ListModel {
            id: namedStranger

            ListElement {
                pubKey: "0x04ffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffff"
                preferredDisplayName: "Xena"
                usesDefaultName: false
                isContact: true
            }
        }
    }
}
