import QtQuick
import QtQuick.Controls
import QtTest

import StatusQ.Core.Utils

import AppLayouts.stores as AppStores
import AppLayouts.Chat.stores as ChatStores

import mainui.sectionLoaders
import mainui

import utils

Item {
    id: root
    width: 480
    height: 800

    Component {
        id: destinationsModelComponent

        ListModel {
            readonly property var data: [
                { chatId: "0x04me", name: "Me", color: "", colorId: 0, icon: "", emoji: "", sectionId: "personal", sectionName: "Chat", chatType: 1, membersCount: 0, onlineStatus: 1, canPost: true, lastMessageTimestamp: 2000, lastOwnMessageTimestamp: 2000 },
                { chatId: "0x04alice", name: "Alice", color: "", colorId: 1, icon: "", emoji: "", sectionId: "personal", sectionName: "Chat", chatType: 1, membersCount: 0, onlineStatus: 1, canPost: true, lastMessageTimestamp: 1000, lastOwnMessageTimestamp: 1000 },
                { chatId: "channel-pets", name: "pets", color: "#887af9", colorId: 4, icon: "", emoji: "🐶", sectionId: "community-1", sectionName: "Status", chatType: 6, membersCount: 0, onlineStatus: 0, canPost: true, lastMessageTimestamp: 900, lastOwnMessageTimestamp: 900 },
                { chatId: "channel-locked", name: "announcements", color: "#887af9", colorId: 4, icon: "", emoji: "📣", sectionId: "community-1", sectionName: "Status", chatType: 6, membersCount: 0, onlineStatus: 0, canPost: false, lastMessageTimestamp: 800, lastOwnMessageTimestamp: 0 }
            ]
            Component.onCompleted: append(data)
        }
    }

    Component {
        id: threadProviderComponent

        QtObject {
            property var openChanges: []
            readonly property ListModel switcherThreadModel: ListModel {
                ListElement { chatId: "channel-pets"; threadId: "photos"; name: "Pet photos"; archived: false }
            }

            function setSharePickerOpen(open) {
                openChanges = openChanges.concat([open])
            }
        }
    }

    Component {
        id: rootStoreComponent

        AppStores.RootStore {
            property bool sectionsLoaded: true
            property var chatSearchModel: null
            property var releasedPaths: []
            property var activatedChats: []
            property var activatedThreads: []
            property var navigation: []

            function releaseShareIntakeFiles(imagePaths) {
                releasedPaths = releasedPaths.concat(imagePaths)
            }
            function setActiveSectionChat(sectionId, chatId) {
                activatedChats = activatedChats.concat([{ sectionId, chatId }])
                navigation = navigation.concat(["activate"])
            }
            function setActiveSectionThread(sectionId, chatId, threadId) {
                activatedThreads = activatedThreads.concat([{ sectionId, chatId, threadId }])
                navigation = navigation.concat(["thread"])
            }
            function setNavToMsgDetailsFlag(navigate) {
                navigation = navigation.concat([navigate ? "details" : "list"])
            }
        }
    }

    Component {
        id: rootChatStoreComponent

        ChatStores.RootStore {
            property bool sendResult: true
            property var sends: []
            property int clearCount: 0
            property var sharePaymentRequestModel: ListModel {}

            function addSharePaymentRequest(receiver, amount, tokenKey, symbol, logoUri) {
                sharePaymentRequestModel.append({ receiver, amount, tokenKey, symbol, logoUri })
            }
            function removeSharePaymentRequest(index) {
                sharePaymentRequestModel.remove(index)
            }
            function clearSharePaymentRequests() {
                clearCount++
                sharePaymentRequestModel.clear()
            }

            function sendSharedContent(destinations, text, imagePaths) {
                sends = sends.concat([{ destinations, text, imagePaths }])
                return sendResult
            }
        }
    }

    Component {
        id: popupComponent

        Popup {
            width: 100
            height: 100
        }
    }

    Component {
        id: loaderComponent

        ShareFlowLoader {
            excludedChatId: ""
            selfChatId: "0x04me"
        }
    }

    SignalSpy {
        id: openModalSpy
        target: Global
        signalName: "openPaymentRequestModalRequested"
    }

    TestCase {
        name: "ShareFlowLoader"
        when: windowShown

        property var rootStore
        property var rootChatStore
        property var loader

        function init() {
            const model = createTemporaryObject(destinationsModelComponent, root)
            rootStore = createTemporaryObject(rootStoreComponent, root, { chatSearchModel: model })
            rootChatStore = createTemporaryObject(rootChatStoreComponent, root)
            loader = createTemporaryObject(loaderComponent, root,
                                           { rootStore: rootStore, rootChatStore: rootChatStore })
        }

        function picker() {
            return findChild(loader.item, "shareFlowPicker")
        }

        function launchAndOpen(text, imagePaths) {
            loader.launch(text, imagePaths)
            tryVerify(() => !!loader.item && loader.item.opened)
            waitForRendering(picker())
        }

        function waitForUnload() {
            tryCompare(loader, "active", false)
            tryVerify(() => !loader.item)
        }

        function test_launchOpensPickerWithPayloadAndPostableDestinations() {
            verify(!loader.active)
            launchAndOpen("https://status.app", ["/cache/a.png"])
            compare(picker().text, "https://status.app")
            compare(picker().imagePaths, ["/cache/a.png"])
            // The self-chat is offered when it is present in the chat model;
            // the channel without post rights is not.
            compare(picker().model.rowCount(), 3)
            compare(ModelUtils.indexOf(picker().model, "chatId", "0x04me"), 0)
            compare(rootStore.releasedPaths, [])
        }

        function test_composerShowsInlineLinks() {
            launchAndOpen("hello", [])
            verify(picker().input.textInput.inlineLinksEnabled)
        }

        function test_selfChatTitleAcrossTabsAndSend() {
            launchAndOpen("hi", [])
            const tabs = findChild(picker(), "shareDestinationPickerTabs")
            const tabBar = findChild(picker(), "shareDestinationPickerTabBar")
            let selfRow
            for (const tab of [ShareDestinationTabBar.Tab.All, ShareDestinationTabBar.Tab.Contacts]) {
                tabBar.currentIndex = tab
                tryCompare(tabs, "currentIndex", tab)
                tryVerify(() => !tabs.contentItem.moving && Math.abs(tabBar.position - tab) < 0.01)
                const page = tabs.itemAt(tab)
                tryVerify(() => !!page.item)
                selfRow = tryVerifyRow(page.item, "0x04me", "Me (You)")
                const checkbox = findChild(selfRow, "shareDestinationCheckBox")
                verify(!!checkbox)
                compare(checkbox.Accessible.name, "Me (You)")
                tryVerifyRow(page.item, "0x04alice", "Alice")
            }
            mouseClick(selfRow)
            tryCompare(picker(), "selectedCount", 1)
            mouseClick(findChild(picker(), "statusChatInputSendButton"))
            const destinations = [{ sectionId: "personal", chatId: "0x04me" }]
            compare(rootChatStore.sends.length, 1)
            compare(rootChatStore.sends[0].destinations, destinations)
            compare(rootStore.activatedChats, destinations)
            waitForUnload()
        }

        function tryVerifyRow(page, chatId, title) {
            let row
            tryVerify(() => !!(row = findChild(page, "shareDestinationDelegate_" + chatId)))
            compare(row.title, title)
            return row
        }

        function openPopup() {
            const popup = createTemporaryObject(popupComponent, root)
            popup.open()
            tryVerify(() => popup.opened)
            return popup
        }

        function test_launchClosesOpenPopups() {
            const popup = openPopup()
            launchAndOpen("hello", [])
            tryVerify(() => !popup.visible)
            verify(loader.item.opened)
        }

        function test_relaunchClosesPopupsOverThePickerAndKeepsThePicker() {
            launchAndOpen("first", [])
            const dialog = loader.item
            const popup = openPopup()
            loader.launch("second", [])
            tryVerify(() => !popup.visible)
            compare(loader.item, dialog)
            verify(dialog.opened)
            compare(picker().text, "second")
        }

        function test_cancelReleasesCachedImagesAndUnloads() {
            launchAndOpen("hello", ["/cache/a.png", "/cache/b.png"])
            picker().cancelRequested()
            compare(rootStore.releasedPaths, ["/cache/a.png", "/cache/b.png"])
            compare(rootChatStore.sends, [])
            compare(rootStore.navigation, [])
            waitForUnload()
        }

        function test_sendOpensTheFirstDestinationChat() {
            launchAndOpen("hi", [])
            picker().sendRequested([{ sectionId: "community-1", chatId: "channel-pets" },
                                    { sectionId: "personal", chatId: "0x04alice" }], "hi", [])
            compare(rootStore.navigation, ["details", "activate"])
            compare(rootStore.activatedChats, [{ sectionId: "community-1", chatId: "channel-pets" }])
            waitForUnload()
        }

        function test_shareLoadsThreadsWhileThePickerIsOpen() {
            const provider = createTemporaryObject(threadProviderComponent, root)
            loader.appSearchModule = provider
            loader.threadsEnabled = true

            launchAndOpen("hi", [])
            compare(provider.openChanges, [true])
            tryCompare(picker().model, "count", 4)
            compare(picker().model.get(2).chatId, "channel-pets")
            compare(picker().model.get(3).threadId, "photos")
            compare(picker().model.get(3).parentChatName, "pets")

            picker().cancelRequested()
            waitForUnload()
            compare(provider.openChanges, [true, false])
        }

        function test_sendOpensTheFirstDestinationThread() {
            launchAndOpen("hi", ["/cache/a.png"])
            const destinations = [{ sectionId: "community-1", chatId: "channel-pets", threadId: "photos" },
                                  { sectionId: "community-1", chatId: "channel-pets" }]
            picker().sendRequested(destinations, "hi", ["/cache/a.png"])
            compare(rootStore.navigation, ["details", "thread"])
            compare(rootStore.activatedThreads, [destinations[0]])
            compare(rootChatStore.sends[0].destinations, destinations)
            waitForUnload()
        }

        function test_relaunchWhileOpenReplacesPayloadAndReleasesPreviousImages() {
            launchAndOpen("first", ["/cache/a.png"])
            const dialog = loader.item
            loader.launch("second", ["/cache/b.png"])
            compare(loader.item, dialog)
            verify(dialog.opened)
            compare(rootStore.releasedPaths, ["/cache/a.png"])
            compare(picker().text, "second")
            compare(picker().imagePaths, ["/cache/b.png"])
        }

        function test_sendLandsInFirstDestinationAndReleasesDetachedImages() {
            launchAndOpen("hi", ["/cache/a.png", "/cache/b.png"])
            const destinations = [{ sectionId: "community-1", chatId: "channel-pets" },
                                  { sectionId: "personal", chatId: "0x04alice" }]
            picker().sendRequested(destinations, "hi there", ["/cache/b.png"])
            compare(rootStore.activatedChats, [{ sectionId: "community-1", chatId: "channel-pets" }])
            compare(rootChatStore.sends.length, 1)
            compare(rootChatStore.sends[0].destinations, destinations)
            compare(rootChatStore.sends[0].text, "hi there")
            compare(rootChatStore.sends[0].imagePaths, ["/cache/b.png"])
            // the kept image is consumed by the send; only the detached one is released
            compare(rootStore.releasedPaths, ["/cache/a.png"])
            waitForUnload()
        }

        function test_failedSendReleasesKeptImages() {
            rootChatStore.sendResult = false
            launchAndOpen("hi", ["/cache/a.png"])
            picker().sendRequested([{ sectionId: "personal", chatId: "0x04alice" }], "hi", ["/cache/a.png"])
            compare(rootChatStore.sends.length, 1)
            compare(rootStore.releasedPaths, ["/cache/a.png"])
            waitForUnload()
        }

        function test_sendWithoutDestinationsActivatesNothing() {
            rootChatStore.sendResult = false
            launchAndOpen("hi", [])
            picker().sendRequested([], "hi", [])
            compare(rootStore.activatedChats, [])
            compare(rootStore.navigation, [])
            compare(rootStore.releasedPaths, [])
            waitForUnload()
        }

        function test_paymentRequestWiringReachesTheStore() {
            loader.paymentRequestFeatureEnabled = true
            loader.areTestNetworksEnabled = true
            launchAndOpen("hi", [])
            compare(picker().paymentRequestModel, rootChatStore.sharePaymentRequestModel)
            verify(picker().paymentRequestFeatureEnabled)
            verify(picker().areTestNetworksEnabled)
            compare(picker().formatBalance("10000000000000000", "eth-key"), "10000000000000000")
            openModalSpy.clear()
            const callback = () => {}
            picker().paymentRequestModalRequested(callback)
            compare(openModalSpy.count, 1)
            compare(openModalSpy.signalArguments[0][1], callback)
            openModalSpy.signalArguments[0][0]("0xabc", "1.5", "eth-key", "ETH", "logo")
            compare(rootChatStore.sharePaymentRequestModel.count, 1)
            compare(rootChatStore.sharePaymentRequestModel.get(0).symbol, "ETH")
            picker().paymentRequestRemoveRequested(0)
            compare(rootChatStore.sharePaymentRequestModel.count, 0)
        }

        function test_paymentRequestOnlySendReachesTheStore() {
            launchAndOpen("", [])
            rootChatStore.addSharePaymentRequest("0xabc", "1", "k", "ETH", "")
            const destinations = [{ sectionId: "personal", chatId: "0x04alice" }]
            picker().sendRequested(destinations, "", [])
            compare(rootChatStore.sends.length, 1)
            compare(rootChatStore.sends[0].text, "")
            compare(rootChatStore.sends[0].imagePaths, [])
            compare(rootStore.activatedChats, [{ sectionId: "personal", chatId: "0x04alice" }])
            waitForUnload()
        }

        function test_launchAndCancelClearPaymentRequests() {
            launchAndOpen("first", [])
            compare(rootChatStore.clearCount, 1)
            rootChatStore.addSharePaymentRequest("0xabc", "1", "k", "ETH", "")
            loader.launch("second", [])
            compare(rootChatStore.clearCount, 2)
            compare(rootChatStore.sharePaymentRequestModel.count, 0)
            rootChatStore.addSharePaymentRequest("0xabc", "1", "k", "ETH", "")
            picker().cancelRequested()
            compare(rootChatStore.clearCount, 3)
            compare(rootChatStore.sharePaymentRequestModel.count, 0)
            waitForUnload()
        }

        function test_relaunchAfterCloseRebuildsTheDialog() {
            launchAndOpen("first", [])
            const dialog = loader.item
            picker().cancelRequested()
            waitForUnload()
            launchAndOpen("second", [])
            verify(loader.item !== dialog)
            compare(picker().text, "second")
        }
    }
}
