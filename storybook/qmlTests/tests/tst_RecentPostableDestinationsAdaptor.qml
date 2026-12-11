import QtQuick
import QtTest

import StatusQ.Core.Utils

import mainui.adaptors

Item {
    id: root

    Component {
        id: testComponent

        RecentPostableDestinationsAdaptor {}
    }

    Component {
        id: destinationsModelComponent

        ListModel {
            readonly property var data: [
                {
                    chatId: "chat-alice",
                    name: "Alice",
                    sectionId: "personal-section",
                    sectionName: "Chat",
                    lastMessageTimestamp: 400,
                    lastOwnMessageTimestamp: 400,
                    canPost: true
                },
                {
                    chatId: "chat-design-group",
                    name: "Design crew",
                    sectionId: "personal-section",
                    sectionName: "Chat",
                    lastMessageTimestamp: 900,
                    lastOwnMessageTimestamp: 100,
                    canPost: true
                },
                {
                    chatId: "channel-announcements",
                    name: "announcements",
                    sectionId: "community-1",
                    sectionName: "CryptoKitties",
                    lastMessageTimestamp: 1000,
                    lastOwnMessageTimestamp: 0,
                    canPost: false
                },
                {
                    chatId: "channel-general",
                    name: "general",
                    sectionId: "community-1",
                    sectionName: "CryptoKitties",
                    lastMessageTimestamp: 700,
                    lastOwnMessageTimestamp: 0,
                    canPost: true
                }
            ]

            Component.onCompleted: append(data)
        }
    }

    Component {
        id: threadModelComponent

        ListModel {
            ListElement { chatId: "chat-design-group"; threadId: "z"; name: "First sibling"; archived: false }
            ListElement { chatId: "channel-general"; threadId: "community"; name: "Community thread"; archived: false }
            ListElement { chatId: "chat-design-group"; threadId: "a"; name: "Second sibling"; archived: false }
            ListElement { chatId: "chat-design-group"; threadId: "archived"; name: "Archived"; archived: true }
            ListElement { chatId: "channel-announcements"; threadId: "locked"; name: "Locked"; archived: false }
        }
    }

    TestCase {
        name: "RecentPostableDestinationsAdaptorTest"

        function test_threadsStayUnderPostableParentsInSiblingOrder() {
            const chats = createTemporaryObject(destinationsModelComponent, root)
            const threads = createTemporaryObject(threadModelComponent, root)
            const adaptor = createTemporaryObject(testComponent, root,
                                                  { sourceModel: chats, threadModel: threads })
            const model = adaptor.model
            tryCompare(model, "count", 6)
            compare(ModelUtils.modelToFlatArray(model, "name"),
                    ["Alice", "Design crew", "First sibling", "Second sibling", "general", "Community thread"])
            compare(model.get(2).parentChatName, "Design crew")
            compare(model.get(5).sectionName, "CryptoKitties")

            chats.setProperty(3, "lastOwnMessageTimestamp", 2000)
            tryVerify(() => model.get(0).chatId === "channel-general")
            compare(model.get(1).threadId, "community")

            chats.setProperty(1, "canPost", false)
            tryCompare(model, "count", 3)
            compare(ModelUtils.modelToFlatArray(model, "threadId"), ["", "community", ""])
        }

        function test_filtersOutNonPostableDestinations() {
            const sourceModel = createTemporaryObject(destinationsModelComponent, root)
            const adaptor = createTemporaryObject(testComponent, root,
                                                  { sourceModel: sourceModel })
            const model = adaptor.model

            compare(model.rowCount(), 3)
            compare(ModelUtils.indexOf(model, "chatId", "channel-announcements"), -1)
        }

        function test_excludedChatIdNeverAppears() {
            const sourceModel = createTemporaryObject(destinationsModelComponent, root)
            const adaptor = createTemporaryObject(testComponent, root,
                                                  { sourceModel: sourceModel, excludedChatId: "chat-alice" })
            const model = adaptor.model

            compare(model.rowCount(), 2)
            compare(ModelUtils.indexOf(model, "chatId", "chat-alice"), -1)

            adaptor.excludedChatId = ""
            compare(model.rowCount(), 3)
        }

        function test_ranksByOwnSendRecencyNotAnyMessageRecency() {
            const sourceModel = createTemporaryObject(destinationsModelComponent, root)
            const adaptor = createTemporaryObject(testComponent, root,
                                                  { sourceModel: sourceModel })
            const model = adaptor.model

            // the busy channel-general (lastMessageTimestamp 700, never sent
            // to) must not outrank the chats the user actually sent to
            compare(ModelUtils.get(model, 0).chatId, "chat-alice")
            compare(ModelUtils.get(model, 1).chatId, "chat-design-group")
            compare(ModelUtils.get(model, 2).chatId, "channel-general")
        }

        function test_neverSentToChatsFallBackToAnyMessageRecency() {
            const sourceModel = createTemporaryObject(destinationsModelComponent, root)
            const adaptor = createTemporaryObject(testComponent, root,
                                                  { sourceModel: sourceModel })
            const model = adaptor.model

            // both community channels have no own sends; once postable they
            // rank after all sent-to chats, ordered by any-message recency
            sourceModel.setProperty(2, "canPost", true)
            compare(model.rowCount(), 4)
            compare(ModelUtils.get(model, 2).chatId, "channel-announcements")
            compare(ModelUtils.get(model, 3).chatId, "channel-general")
        }

        function test_reactsToPostRightsChanges() {
            const sourceModel = createTemporaryObject(destinationsModelComponent, root)
            const adaptor = createTemporaryObject(testComponent, root,
                                                  { sourceModel: sourceModel })
            const model = adaptor.model

            // gaining post rights adds the destination
            sourceModel.setProperty(2, "canPost", true)
            compare(model.rowCount(), 4)

            // losing post rights removes it
            sourceModel.setProperty(2, "canPost", false)
            compare(model.rowCount(), 3)
            compare(ModelUtils.indexOf(model, "chatId", "channel-announcements"), -1)
        }

        function test_ownSendBumpsChatToTop() {
            const sourceModel = createTemporaryObject(destinationsModelComponent, root)
            const adaptor = createTemporaryObject(testComponent, root,
                                                  { sourceModel: sourceModel })
            const model = adaptor.model

            // a successful send updates both recency roles on the source model
            sourceModel.setProperty(3, "lastMessageTimestamp", 2000)
            sourceModel.setProperty(3, "lastOwnMessageTimestamp", 2000)
            compare(ModelUtils.get(model, 0).chatId, "channel-general")
            compare(ModelUtils.get(model, 1).chatId, "chat-alice")
        }

        function test_anyMessageRecencyChangeDoesNotOutrankSentToChats() {
            const sourceModel = createTemporaryObject(destinationsModelComponent, root)
            const adaptor = createTemporaryObject(testComponent, root,
                                                  { sourceModel: sourceModel })
            const model = adaptor.model

            // someone else posting in the busy channel must not promote it
            sourceModel.setProperty(3, "lastMessageTimestamp", 5000)
            compare(ModelUtils.get(model, 0).chatId, "chat-alice")
            compare(ModelUtils.get(model, 1).chatId, "chat-design-group")
            compare(ModelUtils.get(model, 2).chatId, "channel-general")
        }
    }
}
