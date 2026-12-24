import QtQuick
import QtTest

import utils

import shared.views.chat

import StatusQ
import StatusQ.Components
import StatusQ.Core.Theme

import AppLayouts.Chat.stores as ChatStores

/*
 Row-pool contract: MessageView must construct with zero data
 and no model/delegate context, and reassigning the full property set must
 retarget it to a different message with no residue from the previous one —
 the rebind IS the reset, there is no separate clear step.
*/
Item {
    id: root

    readonly property ChatTextAppearance textAppearance: MessageTextAppearance {
        theme: root.Theme
    }
    readonly property ChatTextAppearance previewAppearance: ReplyTextAppearance {
        theme: root.Theme
    }
    readonly property MessageHeaderServices messageHeaderServices: StatusMessageHeaderServices { theme: root.Theme }

    width: 800
    height: 600

    ListModel {
        id: contactsModel

        function hasUser(pubKey) {
            for (let i = 0; i < count; ++i) {
                if (get(i).pubKey === pubKey)
                    return true
            }
            return false
        }

        Component.onCompleted: {
            append({
                pubKey: "0xpinner",
                displayName: "Pinner Contact",
                preferredDisplayName: "Pinner Contact",
                name: "",
                ensName: "",
                isEnsVerified: false,
                localNickname: "",
                alias: "",
                icon: "",
                colorId: 1,
                onlineStatus: 1,
                isContact: true,
                isVerified: false,
                isUntrustworthy: false,
                isBlocked: false,
                contactRequest: 2,
                isCurrentUser: false,
                lastUpdated: 1,
                lastUpdatedLocally: 1,
                bio: "",
                thumbnailImage: "",
                largeImage: "",
                isContactRequestReceived: false,
                isContactRequestSent: false,
                isRemoved: false,
                trustStatus: 0,
                usesDefaultName: false,
                compressedPubKey: "zQpinner"
            })
        }
    }

    ChatStores.RootStore {
        id: rootStoreMock

        property var contactsModel: contactsModel

        function populateContactDetailsRequested(pubKey) {}
    }

    ChatStores.MessageStore {
        id: messageStoreMock
    }

    QtObject {
        id: chatContentModuleMock

        readonly property var chatDetails: QtObject {
            readonly property string id: "chat-1"
            readonly property int type: Constants.chatType.oneToOne
            readonly property bool canPostReactions: true
            readonly property bool canPost: true
            readonly property bool canView: true
        }
    }

    ListModel { id: reactionsA }
    ListModel { id: reactionsB }

    Component {
        id: fontWarmupComp

        Text {
            text: "font warmup"
            textFormat: Text.RichText
            font.family: "Sans Serif"
        }
    }

    Component {
        id: bareMessageViewComp

        MessageView {
            textAppearance: root.textAppearance
            previewAppearance: root.previewAppearance
            messageHeaderServices: root.messageHeaderServices
            width: 600
        }
    }

    Component {
        id: storedMessageViewComp

        MessageView {
            textAppearance: root.textAppearance
            previewAppearance: root.previewAppearance
            messageHeaderServices: root.messageHeaderServices
            width: 600

            rootStore: rootStoreMock
            messageStore: messageStoreMock
            chatContentModule: chatContentModuleMock
            joined: true
        }
    }

    Component {
        id: unsizedMessageViewComp

        MessageView {
            textAppearance: root.textAppearance
            previewAppearance: root.previewAppearance
            messageHeaderServices: root.messageHeaderServices
            rootStore: rootStoreMock
            messageStore: messageStoreMock
            chatContentModule: chatContentModuleMock
            joined: true
        }
    }

    TestCase {
        name: "MessageViewStandalone"
        when: windowShown

        // Repo-local photos: image content must not hit the network and must
        // exist in any checkout
        readonly property string photoA: Assets.png("chat/chat@2x")
        readonly property string photoB: Assets.png("chat/request_payment_banner")

        // Full per-message property set, mirroring what the chat shell (and
        // later the pool's RowBinder) assigns. Every rebind writes every key.
        readonly property var messageA: ({
            messageId: "msg-a",
            communityId: "",
            responseToMessageWithId: "orig-img",
            senderId: "0xalice",
            senderDisplayName: "Alice",
            usesDefaultName: false,
            senderOptionalName: "",
            senderIsEnsVerified: false,
            senderIcon: "",
            senderIsAdded: true,
            senderTrustStatus: 0,
            compressedKey: "zQalice",
            amISender: false,
            unparsedText: "alpha message text",
            messageImage: "",
            album: [],
            albumCount: 0,
            messageTimestamp: Date.now() - 10 * 60 * 1000,
            messageOutgoingStatus: "sending",
            resendError: "",
            messageContentType: Constants.messageContentType.messageType,
            pinnedMessage: true,
            messagePinnedBy: "0xpinner",
            reactionsModel: reactionsA,
            sticker: "",
            stickerPack: -1,
            editModeOn: false,
            isEdited: true,
            deleted: false,
            deletedBy: "",
            deletedByContactDisplayName: "",
            deletedByContactIcon: "",
            linkPreviewModel: null,
            links: "",
            paymentRequestModel: null,
            messageAttachments: "",
            hasMention: true,
            quotedMessageUnparsedText: "quoted A",
            quotedMessageFrom: "0xpinner",
            quotedMessageContentType: Constants.messageContentType.imageType,
            quotedMessageDeleted: false,
            quotedMessageAuthorDetailsName: "",
            quotedMessageAuthorDetailsDisplayName: "Pinner Contact",
            quotedMessageAuthorDetailsThumbnailImage: "",
            quotedMessageAuthorDetailsEnsVerified: false,
            quotedMessageAuthorDetailsIsContact: true,
            // what the messages model takes from the loaded original
            quotedMessageAlbumMessageImages: photoA + " " + photoB,
            quotedMessageAlbumImagesCount: 2,
            quotedMessageEdited: false,
            quotedMessageContent: photoA,
            bridgeName: "",
            gapFrom: 0,
            gapTo: 0,
            prevMessageIndex: -1,
            prevMessageTimestamp: 0,
            prevMessageSenderId: "",
            prevMessageContentType: Constants.messageContentType.unknownContentType,
            prevMessageDeleted: false,
            nextMessageIndex: -1,
            nextMessageTimestamp: 0,
            mentionsMap: ({})
        })

        readonly property var messageB: ({
            messageId: "msg-b",
            communityId: "",
            responseToMessageWithId: "",
            senderId: "0xbob",
            senderDisplayName: "Bob",
            usesDefaultName: false,
            senderOptionalName: "",
            senderIsEnsVerified: false,
            senderIcon: "",
            senderIsAdded: false,
            senderTrustStatus: 0,
            compressedKey: "zQbob",
            amISender: true,
            unparsedText: "bravo message text",
            messageImage: "",
            album: [],
            albumCount: 0,
            messageTimestamp: Date.now(),
            messageOutgoingStatus: "sent",
            resendError: "",
            messageContentType: Constants.messageContentType.messageType,
            pinnedMessage: false,
            messagePinnedBy: "",
            reactionsModel: reactionsB,
            sticker: "",
            stickerPack: -1,
            editModeOn: false,
            isEdited: false,
            deleted: false,
            deletedBy: "",
            deletedByContactDisplayName: "",
            deletedByContactIcon: "",
            linkPreviewModel: null,
            links: "",
            paymentRequestModel: null,
            messageAttachments: "",
            hasMention: false,
            quotedMessageUnparsedText: "",
            quotedMessageFrom: "",
            quotedMessageContentType: Constants.messageContentType.messageType,
            quotedMessageDeleted: false,
            quotedMessageAuthorDetailsName: "",
            quotedMessageAuthorDetailsDisplayName: "",
            quotedMessageAuthorDetailsThumbnailImage: "",
            quotedMessageAuthorDetailsEnsVerified: false,
            quotedMessageAuthorDetailsIsContact: false,
            quotedMessageAlbumMessageImages: "",
            quotedMessageAlbumImagesCount: 0,
            quotedMessageEdited: false,
            quotedMessageContent: "",
            bridgeName: "",
            gapFrom: 0,
            gapTo: 0,
            prevMessageIndex: -1,
            prevMessageTimestamp: 0,
            prevMessageSenderId: "",
            prevMessageContentType: Constants.messageContentType.unknownContentType,
            prevMessageDeleted: false,
            nextMessageIndex: -1,
            nextMessageTimestamp: 0,
            mentionsMap: ({})
        })

        // Reply whose original is NOT loaded; quoted album comes from the
        // quoted payload roles instead
        readonly property var messageC: ({
            messageId: "msg-c",
            communityId: "",
            responseToMessageWithId: "orig-missing",
            senderId: "0xcarol",
            senderDisplayName: "Carol",
            usesDefaultName: false,
            senderOptionalName: "",
            senderIsEnsVerified: false,
            senderIcon: "",
            senderIsAdded: false,
            senderTrustStatus: 0,
            compressedKey: "zQcarol",
            amISender: false,
            unparsedText: "charlie message text",
            messageImage: "",
            album: [],
            albumCount: 0,
            messageTimestamp: Date.now(),
            messageOutgoingStatus: "sent",
            resendError: "",
            messageContentType: Constants.messageContentType.messageType,
            pinnedMessage: false,
            messagePinnedBy: "",
            reactionsModel: null,
            sticker: "",
            stickerPack: -1,
            editModeOn: false,
            isEdited: false,
            deleted: false,
            deletedBy: "",
            deletedByContactDisplayName: "",
            deletedByContactIcon: "",
            linkPreviewModel: null,
            links: "",
            paymentRequestModel: null,
            messageAttachments: "",
            hasMention: false,
            quotedMessageUnparsedText: "quoted C",
            quotedMessageFrom: "0xpinner",
            quotedMessageContentType: Constants.messageContentType.imageType,
            quotedMessageDeleted: false,
            quotedMessageAuthorDetailsName: "",
            quotedMessageAuthorDetailsDisplayName: "Pinner Contact",
            quotedMessageAuthorDetailsThumbnailImage: "",
            quotedMessageAuthorDetailsEnsVerified: false,
            quotedMessageAuthorDetailsIsContact: true,
            quotedMessageAlbumMessageImages: photoA + " " + photoB + " " + photoA,
            quotedMessageAlbumImagesCount: 3,
            quotedMessageEdited: false,
            quotedMessageContent: "",
            bridgeName: "",
            gapFrom: 0,
            gapTo: 0,
            prevMessageIndex: -1,
            prevMessageTimestamp: 0,
            prevMessageSenderId: "",
            prevMessageContentType: Constants.messageContentType.unknownContentType,
            prevMessageDeleted: false,
            nextMessageIndex: -1,
            nextMessageTimestamp: 0,
            mentionsMap: ({})
        })

        function initTestCase() {
            // The first text render populates Qt's font family aliases and
            // logs a one-time performance warning; get it out of the way
            // before the warning-guarded tests run.
            const warmup = createTemporaryObject(fontWarmupComp, root)
            verify(!!warmup)
            wait(100)
        }

        function rebind(view, data) {
            for (const key in data)
                view[key] = data[key]
        }

        function statusMessageOf(view) {
            tryVerify(() => view.status === Loader.Ready && !!view.item)
            const column = view.item
            for (let i = 0; i < column.children.length; ++i) {
                const child = column.children[i]
                if (child.messageDetails !== undefined)
                    return child
            }
            return null
        }

        function test_appearancesReachBodyAndReply() {
            const view = createTemporaryObject(bareMessageViewComp, root)
            rebind(view, messageA)
            view.quotedMessageContentType = Constants.messageContentType.messageType
            const message = statusMessageOf(view)
            verify(!!message)
            compare(message.textAppearance, root.textAppearance)
            compare(message.previewAppearance, root.previewAppearance)
            tryVerify(() => !!findChild(view, "StatusTextMessage_chatText"))
            const body = findChild(view, "StatusTextMessage_chatText")
            tryVerify(() => !!findChild(view, "StatusMessage_replyDetails_textMessage"))
            const preview = findChild(view, "StatusMessage_replyDetails_textMessage")
            compare(body.appearance, root.textAppearance)
            compare(preview.appearance, root.previewAppearance)
            body.selectAll()
            const selected = body.selectedText
            view.textAppearance = root.previewAppearance
            view.previewAppearance = root.textAppearance
            compare(body.appearance, root.previewAppearance)
            compare(preview.appearance, root.textAppearance)
            compare(body.selectedText, selected)
        }

        function test_zeroDataConstructsCleanly() {
            failOnWarning(/.*/)

            const view = createTemporaryObject(bareMessageViewComp, root)
            verify(!!view)
            tryVerify(() => view.status === Loader.Ready)

            const msg = statusMessageOf(view)
            verify(!!msg)
            compare(msg.messageDetails.unparsedText, "")
            wait(100)
        }

        function test_parkedViewAcquiresMessage() {
            failOnWarning(/.*/)

            const view = createTemporaryObject(bareMessageViewComp, root)
            verify(!!view)
            tryVerify(() => view.status === Loader.Ready)

            view.rootStore = rootStoreMock
            view.messageStore = messageStoreMock
            view.chatContentModule = chatContentModuleMock
            view.joined = true
            rebind(view, messageB)

            const msg = statusMessageOf(view)
            verify(!!msg)
            compare(msg.messageDetails.unparsedText, "bravo message text")
            compare(msg.messageDetails.sender.displayName, "Bob")
            compare(msg.timestamp, messageB.messageTimestamp)

            const textMessage = findChild(view, "StatusTextMessage_chatText")
            verify(!!textMessage)
            tryVerify(() => textMessage.text.indexOf("bravo message text") >= 0)
        }

        // The row is as tall as what it shows - on its first load, and when
        // a reused row is given a longer message. Rows of another height
        // overlap their neighbours, or leave gaps between them.
        function test_theHeightFollowsTheContent() {
            const view = createTemporaryObject(storedMessageViewComp, root)
            verify(!!view)

            rebind(view, messageA)
            tryVerify(() => view.status === Loader.Ready)
            waitForRendering(view)

            const short = view.height
            verify(short > 50, "taller than the placeholder")
            compare(short, view.item.implicitHeight)
            compare(view.item.height, view.item.implicitHeight)

            const long = "a much longer message, wrapping over many lines ".repeat(20)
            rebind(view, Object.assign({}, messageB, { unparsedText: long }))
            tryVerify(() => view.height > short, 5000, "the row grew with its message")
            compare(view.height, view.item.implicitHeight)
            compare(view.item.height, view.item.implicitHeight)

            // and nothing to show still takes the placeholder height
            view.messageContentType = Constants.messageContentType.fetchMoreMessagesButton
            tryCompare(view, "height", 50)
        }

        // A system message is a bare Text, which computes its implicit size
        // only when first asked. Asked from inside the Loader's height binding,
        // it lays out right then and signals the change mid-evaluation - a
        // binding loop, logged on every such row a reused view switches to.
        function test_systemMessagesSizeWithoutABindingLoop() {
            failOnWarning(/Binding loop/)

            const view = createTemporaryObject(storedMessageViewComp, root)
            verify(!!view)

            for (const type of [Constants.messageContentType.systemMessagePrivateGroupType,
                                Constants.messageContentType.systemMessagePinnedMessage,
                                Constants.messageContentType.systemMessageMutualEventSent]) {
                view.messageContentType = Constants.messageContentType.messageType
                view.unparsedText = "a regular message first, the way a pooled row is reused"
                tryVerify(() => view.status === Loader.Ready)

                view.messageContentType = type
                view.unparsedText = "alice created the group and added bob and carol"
                tryVerify(() => view.status === Loader.Ready)
                waitForRendering(view)
                compare(view.height, view.item.implicitHeight)
                verify(view.height > 0)
            }
        }

        // Built on demand, a row gets its content before its width. Until the
        // width arrives the Loader takes its width from the item, so an item
        // deriving its width from the Loader's chases itself.
        function test_systemMessagesBuiltBeforeTheirWidthSizeWithoutALoop() {
            failOnWarning(/Binding loop/)

            for (const type of [Constants.messageContentType.systemMessagePrivateGroupType,
                                Constants.messageContentType.systemMessagePinnedMessage,
                                Constants.messageContentType.systemMessageMutualEventSent]) {
                const view = createTemporaryObject(unsizedMessageViewComp, null)
                verify(!!view)
                view.messageContentType = type
                view.unparsedText = "alice created the group and added bob and carol"
                tryVerify(() => view.status === Loader.Ready)

                view.width = Qt.binding(() => root.width)
                view.parent = root
                waitForRendering(view)
                compare(view.item.width, view.width)
                verify(view.height > 0)
            }
        }

        function test_rebindLeavesNoResidue() {
            const view = createTemporaryObject(storedMessageViewComp, root)
            verify(!!view)
            rebind(view, messageA)

            const msg = statusMessageOf(view)
            verify(!!msg)

            // A is fully in place: content, reply resolved from the original
            // message, pin, expired outgoing status
            compare(msg.messageDetails.unparsedText, "alpha message text")
            compare(msg.messageDetails.sender.displayName, "Alice")
            verify(msg.isAReply)
            compare(msg.replyDetails.messageContent, photoA)
            compare(msg.replyDetails.albumCount, 2)
            verify(msg.isPinned)
            tryCompare(msg, "pinnedBy", "Pinner Contact")
            compare(msg.outgoingStatus, StatusMessage.OutgoingStatus.Expired)
            compare(msg.reactionsModel, reactionsA)

            // Retarget to B: every property reassigned, nothing of A remains
            rebind(view, messageB)

            compare(msg.messageDetails.unparsedText, "bravo message text")
            compare(msg.messageDetails.sender.displayName, "Bob")
            compare(msg.timestamp, messageB.messageTimestamp)
            verify(!msg.isAReply)
            compare(msg.replyDetails.messageContent, "")
            compare(msg.replyDetails.albumCount, 0)
            compare(msg.replyDetails.album.length, 0)
            verify(!msg.isPinned)
            compare(msg.pinnedBy, "")
            compare(msg.outgoingStatus, StatusMessage.OutgoingStatus.Sent)
            compare(msg.reactionsModel, reactionsB)
            verify(!msg.isEdited)

            const textMessage = findChild(view, "StatusTextMessage_chatText")
            verify(!!textMessage)
            tryVerify(() => textMessage.text.indexOf("bravo message text") >= 0)
            verify(textMessage.text.indexOf("alpha") < 0)

            // Retarget to C, whose original is not loaded: reply album must
            // come from C's quoted payload, nothing from A's original
            rebind(view, messageC)

            verify(msg.isAReply)
            compare(msg.replyDetails.albumCount, 3)
            compare(msg.replyDetails.album, [photoA, photoB, photoA])
            compare(msg.replyDetails.messageContent, "")
        }

        // An old message must not show as failed again right after a resend.
        function test_resendingAnOldMessageShowsItAsSending() {
            const view = createTemporaryObject(storedMessageViewComp, root)
            verify(!!view)
            rebind(view, messageB)
            view.messageTimestamp = Date.now() - 10 * 60 * 1000
            view.messageOutgoingStatus = Constants.messageOutgoingStatus.expired
            tryVerify(() => view.status === Loader.Ready && !!view.item)
            const msg = statusMessageOf(view)
            compare(msg.outgoingStatus, StatusMessage.OutgoingStatus.Expired)

            const resentAt = Date.now()
            view.resentAt = resentAt
            view.messageOutgoingStatus = Constants.messageOutgoingStatus.sending
            compare(msg.outgoingStatus, StatusMessage.OutgoingStatus.Sending)

            // the row shows another old message, then the resent one again
            view.messageId = "msg-other"
            view.resentAt = 0
            compare(msg.outgoingStatus, StatusMessage.OutgoingStatus.Expired)
            view.resentAt = resentAt
            view.messageId = messageB.messageId
            compare(msg.outgoingStatus, StatusMessage.OutgoingStatus.Sending)
        }

        function test_variantFlipsKeepTheWarmPath() {
            const view = createTemporaryObject(storedMessageViewComp, root)
            verify(!!view)
            rebind(view, messageB)

            tryVerify(() => view.status === Loader.Ready && !!view.item)
            const warmItem = view.item
            const msg = statusMessageOf(view)

            // all real content types resolve to the same inner component:
            // flipping between them must not rebuild the loaded item
            view.messageContentType = Constants.messageContentType.emojiType
            compare(view.item, warmItem)

            view.messageContentType = Constants.messageContentType.imageType
            view.messageImage = photoB
            compare(view.item, warmItem)
            compare(msg.messageDetails.messageContent, photoB)

            view.messageContentType = Constants.messageContentType.messageType
            view.messageImage = ""
            compare(view.item, warmItem)

            // a displayed message becoming deleted is a component switch...
            view.deleted = true
            view.deletedByContactDisplayName = "Moderator"
            tryVerify(() => view.status === Loader.Ready && view.item !== warmItem)

            // ...and back
            view.deleted = false
            tryVerify(() => view.status === Loader.Ready && !!view.item)
            const restored = statusMessageOf(view)
            verify(!!restored)
            compare(restored.messageDetails.unparsedText, "bravo message text")
        }
    }
}
