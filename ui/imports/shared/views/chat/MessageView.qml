pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import QtQuick.Window
import QtQuick.Layouts
import QtQml.Models
import QtModelsToolkit
import SortFilterProxyModel

import utils
import shared.panels
import shared.status
import shared.controls
import shared.popups
import shared.views.chat
import shared.controls.chat
import shared.stores as SharedStores
import shared.popups.send

import StatusQ
import StatusQ.Core
import StatusQ.Core.Backpressure
import StatusQ.Core.Theme
import StatusQ.Core.Utils as StatusQUtils
import StatusQ.Controls
import StatusQ.Components

import AppLayouts.Chat.stores as ChatStores
import AppLayouts.Chat.controls
import AppLayouts.Chat.popups
import AppLayouts.stores as AppLayoutStores
import AppLayouts.Profile.helpers

Loader {
    id: root

    // The message surface owns these instances; pooled rows borrow them.
    property ChatTextAppearance textAppearance
    property ChatTextAppearance previewAppearance
    property MessageHeaderServices messageHeaderServices

    property ChatStores.RootStore rootStore
    property ChatStores.MessageStore messageStore
    property var chatContentModule
    property var chatCommunitySectionModule

    property string channelEmoji

    property var chatLogView
    property SortFilterProxyModel reactionEmojiModel

    // Unfurling related data:
    property bool gifUnfurlingEnabled
    property bool neverAskAboutUnfurlingAgain

    // Once we redo qml we will know all section/chat related details in each message form the parent components
    // without an explicit need to fetch those details via message store/module.
    property bool isChatBlocked: false

    property bool joined: false

    property string chatId
    property string messageId: ""
    property string communityId: ""

    property string senderId: ""
    property string senderDisplayName: ""
    property bool usesDefaultName: false
    property string senderOptionalName: ""
    property bool senderIsEnsVerified: false
    property string senderIcon: ""
    property int senderColorId: 0
    property bool amISender: false
    property bool amIChatAdmin: messageStore && messageStore.amIChatAdmin
    property bool senderIsAdded: false
    property int senderTrustStatus: Constants.trustStatus.unknown
    property string compressedKey: ""
    property string unparsedText: ""
    // pubKey -> display name, used by the client-side renderer to resolve mentions in unparsedText.
    property var mentionsMap: ({})
    // The message's own pubKey -> name map (JSON), naming the mentions the
    // user models cannot; an input to mentionsMap, which the owner builds.
    property string mentionedNames: ""
    property string messageImage: ""
    property string messageImageFormat: "" // "gif", "webp", "jpeg", "png" when known
    property double messageTimestamp: 0 // We use double, because QML's int is too small
    property string messageOutgoingStatus: ""
    property string resendError: ""
    property int messageContentType: Constants.messageContentType.messageType

    property bool pinnedMessage: false
    property string messagePinnedBy: ""
    property var reactionsModel
    readonly property bool emojiReactionLimitReached: {
        if (!root.reactionsModel) {
            return true
        }
        return root.reactionsModel.ModelCount.count >= Constants.maxEmojiReactionsPerMessage
    }

    property var linkPreviewModel
    property var paymentRequestModel
    property string messageAttachments: ""
    property var transactionParams
    property var formatBalance

    // These 2 properties can be dropped when the new unfurling flow supports GIFs
    property var links
    readonly property var gifLinks: Utils.gifLinks(links)

    property string responseToMessageWithId: ""
    // Raw (unparsed) quoted text, for the client-side reply renderer (mentions as "@0x…").
    property string quotedMessageUnparsedText: ""
    property string quotedMessageFrom: ""
    property int quotedMessageContentType: Constants.messageContentType.messageType
    property int quotedMessageFromIterator: -1
    property bool quotedMessageDeleted: false
    property string quotedMessageAuthorDetailsName: ""
    property string quotedMessageAuthorDetailsDisplayName: ""
    property string quotedMessageAuthorDetailsThumbnailImage: ""
    property bool quotedMessageAuthorDetailsEnsVerified: false
    property bool quotedMessageAuthorDetailsIsContact: false
    property int quotedMessageAuthorColorId: 0

    // Space-joined image lists, as the model exposes them, so a plain roles
    // rebind retargets the view; the arrays derive from them.
    property string albumMessageImages: ""
    property var album: albumMessageImages ? albumMessageImages.split(" ") : []
    property int albumCount: 0

    property string quotedMessageAlbumMessageImages: ""
    property int quotedMessageAlbumImagesCount: 0
    // From the original message, while it is loaded: the quotedMessage payload
    // has no edited flag, nor the sticker or image content.
    property bool quotedMessageEdited: false
    property string quotedMessageContent: ""

    // External behavior changers
    property bool isInPinnedPopup: false // The pinned popup limits the number of buttons shown
    property bool isViewMemberMessagesePopup: false // The view member messages popup limits the number of buttons
    property bool disableHover: StatusQUtils.Utils.isMobile // Used to force the HoverHandler to be active (useful for messages in popups)
    property bool placeholderMessage: false

    property int gapFrom: 0
    property int gapTo: 0

    property int prevMessageIndex: -1
    property int prevMessageContentType: prevMessageAsJsonObj ? prevMessageAsJsonObj.contentType : Constants.messageContentType.unknownContentType
    property bool prevMessageDeleted: false
    property double prevMessageTimestamp: prevMessageAsJsonObj ? prevMessageAsJsonObj.timestamp : 0
    property string prevMessageSenderId: prevMessageAsJsonObj ? prevMessageAsJsonObj.senderId : ""
    property var prevMessageAsJsonObj
    property int nextMessageIndex: -1
    property double nextMessageTimestamp: nextMessageAsJsonObj ? nextMessageAsJsonObj.timestamp : 0
    property var nextMessageAsJsonObj

    readonly property bool editRestricted: root.isSticker
    property bool editModeOn: false
    property bool isEdited: false

    property bool deleted: false
    property string deletedBy: ""
    property string deletedByContactDisplayName: ""
    property string deletedByContactIcon: ""
    property int deletedByContactColorId: 0

    property bool shouldRepeatHeader: d.shouldRepeatHeader

    property bool hasMention: false

    property bool sendViaPersonalChatEnabled
    property bool messageLinkSharingEnabled
    property bool threadsFeatureEnabled
    property bool hasThread: false
    property bool startsThread: false
    property bool isThreadView: false
    property string threadId: ""
    property string threadOriginalMessageId: ""
    property string threadTitle: ""
    property bool threadDeleted: false
    property bool threadFollowed: false
    property int threadMessagesCount: 0
    property bool threadMuted: false
    property bool threadHasUnreadMessages: false
    property int threadNotificationCount: 0
    property var threadParticipantsModel: null
    property int threadParticipantsCount: 0
    property string threadLastMessageSenderId: ""
    property string threadLastMessageSenderName: ""
    property string threadLastMessageSenderImage: ""
    property int threadLastMessageSenderColorId: 0
    property string threadLastMessageText: ""
    property var threadLastMessageMentionsMap: ({})
    property double threadLastMessageTimestamp: 0
    property string disabledTooltipText

    property int extraLeftPadding: 0

    property bool areTestNetworksEnabled

    property bool stickersLoaded: false
    property string sticker
    property int stickerPack: -1
    property string bridgeName: ""

    property bool isEmoji: messageContentType === Constants.messageContentType.emojiType
    property bool isImage: messageContentType === Constants.messageContentType.imageType || (isDiscordMessage && messageImage != "")
    property bool isSticker: messageContentType === Constants.messageContentType.stickerType
    property bool isDiscordMessage: messageContentType === Constants.messageContentType.discordMessageType
    property bool isBridgeMessage: messageContentType === Constants.messageContentType.bridgeMessageType
    property bool isText: messageContentType === Constants.messageContentType.messageType || messageContentType === Constants.messageContentType.contactRequestType || isDiscordMessage || isBridgeMessage
    property bool isMessage: isEmoji || isImage || isSticker || isText
                             || messageContentType === Constants.messageContentType.communityInviteType || messageContentType === Constants.messageContentType.transactionType

    // Users related data:
    property var usersModel

    // Contacts related data:
    property string myPublicKey

    property var createMessageLink // function(chatId, messageId) → string

    // Contacts related requests:
    signal changeContactNicknameRequest(string pubKey, string nickname, string displayName, bool isEdit)
    signal removeTrustStatusRequest(string pubKey)

    // Community access related requests:
    signal spectateCommunityRequested(string communityId)

    signal emojiReactionToggled(string messageId, string hexcode)

    // Lazy: the sender's contact details are only needed when the profile
    // context menu opens; resolving them at row creation costs an O(contacts)
    // model lookup per visible message
    property var senderContactEntry: Loader {
        active: false
        sourceComponent: ContactModelEntry {
            publicKey: root.senderId
            contactsModel: root.rootStore?.contactsModel ?? null
            onPopulateContactDetailsRequested: root.rootStore?.populateContactDetailsRequested(root.senderId)
        }
    }

    // Lazy as well: only the quoted author's profile context menu needs it,
    // the reply itself shows the quotedMessageAuthorDetails* roles. Active, it
    // would be built, re-resolved or destroyed on every rebind of a reply.
    property var quotedMessageFromContactEntryLoader: Loader {
        active: false
        sourceComponent: ContactModelEntry {
            publicKey: root.quotedMessageFrom
            contactsModel: root.rootStore?.contactsModel ?? null
            onPopulateContactDetailsRequested: root.rootStore?.populateContactDetailsRequested(root.quotedMessageFrom)
        }
    }

    property var messagePinnedByContactEntryLoader: Loader {
        active: !!root.messagePinnedBy
        sourceComponent: ContactModelEntry {
            publicKey: root.messagePinnedBy
            contactsModel: root.rootStore?.contactsModel ?? null
            onPopulateContactDetailsRequested: root.rootStore?.populateContactDetailsRequested(root.messagePinnedBy)
        }
    }

    // Rebind hygiene: state tied to the previous message must not outlive it.
    onMessageIdChanged: {
        root.stopMessageFoundAnimation()
        d.resentAt = 0
        d.contextMenu?.close()
        d.emojiPopup?.close()
        d.emojiPopup = null
        d.emojiPopupOpened = false
        d.activeMessage = ""
        // a pooled row must not keep resolving the contacts of every message it shows
        root.senderContactEntry.active = false
        root.quotedMessageFromContactEntryLoader.active = false
    }

    function openProfileContextMenu(x, y, isReply = false) {
        if (isViewMemberMessagesePopup)
            return false

        // The responseTo message was deleted
        // so we don't enable to right click the unavailable profile
        if (isReply && !quotedMessageFrom)
            return false

        const pubKey = isReply ? root.quotedMessageFrom : root.senderId
        const isBridgedAccount = isReply ? (quotedMessageContentType === Constants.messageContentType.bridgeMessageType)
                                         : root.isBridgeMessage

        if (isReply)
            root.quotedMessageFromContactEntryLoader.active = true
        else
            root.senderContactEntry.active = true

        const contactDetails = isReply ? root.quotedMessageFromContactEntryLoader.item.contactDetails
                                       : root.senderContactEntry.item.contactDetails
        const isMe = pubKey === root.myPublicKey

        const profileType = Utils.getProfileType(isMe, isBridgedAccount, contactDetails.isBlocked)
        const contactType = Utils.getContactType(contactDetails.contactRequestState, contactDetails.isContact)
        const chatType = root.chatContentModule?.chatDetails?.type ?? Constants.chatType.unknown
        // set false for now, because the remove from group option is still available after member is removed
        const isAdmin = false // chatContentModule.amIChatAdmin()

        const params = {
            pubKey, profileType, contactType, chatType, isAdmin,
            compressedPubKey: contactDetails.compressedPubKey,
            displayName: isReply ? quotedMessageAuthorDetailsDisplayName : root.senderDisplayName,
            userIcon: isReply ? quotedMessageAuthorDetailsThumbnailImage : root.senderIcon,
            colorId: isReply ? root.quotedMessageAuthorColorId : root.senderColorId,
            trustStatus: contactDetails.trustStatus,
            onlineStatus: contactDetails.onlineStatus,
            usesDefaultName: contactDetails.usesDefaultName,
            hasLocalNickname: !!contactDetails.localNickname,
            // A quoted message carries no bridge name, so the popup falls back
            // to a bridge-agnostic label there.
            bridgeName: isReply ? "" : root.bridgeName
        }

        d.preventVirtualKeyboardOpening()
        profileContextMenuComponent.createObject(root, params).popup(x, y)
    }

    function openMessageContextMenu(delegate, point, selectedText = "", options = ({})) {
        if (isViewMemberMessagesePopup || placeholderMessage || d.pendingThread || !root.joined)
            return

        if (root.isChatBlocked && !d.addReactionAllowed)
            return

        if (d.listScrolling)
            return

        const openExpanded = options.openExpanded ?? false
        const closeOnHoverExit = options.closeOnHoverExit ?? false
        const deferCloseOnPressOutside = options.deferCloseOnPressOutside ?? false

        if (deferCloseOnPressOutside && d.contextMenu?.opened && !d.contextMenu.openExpanded)
            return

        if (!root.messageStore)
            return

        d.contextMenu?.close() // will run destruction/cleanup

        const params = {
            myPublicKey: root.myPublicKey,
            amIChatAdmin: root.amIChatAdmin,
            pinMessageAllowedForMembers: root.messageStore.isPinMessageAllowedForMembers,
            threadsFeatureEnabled: root.threadsFeatureEnabled,
            hasThread: root.hasThread,
            isThreadView: root.isThreadView,
            chatType: root.messageStore.chatType,
            messageId: root.messageId,
            unparsedText: root.unparsedText,
            messageSenderId: root.senderId,
            messageContentType: root.messageContentType,
            pinnedMessage: root.pinnedMessage,
            canPin: !!root.messageStore && root.messageStore.getNumberOfPinnedMessages() < Constants.maxNumberOfPins,
            editRestricted: root.editRestricted,
            selectedText,
            openExpanded,
            deferCloseOnPressOutside,
            closeOnPressOutsideRestoreDelay: deferCloseOnPressOutside && delegate?.isMobile ? 1000 : 350,
            // A hover menu must not grab focus, otherwise opening it steals focus from a
            // message whose text is selected and clears that selection just on hover.
            // A menu must also not grab focus while the virtual keyboard is open, otherwise
            // opening it steals focus from the chat input and dismisses the keyboard.
            focus: !closeOnHoverExit && !d.virtualKeyboardVisible
        }

        // Only steal focus (to keep the virtual keyboard closed) for explicitly-invoked
        // menus. Doing so on hover would clear a text selection held by another message.
        if (!closeOnHoverExit)
            d.preventVirtualKeyboardOpening()
        // Keep the text selection visible/available while the menu is open; the popup takes focus
        // and would otherwise clear it. Restored in the menu's onAboutToHide handler.
        if (delegate)
            delegate.clearSelectionOnLostFocus = false
        d.contextMenu = messageContextMenuComponent.createObject(root, params)
        d.contextMenuClosesOnHoverExit = closeOnHoverExit
        d.contextMenuOpenedFromHover = closeOnHoverExit
        d.contextMenuHovered = false
        let popupPoint = point
        if (options.positionProvider) {
            popupPoint = options.positionProvider(d.contextMenu)
        } else if (deferCloseOnPressOutside) {
            // Android long-press: put the menu's bottom-right corner at the press point (the
            // menu opens up and to the left of the finger) so it isn't hidden under the finger.
            const menuWidth = d.contextMenu?.width || 0
            const menuHeight = d.contextMenu?.implicitHeight || 0
            popupPoint = Qt.point(point.x - menuWidth / 2, point.y - menuHeight - root.Theme.defaultSmallPadding)
        }
        d.contextMenu.popup(popupPoint)
        d.contextMenu.aboutToHide.connect(() => {
            if (delegate)
                delegate.clearSelectionOnLostFocus = true
        })
    }

    function getMessageLinkUrl() {
        if (!root.messageLinkSharingEnabled || !root.messageId) {
            return ""
        }

        if (!root.createMessageLink) {
            return ""
        }

        return root.createMessageLink(root.chatId, root.messageId) || ""
    }

    function setMessageActive(messageId, active) {

        // TODO: Is argument messageId actually needed?
        //       It was probably used with dynamic scoping,
        //       but not this method can be moved to private `d`.
        //       Probably that it was done this way, because `MessageView` is reused as delegate.

        if (active) {
            d.activeMessage = messageId;
            return;
        }
        if (d.activeMessage === messageId) {
            d.activeMessage = "";
            return;
        }
    }

    signal showReplyArea(string messageId, string author)
    signal openThread(string threadId, string threadName, string parentMessageId)
    signal renameThreadRequested(string threadId, string threadName, string parentMessageId)


    function startMessageFoundAnimation() {
        if (root.active && root.item && root.item.startMessageFoundAnimation) {
            root.item.startMessageFoundAnimation()
        }
    }

    function navigationCenter() {
        return root.active && root.item && root.item.navigationCenter
                ? root.item.navigationCenter() : root.height / 2
    }

    function stopMessageFoundAnimation() {
        if (root.item && root.item.stopMessageFoundAnimation)
            root.item.stopMessageFoundAnimation()
    }

    signal openStickerPackPopup(string stickerPackId)
    signal sendViaPersonalChatRequested(string recipientAddress)
    signal tokenPaymentRequested(string recipientAddress, string tokenKey, string rawAmount)

    // Unfurling related requests:
    signal setNeverAskAboutUnfurlingAgain(bool neverAskAgain)

    signal openGifPopupRequest(var params, var cbOnGifSelected, var cbOnClose)

    // No height of its own: the Loader follows its item. An explicit one is
    // pushed onto the item when it loads and stays there; forced to the
    // item's implicitHeight instead, it resizes a Text item, which relays
    // out and reports a new implicitHeight from inside that very write - a
    // binding loop. Kinds with nothing to show load an empty item.

    sourceComponent: {
        if (root.deleted) {
            return deletedMessageComponent
        }
        switch(messageContentType) {
        case Constants.messageContentType.chatIdentifier:
            return channelIdentifierComponent
        case Constants.messageContentType.fetchMoreMessagesButton:
            return emptyComponent // cf https://github.com/status-im/status-app/issues/17823
        case Constants.messageContentType.systemMessagePrivateGroupType:
            return systemMessageGroupComponent
        case Constants.messageContentType.systemMessageMutualEventSent:
        case Constants.messageContentType.systemMessageMutualEventAccepted:
        case Constants.messageContentType.systemMessageMutualEventRemoved:
            return systemMessageMutualEventComponent
        case Constants.messageContentType.systemMessagePinnedMessage:
            return systemMessagePinnedMessageComponent
        case Constants.messageContentType.gapType:
            return gapComponent
        case Constants.messageContentType.newMessagesMarker:
            return newMessagesMarkerComponent
        case Constants.messageContentType.messageType:
        case Constants.messageContentType.stickerType:
        case Constants.messageContentType.emojiType:
        case Constants.messageContentType.transactionType:
        case Constants.messageContentType.imageType:
        case Constants.messageContentType.audioType:
        case Constants.messageContentType.communityInviteType:
        case Constants.messageContentType.discordMessageType:
        case Constants.messageContentType.contactRequestType:
        case Constants.messageContentType.bridgeMessageType:
            return messageComponent
        case Constants.messageContentType.unknownContentType:
            // NOTE: We could display smth like "unknown message type, please upgrade Status to see it".
            return emptyComponent
        default:
            return emptyComponent
        }
    }

    QtObject {
        id: d

        readonly property int chatButtonSize: 32
        readonly property bool mayHaveInlineLinks: Utils.mayContainStatusLink(root.unparsedText)
        readonly property bool quoteMayHaveInlineLinks: Utils.mayContainStatusLink(root.quotedMessageUnparsedText)
        readonly property var noInlineLinks: ({})
        readonly property bool gifOnlyMessage: root.gifUnfurlingEnabled
                                               && root.gifLinks.length > 0
                                               && Utils.isGifOnlyText(root.unparsedText)
        property bool hideMessage: false
        property bool emojiPopupOpened: false
        property var emojiPopup: null

        property string activeMessage
        readonly property bool isMessageActive: d.activeMessage === root.messageId


        readonly property bool addReactionAllowed: !root.isInPinnedPopup &&
                                                   (root.chatContentModule?.chatDetails?.canPostReactions ?? false) &&
                                                   !root.isViewMemberMessagesePopup
        readonly property bool showThreadCard: root.threadsFeatureEnabled && root.hasThread && !root.isThreadView
                                               && !root.isInPinnedPopup && !root.isViewMemberMessagesePopup
        readonly property bool hideThreadRootImages: showThreadCard && root.startsThread && root.isImage
        readonly property string threadRootImageLabel: root.albumCount > 1
                                                       ? qsTr("%n images", "", root.albumCount)
                                                       : qsTr("Image")

        readonly property bool canPost: root.chatContentModule?.chatDetails?.canPost ?? false
        readonly property bool canView: canPost || (root.chatContentModule?.chatDetails?.canView ?? false)

        function getNextMessageHasHeader() {
            if (!root.nextMessageAsJsonObj) {
                return false
            }
            return root.senderId !== root.nextMessageAsJsonObj.senderId ||
                   root.isBridgeMessage ||
                   root.nextMessageAsJsonObj.contentType === Constants.messageContentType.bridgeMessageType ||
                   d.getShouldRepeatHeader(root.nextMessageAsJsonObj.timeStamp, root.messageTimestamp, root.nextMessageAsJsonObj.outgoingStatus) ||
                   root.nextMessageAsJsonObj.responseToMessageWithId !== ""
        }

        function getShouldRepeatHeader(messageTimeStamp, prevMessageTimeStamp, messageOutgoingStatus) {
            return ((messageTimeStamp - prevMessageTimeStamp) / 60 / 1000) > Constants.repeatHeaderInterval
                || d.getIsExpired(messageTimeStamp, messageOutgoingStatus)
        }

        function getIsExpired(messageTimeStamp, messageOutgoingStatus) {
            return (messageOutgoingStatus === Constants.messageOutgoingStatus.sending && (Math.floor(messageTimeStamp) + 180000) < d.timeNow)
                || messageOutgoingStatus === Constants.messageOutgoingStatus.expired
        }

        // Advanced by StatusSharedUpdateTimer while this or the next message is
        // sending, so the expiry-derived bindings below follow the clock.
        property double timeNow: Date.now()

        // Resending restarts the time a message may take to be sent.
        property double resentAt: 0
        readonly property double sendingSince: Math.max(root.messageTimestamp, resentAt)

        readonly property bool followsClock: root.messageOutgoingStatus === Constants.messageOutgoingStatus.sending
            || root.nextMessageAsJsonObj?.outgoingStatus === Constants.messageOutgoingStatus.sending
        onFollowsClockChanged: {
            if (followsClock)
                timeNow = Date.now()
        }

        readonly property bool isExpired: getIsExpired(sendingSince, root.messageOutgoingStatus)
        readonly property bool shouldRepeatHeader: getShouldRepeatHeader(root.messageTimestamp, root.prevMessageTimestamp, root.messageOutgoingStatus)
        readonly property bool nextMessageHasHeader: getNextMessageHasHeader()

        function convertContentType(value) {
            switch (value) {
            case Constants.messageContentType.contactRequestType:
            case Constants.messageContentType.messageType:
                return StatusMessage.ContentType.Text;
            case Constants.messageContentType.stickerType:
                return StatusMessage.ContentType.Sticker;
            case Constants.messageContentType.emojiType:
                return StatusMessage.ContentType.Emoji;
            case Constants.messageContentType.transactionType:
                return StatusMessage.ContentType.Transaction;
            case Constants.messageContentType.imageType:
                return StatusMessage.ContentType.Image;
            case Constants.messageContentType.audioType:
                return StatusMessage.ContentType.Audio;
            case Constants.messageContentType.communityInviteType:
                return StatusMessage.ContentType.Invitation;
            case Constants.messageContentType.discordMessageType:
                return StatusMessage.ContentType.DiscordMessage;
            case Constants.messageContentType.bridgeMessageType:
                return StatusMessage.ContentType.BridgeMessage;
            case Constants.messageContentType.systemMessagePinnedMessage:
                return StatusMessage.ContentType.SystemMessagePinnedMessage;
            case Constants.messageContentType.systemMessageMutualEventSent:
                return StatusMessage.ContentType.SystemMessageMutualEventSent;
            case Constants.messageContentType.systemMessageMutualEventAccepted:
                return StatusMessage.ContentType.SystemMessageMutualEventAccepted;
            case Constants.messageContentType.systemMessageMutualEventRemoved:
                return StatusMessage.ContentType.SystemMessageMutualEventRemoved;
            case Constants.messageContentType.fetchMoreMessagesButton:
            case Constants.messageContentType.chatIdentifier:
            case Constants.messageContentType.unknownContentType:
            case Constants.messageContentType.statusType:
            case Constants.messageContentType.systemMessagePrivateGroupType:
            case Constants.messageContentType.gapType:
            default:
                return StatusMessage.ContentType.Unknown;
            }
        }

        function convertOutgoingStatus(value) {
            switch (value) {
            case Constants.messageOutgoingStatus.sending:
                return StatusMessage.OutgoingStatus.Sending
            case Constants.messageOutgoingStatus.delivered:
                return StatusMessage.OutgoingStatus.Delivered
            case Constants.messageOutgoingStatus.expired:
                return StatusMessage.OutgoingStatus.Expired
            case Constants.messageOutgoingStatus.failedResending:
                return StatusMessage.OutgoingStatus.FailedResending
            case Constants.messageOutgoingStatus.sent:
            default:
                return StatusMessage.OutgoingStatus.Sent
            }
        }

        function isAbove(windowY, winH, popupH) {
            const spaceAbove = windowY
            const spaceBelow = winH - windowY

            // plenty of room below → place below
            if (popupH <= spaceBelow) return false
             // no room below but fits above → place above
            if (popupH <= spaceAbove) return true
            // otherwise pick the side with more space
            return spaceAbove > spaceBelow
        }

        function addReactionClicked(mouseArea, mouse) {
            if (!d.addReactionAllowed || d.emojiPopupOpened) return

            // Don't use mouseArea as parent, as it will be destroyed right after opening menu
            const point = mouseArea.mapToItem(root, mouse.x, mouse.y)
            const windowY = mouseArea.mapToItem(null, mouse.x, mouse.y).y
            const winH = mouseArea.Window.height
            const messageId = root.messageId

            Global.openEmojiPopup({
                directParent: root,
                closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutside
            }, popup => {
                // a pooled row may show another message by the time the picker is built
                if (root.messageId !== messageId) {
                    popup.close()
                    return
                }
                // Position: put popup next to the click and clamp inside the container
                popup.relativeX = point.x - popup.width
                if (isAbove(windowY, winH, popup.height)) {
                    popup.relativeY = point.y - popup.height - Theme.bigPadding
                } else {
                    popup.relativeY = point.y + Theme.bigPadding
                }
                d.emojiPopup = popup
                d.emojiPopupOpened = true
            })
        }

        function onImageClicked(image, mouse, imageSource, url = "", pos = undefined) {
            switch (mouse.button) {
            case Qt.LeftButton:
            case Qt.NoButton: // touch event
                d.preventVirtualKeyboardOpening()
                Global.openImagePopup(image, url)
                break;
            case Qt.RightButton:
                d.preventVirtualKeyboardOpening()
                Global.openMenu(imageContextMenuComponent, image, { imageSource, url }, pos)
                break;
            }
        }


        // Qt.inputMethod.visible is not reliable in some cases, so the android/ios keyboard
        // visibility is tracked explicitly as a workaround.
        readonly property bool virtualKeyboardVisible: SystemUtils.androidKeyboardVisible
                                                       || SystemUtils.iosKeyboardVisible
                                                       || Qt.inputMethod.visible

        // Qt's Popup/Menu stashes the activeFocusItem on open and restores it on close via
        // an internal forceActiveFocus call. It causes that text edit gains focus and opens
        // virtual keyboard even if it was closed before opening popup/menu. To prevent that
        // behavior, if virtual keyboard is not visible focus is changed to message itself.
        // On close focus is restored to message component, without invoking vkbd.
        function preventVirtualKeyboardOpening() {
            if (!d.virtualKeyboardVisible) {
                root.forceActiveFocus()
            }
        }

        // messageContextMenuComponent lifetime trackers
        property var contextMenu: null
        readonly property bool pendingThread: root.hasThread
                                              && root.messageOutgoingStatus === Constants.messageOutgoingStatus.sending
                                              && root.messageId.startsWith("pending-")
        property bool contextMenuClosesOnHoverExit: false
        property bool contextMenuOpenedFromHover: false
        property bool contextMenuHovered: false
        property var contextMenuHoverAnchor: null
        property bool messageHovered: false

        // The list moves under the pointer - a drag, a flick, or a WindowedView
        // wheel glide, which is no movement to Flickable. Hovering a message then
        // is the scroll's doing, not the user's.
        readonly property bool listScrolling: (root.chatLogView?.moving ?? false)
                                              || (root.chatLogView?.wheelScrolling ?? false)

        // Hover stays off a little past the end of a scroll. Wheel notches come
        // as separate glides with short gaps between them, and so can quick
        // flicks - re-enabled at once, the message under the pointer would
        // highlight and pop up its menu in every gap.
        readonly property int hoverResumeDelay: 300
        readonly property bool hoverSuppressed: d.listScrolling || d.hoverResumeTimer.running

        readonly property Timer hoverResumeTimer: Timer {
            interval: d.hoverResumeDelay
        }

        // Off at once, back after the delay. A hover menu stays where it was
        // opened while the content moves on, so it goes the moment scrolling
        // starts rather than after the hover-exit delay. A menu the user opened
        // themselves is left alone.
        onListScrollingChanged: {
            if (!d.listScrolling) {
                d.hoverResumeTimer.restart()
                return
            }

            d.hoverResumeTimer.stop()

            if (d.contextMenuOpenedFromHover)
                d.contextMenu?.close()
        }

        readonly property var _contextMenuConn: Connections {
            target: root?.chatLogView ?? null
            function onMovementEnded() {
                // prevent spurios context menus coming from the Flickable, at the end of the move/drag operations
                d.contextMenu?.close() // will run destruction/cleanup
            }
        }

        // In portrait mode, StatusSectionLayout doesn't unload the left/center/right panels when
        // swiping between them: it slides all three horizontally inside a shared SwipeView, so
        // chatLogView (and this delegate) stay alive and "visible" throughout, only their actual
        // screen position moves. This walks the ancestor chain summing up every "x", to detect
        // that slide reactively (and only that slide: normal vertical list scrolling only ever
        // touches "y"). This lets the menu close itself without any app-wide signal.
        //
        // Note: this can NOT be written as root.chatLogView.mapToItem(null, 0, 0).x — mapToItem()
        // computes the position through the private transform node, bypassing the QML property
        // system, so a binding built on it never re-evaluates even though the returned value does
        // change from call to call (verified against Qt 6.11). Touching ".x"/".parent" directly at
        // every level, on the other hand, goes through the meta-object system, so the binding
        // engine's dependency capture kicks in and the property correctly re-evaluates on every
        // ancestor's move, however many levels up the chain it happens to be.
        readonly property real _chatLogViewAncestorXTrace: {
            let sum = 0
            let p = root?.chatLogView ?? null
            while (p) {
                sum += p.x
                p = p.parent
            }
            return sum
        }
        on_ChatLogViewAncestorXTraceChanged: contextMenu?.close() // will run destruction/cleanup
    }

    Timer {
        id: hoverMessageContextMenuCloseTimer
        // Keep the hover menu alive while the pointer moves from the message to the popup.
        interval: 350
        onTriggered: {
            if (d.contextMenuClosesOnHoverExit && d.contextMenu?.opened && !d.contextMenu.openExpanded && !d.contextMenu.expanded && !d.messageHovered && !d.contextMenuHovered)
                d.contextMenu.close()
        }
    }


    Connections {
        target: d.emojiPopup

        function onEmojiSelected(text: string, atCursor: bool, hexcode: string) {
            root.emojiReactionToggled(root.messageId, hexcode)
        }
        function onClosed() {
            // Debounce so that the popup doesn't immediately reopen when clicking the button
            d.emojiPopup = null
            Backpressure.debounce(root, 100, () => { d.emojiPopupOpened = false })()
        }
    }

    Connections {
        target: StatusSharedUpdateTimer
        enabled: d.followsClock
        function onTriggered() {
            d.timeNow = Date.now()
        }
    }

    Component {
        id: emptyComponent

        Item {
            implicitHeight: 50
        }
    }

    Component {
        id: gapComponent
        GapComponent {
            gapFrom: root.gapFrom
            gapTo: root.gapTo
            onClicked: {
                root.messageStore?.fillGaps(root.messageId)
                root.visible = false;
                root.height = 0;
            }
        }
    }

    Component {
        id: channelIdentifierComponent
        ChannelIdentifierView {
            id: channelIdentifier
            chatName: root.senderDisplayName
            chatId: root.messageStore ? root.messageStore.getChatId() : ""
            chatType: root.messageStore ? root.messageStore.chatType : Constants.chatType.unknown
            isSelfChat: channelIdentifier.chatType === Constants.chatType.oneToOne
                        && root.myPublicKey !== "" && channelIdentifier.chatId === root.myPublicKey
            chatColor: root.messageStore ? root.messageStore.chatColor : ""
            chatEmoji: root.channelEmoji
            amIChatAdmin: root.amIChatAdmin
            chatIcon: {
                if (root.messageStore &&
                        root.messageStore.chatType === Constants.chatType.privateGroupChat &&
                        root.messageStore.chatIcon !== "") {
                    return root.messageStore.chatIcon
                }
                return root.senderIcon
            }
        }
    }

    Component {
        id: systemMessageGroupComponent

        StyledText {
            wrapMode: Text.Wrap

            readonly property string systemMessageText: MarkdownUtils.singleLineHtml(root.unparsedText,
                                                                                    root.mentionsMap, font)
            text: {
                return `<html>`+
                        `<head>`+
                        `<style type="text/css">`+
                        `a {`+
                        `color: ${Theme.palette.textColor};`+
                        `text-decoration: none;`+
                        `}`+
                        `</style>`+
                        `</head>`+
                        `<body>`+
                        `${systemMessageText}`+
                        `</body>`+
                        `</html>`;
            }
            color: Theme.palette.secondaryText
            font.pixelSize: Theme.secondaryTextFontSize
            // sized by the Loader - see systemMessagePinnedMessageComponent
            leftPadding: 60
            rightPadding: 60
            horizontalAlignment: Text.AlignHCenter
            textFormat: Text.RichText
            topPadding: root.prevMessageIndex === 1 ? Theme.bigPadding : 0
        }
    }

    Component{
        id: systemMessageMutualEventComponent

        StyledText {
            property var chatContactModelEntry: ContactModelEntry {
                publicKey: root.chatId
                contactsModel: root.rootStore?.contactsModel ?? null
                onPopulateContactDetailsRequested: root.rootStore?.populateContactDetailsRequested(root.chatId)
            }

            text: {
                var displayName = root.amISender ? chatContactModelEntry.contactDetails.displayName : root.senderDisplayName
                switch (root.messageContentType) {
                    case Constants.messageContentType.systemMessageMutualEventSent:
                        return root.amISender ?
                            qsTr("You sent a contact request to %1").arg(displayName) :
                            qsTr("%1 sent you a contact request").arg(displayName)
                    case Constants.messageContentType.systemMessageMutualEventAccepted:
                        return root.amISender ?
                            qsTr("You accepted %1's contact request").arg(displayName) :
                            qsTr("%1 accepted your contact request").arg(displayName)
                    case Constants.messageContentType.systemMessageMutualEventRemoved:
                        return root.amISender ?
                            qsTr("You removed %1 as a contact").arg(displayName) :
                            qsTr("%1 removed you as a contact").arg(displayName)
                    default:
                        return ""
                }
            }
            color: Theme.palette.secondaryText
            font.pixelSize: Theme.secondaryTextFontSize
            width: parent.width - 120
            horizontalAlignment: Text.AlignHCenter
            anchors.left: parent.left
            anchors.right: parent.right
            textFormat: Text.RichText
            topPadding: root.prevMessageIndex === 1 ? Theme.bigPadding : 0
            wrapMode: Text.Wrap
        }
    }

    Component {
        id: systemMessagePinnedMessageComponent

        StatusBaseText {
            // No width of its own: the Loader sizes its item, and one derived
            // from the Loader's would feed back into it while the Loader has
            // no width yet. The side margins are padding instead.
            leftPadding: 60
            rightPadding: 60
            horizontalAlignment: Text.AlignHCenter
            text: qsTr("%1 pinned a message").arg(root.senderDisplayName)
            color: Theme.palette.directColor3
            font.family: Fonts.baseFont.family
            font.pixelSize: Theme.primaryTextFontSize
            textFormat: Text.RichText
            wrapMode: Text.Wrap
            topPadding: root.prevMessageIndex === 1 ? Theme.bigPadding : 0
        }
    }

    Component {
        id: deletedMessageComponent

        ColumnLayout {

            RowLayout {
                id: deletedMessage
                height: 40
                Layout.fillWidth: true
                Layout.topMargin: Theme.halfPadding
                Layout.bottomMargin: Theme.halfPadding
                Layout.leftMargin: Theme.padding + root.extraLeftPadding
                Layout.rightMargin: Theme.padding
                spacing: Theme.halfPadding

                readonly property int smartIconSize: 20
                readonly property int colorId: root.deletedByContactColorId
                readonly property var messageDetails: StatusMessageDetails {
                    sender.profileImage {
                        width: deletedMessage.smartIconSize
                        height: deletedMessage.smartIconSize
                        assetSettings: StatusAssetSettings {
                            width: deletedMessage.smartIconSize
                            height: deletedMessage.smartIconSize
                            name: root.deletedByContactIcon || ""
                            isLetterIdenticon: name === ""
                            imgIsIdenticon: false
                            charactersLen: 1
                            color: root.Theme.palette.userCustomizationColors[deletedMessage.colorId]
                            letterSize: 14
                        }

                        name: root.deletedByContactIcon || ""
                        pubkey: root.deletedBy
                        color: root.Theme.palette.userCustomizationColors[deletedMessage.colorId]
                    }
                }

                Rectangle {
                    Layout.preferredWidth: deletedMessage.height
                    Layout.preferredHeight: deletedMessage.height

                    radius: width / 2
                    color: Theme.palette.dangerColor3
                    Layout.alignment: Qt.AlignVCenter

                    StatusIcon {
                        anchors.centerIn: parent
                        width: 24
                        height: 24
                        icon: "delete"
                        color: Theme.palette.dangerColor1
                    }
                }

                StatusSmartIdenticon {
                    id: profileImage
                    Layout.preferredWidth: deletedMessage.smartIconSize
                    Layout.preferredHeight: deletedMessage.smartIconSize
                    Layout.alignment: Qt.AlignVCenter
                    visible: true
                    name: root.deletedByContactDisplayName
                    asset: deletedMessage.messageDetails.sender.profileImage.assetSettings
                }

                StatusBaseText {
                    text: qsTr("<b>%1</b> deleted this message").arg(root.deletedByContactDisplayName)
                    Layout.alignment: Qt.AlignVCenter
                    Layout.fillWidth: true
                    Layout.maximumWidth: implicitWidth
                    elide: Text.ElideRight
                }

                StatusTimeStampLabel {
                    Layout.alignment: Qt.AlignVCenter
                    Layout.fillWidth: false

                    timestamp: root.messageTimestamp
                }
            }
        }
    }

    Component {
        id: messageComponent

        ColumnLayout {
            spacing: 0

            // Pinned to the hosting Loader: unanchored, the layout follows message
            // content implicit-width echoes and layout hosts re-polish forever.
            width: root.width

            function startMessageFoundAnimation() {
                delegate.startMessageFoundAnimation();
            }

            function stopMessageFoundAnimation() {
                delegate.stopMessageFoundAnimation()
            }

            function navigationCenter() {
                return delegate.mapToItem(root, 0, delegate.height / 2).y
            }

            StatusDateGroupLabel {
                id: dateGroupLabel
                Layout.fillWidth: true
                Layout.topMargin: Theme.padding
                Layout.bottomMargin: Theme.padding
                messageTimestamp: root.messageTimestamp
                previousMessageTimestamp: root.prevMessageIndex === -1 ? 0 : root.prevMessageTimestamp
                visible: text !== "" && !root.isInPinnedPopup && !root.isViewMemberMessagesePopup
            }

            StatusMessage {
                id: delegate

                // Only rows whose text can carry a Status link pay for the resolver.
                Loader {
                    id: inlineLinkResolver
                    readonly property var links: item?.links ?? d.noInlineLinks
                    function activateLink(url) { return item?.activateLink(url, root) ?? false }
                    active: d.mayHaveInlineLinks
                    sourceComponent: MessageStoreLinkResolver {
                        urls: Utils.bareStatusUrls(details.textSegments)
                        messageStore: root.messageStore
                        contactsModel: root.rootStore?.contactsModel ?? null
                        previewModel: root.linkPreviewModel
                    }
                }

                // The quoted message's links, resolved apart from the message's own:
                // they don't decide which of its link previews show.
                Loader {
                    id: quoteLinkResolver
                    readonly property var links: item?.links ?? d.noInlineLinks
                    active: delegate.showReply && d.quoteMayHaveInlineLinks
                    sourceComponent: MessageStoreLinkResolver {
                        urls: Utils.bareStatusUrls(delegate.replyDetails.textSegments)
                        messageStore: root.messageStore
                        contactsModel: root.rootStore?.contactsModel ?? null
                    }
                }

                textAppearance: root.textAppearance
                previewAppearance: root.previewAppearance
                headerServices: root.messageHeaderServices
                Layout.fillWidth: true
                Layout.topMargin: showHeader && !root.isInPinnedPopup ? 2 : 0
                Layout.bottomMargin: !root.isInPinnedPopup ? 2 : 0

                readonly property int contentType: d.hideThreadRootImages ? StatusMessage.ContentType.Text
                                                                          : d.convertContentType(root.messageContentType)
                readonly property bool hideQuickActions: {
                    return root.isChatBlocked ||
                                  root.placeholderMessage ||
                                  d.pendingThread ||
                                  root.isInPinnedPopup ||
                                  root.editModeOn ||
                                      !root.joined
                }

                pinnedMsgInfoText: root.isDiscordMessage ? qsTr("Pinned") : qsTr("Pinned by")
                messageId: root.messageId
                timestamp: root.messageTimestamp
                editMode: root.editModeOn
                isAReply: root.responseToMessageWithId !== ""
                isEdited: root.isEdited
                hasMention: root.hasMention
                isPinned: !root.isThreadView && root.pinnedMessage
                pinnedBy: {
                    if (!root.pinnedMessage || root.isDiscordMessage || !root.messagePinnedByContactEntryLoader.active)
                        return ""
                    const contact = root.messagePinnedByContactEntryLoader.item.contactDetails
                    return ProfileUtils.displayName(contact.localNickname, contact.name, contact.displayName, contact.alias)
                }
                isInPinnedPopup: root.isInPinnedPopup
                outgoingStatus: d.isExpired ? StatusMessage.OutgoingStatus.Expired
                                            : d.convertOutgoingStatus(root.messageOutgoingStatus)

                resendError: root.resendError
                messageAttachmentComponent: d.showThreadCard ? threadCardComponent : null
                reactionsModel: root.reactionsModel
                maxEmojiReactionsPerMessage: Constants.maxEmojiReactionsPerMessage
                linkPreviewModel: root.linkPreviewModel
                paymentRequestModel: root.paymentRequestModel
                gifLinks: root.gifLinks

                showHeader: d.showThreadCard || root.shouldRepeatHeader ||
                            dateGroupLabel.visible || isAReply ||
                            root.prevMessageContentType === Constants.messageContentType.systemMessagePrivateGroupType ||
                            root.prevMessageContentType === Constants.messageContentType.systemMessagePinnedMessage ||
                            root.prevMessageContentType === Constants.messageContentType.systemMessageMutualEventSent ||
                            root.prevMessageContentType === Constants.messageContentType.systemMessageMutualEventAccepted ||
                            root.prevMessageContentType === Constants.messageContentType.systemMessageMutualEventRemoved ||
                            root.prevMessageContentType === Constants.messageContentType.bridgeMessageType ||
                            // bridged messages share the relaying account's senderId
                            root.isBridgeMessage ||
                            root.senderId !== root.prevMessageSenderId || root.prevMessageDeleted
                isActiveMessage: d.isMessageActive
                // The hover menu sits outside the message: stay highlighted while it is open.
                highlighted: d.contextMenuOpenedFromHover
                leftPadding: root.extraLeftPadding
                topPadding: showHeader ? Theme.halfPadding : 0
                bottomPadding: showHeader && d.nextMessageHasHeader ? Theme.halfPadding : 2
                disableHover: root.disableHover ||
                              (delegate.hideQuickActions && !d.addReactionAllowed) ||
                              d.hoverSuppressed

                disableEmojis: d.pendingThread || !d.addReactionAllowed
                hideMessage: d.hideMessage
                linkAddressAndEnsName: root.sendViaPersonalChatEnabled
                disabledTooltipText: root.disabledTooltipText

                overrideBackground: root.placeholderMessage
                profileClickable: !root.isDiscordMessage
                messageAttachments: root.messageAttachments

                onImageClicked: (image, mouse, imageSource, pos) => {
                    d.onImageClicked(image, mouse, imageSource, "", pos)
                }

                onLinkActivated: link => {
                    if (link.startsWith(Constants.sendViaChatPrefix)) {
                        const addressOrEns = link.replace(Constants.sendViaChatPrefix, "");
                        root.sendViaPersonalChatRequested(addressOrEns)
                        return
                    }
                    if (link.startsWith('//')) {
                        const pubkey = link.replace("//", "");
                        Global.openProfilePopup(pubkey)
                        return
                    }
                    if (link.startsWith('#')) {
                        root.rootStore?.chatCommunitySectionModule.switchToChannel(link.replace("#", ""))
                        return
                    }

                    if (inlineLinkResolver.activateLink(link))
                        return

                    const linkPreviewType = root.linkPreviewModel?.getLinkPreviewType(link)
                        ?? Constants.LinkPreviewType.NoPreview

                    if (linkPreviewType === Constants.LinkPreviewType.Standard || !Utils.isStatusDeepLink(link)) {
                        Global.requestOpenLink(link)
                        return
                    }

                    Global.activateDeepLink(link)
                }

                onProfilePictureClicked: (sender, mouse) => root.openProfileContextMenu(mouse.x, mouse.y)
                onReplyProfileClicked: (sender, mouse) => root.openProfileContextMenu(mouse.x, mouse.y, true)
                onReplyMessageClicked: (mouse) => root.messageStore.messageModule.jumpToMessage(root.responseToMessageWithId)
                onSenderNameClicked: (sender) => root.openProfileContextMenu(sender.x, sender.y)

                onToggleReactionClicked: (hexcode) => {
                    if (!d.addReactionAllowed)
                        return

                    if (!root.messageStore) {
                        console.error("Reaction can not be toggled, message store is not valid")
                        return
                    }

                    root.emojiReactionToggled(root.messageId, hexcode)
                }

                onAddReactionClicked: (sender, mouse) => {
                    d.addReactionClicked(sender, mouse)
                }

                onStickerClicked: root.openStickerPackPopup(root.stickerPack)

                onResendClicked: {
                    d.resentAt = Date.now()
                    root.messageStore.resendMessage(root.messageId)
                }

                onHoverChanged: function(messageId, hovered) {
                    d.messageHovered = hovered
                    if (hovered) {
                        if (delegate.hideQuickActions || root.isViewMemberMessagesePopup)
                            return

                        if (d.contextMenu?.opened && d.contextMenuOpenedFromHover && d.contextMenuHoverAnchor === delegate)
                            return

                        d.contextMenu?.close()
                        d.contextMenuHoverAnchor = delegate
                        root.openMessageContextMenu(delegate, Qt.point(0, 0), delegate.selectedText, {
                                                        positionProvider: contextMenu => {
                                                            if (!root.item || !contextMenu)
                                                                return Qt.point(0, 0)

                                                            const menuWidth = contextMenu.width
                                                            const menuHeight = contextMenu.implicitHeight
                                                            const x = Math.max(0, delegate.width - menuWidth - Theme.padding)
                                                            const pos = delegate.mapToItem(root.item, x, -menuHeight + 1)

                                                            // Prevent the hover menu from overlapping the chat header.
                                                            if (root.chatLogView) {
                                                                const listTop = root.chatLogView.mapToItem(root.item, 0, 0).y
                                                                if (pos.y < listTop)
                                                                    return Qt.point(pos.x, listTop)
                                                            }
                                                            return pos
                                                        },
                                                        closeOnHoverExit: true
                                                    })
                        return
                    }
                    hoverMessageContextMenuCloseTimer.restart()
                }

                StatusSecondaryActionHandler {
                    onTriggered: (pos, source) => {
                        const openCollapsed = source === StatusSecondaryActionHandler.LongPress
                        root.openMessageContextMenu(delegate,
                                                    pos,
                                                    delegate.selectedText,
                                                    {
                                                        openExpanded: !openCollapsed,
                                                        deferCloseOnPressOutside: openCollapsed
                                                    })
                    }
                }

                messageDetails: StatusMessageDetails {
                    id: details
                    contentType: delegate.contentType
                    messageOriginInfo: {
                        if (root.isDiscordMessage)  {
                            return qsTr("Imported from discord")
                        } else if (root.isBridgeMessage) {
                            return qsTr("Bridged from %1").arg(Utils.bridgeDisplayName(root.bridgeName))
                        }
                        return ""
                    }
                    unparsedText: d.hideThreadRootImages && !root.unparsedText
                                  ? d.threadRootImageLabel
                                  : d.gifOnlyMessage ? "" : root.unparsedText
                    mentionsMap: root.mentionsMap
                    inlineLinks: inlineLinkResolver.links
                    messageContent: {
                        switch (delegate.contentType)
                        {
                        case StatusMessage.ContentType.Sticker:
                            return root.sticker;
                        case StatusMessage.ContentType.Image:
                            return root.messageImage;
                        }
                        if (root.isDiscordMessage && root.messageImage != "") {
                            return root.messageImage
                        }
                        return "";
                    }
                    messageContentFormat: delegate.contentType === StatusMessage.ContentType.Image ? root.messageImageFormat : ""
                    album: root.album
                    albumCount: root.albumCount

                    amISender: root.amISender
                    sender.id: root.senderIsEnsVerified ? "" : root.compressedKey
                    sender.displayName: root.senderDisplayName
                    sender.usesDefaultName: root.usesDefaultName
                    sender.secondaryName: root.senderOptionalName
                    sender.isEnsVerified: root.isBridgeMessage ? false : root.senderIsEnsVerified
                    sender.isContact: root.isBridgeMessage ? false : root.senderIsAdded
                    sender.trustIndicator: root.isBridgeMessage ? StatusContactVerificationIcons.TrustedType.None: root.senderTrustStatus
                    sender.profileImage {
                        width: 40
                        height: 40
                        name: root.senderIcon || ""
                        pubkey: root.senderId
                        color: root.Theme.palette.userCustomizationColors[root.senderColorId]
                    }
                    sender.badgeImage: Assets.svg(Utils.bridgeBadgeAsset(root.bridgeName))
                }

                replyDetails: StatusMessageDetails {
                    textSegmentsEnabled: delegate.showReply && contentType !== StatusMessage.ContentType.Sticker
                    isEdited: root.quotedMessageEdited
                    messageContent: root.quotedMessageContent

                    unparsedText: {
                        if (messageDeleted)
                            return qsTr("Message deleted")
                        if (!root.quotedMessageUnparsedText && !root.quotedMessageFrom)
                            return qsTr("Unknown message. Trying to recover it")
                        if (Utils.isGifOnlyText(root.quotedMessageUnparsedText))
                            return qsTr("GIF")
                        return root.quotedMessageUnparsedText
                    }
                    mentionsMap: root.mentionsMap
                    inlineLinks: quoteLinkResolver.links
                    album: root.quotedMessageAlbumMessageImages
                           ? root.quotedMessageAlbumMessageImages.split(" ") : []
                    albumCount: root.quotedMessageAlbumImagesCount
                    messageDeleted: root.quotedMessageDeleted
                    contentType: d.convertContentType(root.quotedMessageContentType)
                    amISender: root.quotedMessageFrom === root.myPublicKey
                    sender.id: root.quotedMessageFrom
                    sender.isContact: root.quotedMessageAuthorDetailsIsContact
                    sender.displayName: root.quotedMessageAuthorDetailsDisplayName
                    sender.isEnsVerified: root.quotedMessageAuthorDetailsEnsVerified
                    sender.secondaryName: root.quotedMessageAuthorDetailsName
                    sender.profileImage {
                        width: 20
                        height: 20
                        name: root.quotedMessageAuthorDetailsThumbnailImage
                        assetSettings.isImage: root.quotedMessageAuthorDetailsThumbnailImage
                        pubkey: sender.id
                        color: root.Theme.palette.userCustomizationColors[root.quotedMessageAuthorColorId]
                    }
                }

                linksComponent: Component {
                    LinksMessageView {
                        id: linksMessageView

                        inlineLinks: inlineLinkResolver.links
                        standaloneUrl: Utils.standaloneStatusUrl(details.textSegments)

                        linkPreviewModel: root.linkPreviewModel
                        gifLinks: root.gifLinks
                        senderName: root.senderDisplayName
                        senderThumbnailImage: root.senderIcon || ""
                        senderColorId: root.senderColorId
                        paymentRequestModel: root.paymentRequestModel
                        playAnimations: root.Window.active && (root.messageStore?.isChatActive ?? false)
                        isOnline: root.messageStore?.isOnline ?? true
                        highlightLink: delegate.hoveredLink
                        areTestNetworksEnabled: root.areTestNetworksEnabled
                        formatBalance: root.formatBalance
                        onImageClicked: (image, mouse, imageSource, url) => {
                            d.onImageClicked(image, mouse, imageSource, url)
                        }
                        onOpenContextMenu: (item, url, domain) => {
                            Global.openMenu(imageContextMenuComponent, item, { url: url, domain: domain })
                        }
                        onHoveredLinkChanged: delegate.highlightedLink = linksMessageView.hoveredLink
                        gifUnfurlingEnabled: root.gifUnfurlingEnabled
                        onSetGifUnfurlingEnabled: localAccountSettings.gifUnfurlingEnabled = true
                        canAskToUnfurlGifs: !root.neverAskAboutUnfurlingAgain
                        onSetNeverAskAboutUnfurlingAgain: neverAskAgain => root.setNeverAskAboutUnfurlingAgain(neverAskAgain)
                        onPaymentRequestClicked: (index) => {
                            const request = StatusQUtils.ModelUtils.get(paymentRequestModel, index)
                            root.tokenPaymentRequested(request.receiver, request.tokenKey, request.amount)
                        }

                        // The links view survives a rebind, so the local-data fetch
                        // must follow the message id, not the creation moment.
                        readonly property string previewsMessageId: root.messageId
                        onPreviewsMessageIdChanged: forceLocalPreviewData()
                        Component.onCompleted: forceLocalPreviewData()

                        function forceLocalPreviewData() {
                            root.messageStore?.messageModule?.forceLinkPreviewsLocalData(previewsMessageId)
                        }
                    }
                }

                invitationComponent: Component {
                    InvitationBubbleView {
                        store: root.rootStore
                        communityId: root.communityId

                        onSpectateCommunityRequested: (communityId) => {
                            root.spectateCommunityRequested(communityId)
                        }
                    }
                }
            }

            Component {
                id: threadCardComponent

                Item {
                    implicitHeight: threadCard.implicitHeight
                    readonly property real connectorY: threadCard.y + threadCard.connectorY

                    ThreadCard {
                        id: threadCard
                        objectName: "messageThreadSummary"
                        enabled: !d.pendingThread

                        width: Math.min(maximumWidth, parent.width)
                        threadId: root.threadId || root.messageId
                        originalMessageId: root.threadOriginalMessageId || root.messageId
                        title: root.threadTitle
                        threadState: root.threadDeleted ? ThreadCard.State.Deleted : ThreadCard.State.Active
                        amISender: root.myPublicKey !== "" && root.threadLastMessageSenderId === root.myPublicKey
                        deletedMessage: ({
                            sender: {
                                name: root.threadLastMessageSenderName,
                                image: root.threadLastMessageSenderImage,
                                colorId: root.threadLastMessageSenderColorId
                            },
                            timestamp: root.threadLastMessageTimestamp
                        })
                        messagesCount: root.threadMessagesCount
                        muted: root.threadMuted
                        hasUnreadMessages: root.threadHasUnreadMessages
                        notificationCount: root.threadNotificationCount
                        participantsPreviewModel: root.threadParticipantsModel
                        participantsCount: root.threadParticipantsCount
                        lastMessageMentionsMap: root.threadLastMessageMentionsMap
                        lastMessage: ({
                            sender: {
                                name: root.threadLastMessageSenderName,
                                image: root.threadLastMessageSenderImage,
                                colorId: root.threadLastMessageSenderColorId
                            },
                            text: root.threadLastMessageText ||
                                  (d.hideThreadRootImages && root.threadMessagesCount === 1 ? d.threadRootImageLabel : ""),
                            timestamp: root.threadLastMessageTimestamp
                        })
                        onContextMenuRequested: position => {
                            d.contextMenu?.close()
                            threadSummaryMenuLoader.active = true
                            d.contextMenu = threadSummaryMenuLoader.item
                            d.contextMenu.canManage = root.messageStore?.canManageThreadById(threadCard.threadId) ?? false
                            d.contextMenuClosesOnHoverExit = false
                            d.contextMenuOpenedFromHover = false
                            d.contextMenu.popup(threadCard.mapToItem(root, position))
                        }
                        onClicked: (threadId, originalMessageId) =>
                            root.openThread(threadId, root.threadTitle, originalMessageId)
                    }

                    Loader {
                        id: threadSummaryMenuLoader
                        active: false
                        sourceComponent: ThreadContextMenu {
                            id: summaryMenu
                            parent: root
                            objectName: "threadSummaryContextMenu"
                            threadId: threadCard.threadId
                            isMobile: StatusQUtils.Utils.isMobile
                            followed: root.threadFollowed
                            muted: root.threadMuted
                            muteEnabled: !!root.messageStore
                            onMuteRequested: interval => root.messageStore.setThreadMutedById(threadId, interval)
                            onUnmuteRequested: root.messageStore.setThreadMutedById(threadId, Constants.MutingVariations.Unmuted)
                            pinned: false
                            pinEnabled: false
                            threadLinkToCopyShare: ""
                            property bool canManage: false
                            onFollowRequested: root.messageStore.setThreadFollowedById(threadId, true)
                            onUnfollowRequested: root.messageStore.setThreadFollowedById(threadId, false)
                            deleteEnabled: canManage && !root.threadDeleted && !(root.messageStore?.threadDeletePending ?? false)
                            editEnabled: deleteEnabled
                            onDeleteRequested: root.messageStore.deleteThreadById(threadId)
                            onEditNameRequested: root.renameThreadRequested(threadId, root.threadTitle,
                                                                          threadCard.originalMessageId)
                            onClosed: {
                                if (d.contextMenu === summaryMenu)
                                    d.contextMenu = null
                            }
                        }
                    }
                }
            }
        }
    }

    Component {
        id: newMessagesMarkerComponent

        NewMessagesMarker {
            count: root.messageStore?.newMessagesCount ?? 0
            timestamp: root.messageTimestamp
        }
    }

    Component {
        id: imageContextMenuComponent

        ImageContextMenu {
            onClosed: {
                destroy()
            }
        }
    }

    Component {
        id: profileContextMenuComponent
        ProfileContextMenu {
            id: profileContextMenu

            property string pubKey

            onOpenProfileClicked: Global.openProfilePopup(profileContextMenu.pubKey, null)
            onCreateOneToOneChat: () => {
                Global.changeAppSectionBySectionType(Constants.appSection.chat)
                root.rootStore.chatCommunitySectionModule.createOneToOneChat("", profileContextMenu.pubKey, "")
            }
            onReviewContactRequest: Global.openReviewContactRequestPopup(profileContextMenu.pubKey, null)
            onSendContactRequest: Global.openContactRequestPopup(profileContextMenu.pubKey, null)
            onEditNickname: Global.openNicknamePopupRequested(profileContextMenu.pubKey, null)
            onRemoveNickname: root.changeContactNicknameRequest(profileContextMenu.pubKey,
                                                                  "", profileContextMenu.displayName, true)
            onUnblockContact: Global.unblockContactRequested(profileContextMenu.pubKey)
            onMarkAsUntrusted: Global.markAsUntrustedRequested(profileContextMenu.pubKey)
            onRemoveTrustStatus: root.removeTrustStatusRequest(profileContextMenu.pubKey)
            onRemoveContact: Global.removeContactRequested(profileContextMenu.pubKey)
            onBlockContact: Global.blockContactRequested(profileContextMenu.pubKey)
            onRemoveFromGroup: root.rootStore.removeMemberFromGroupChat(profileContextMenu.pubKey)
            onMarkAsTrusted: Global.openMarkAsIDVerifiedPopup(profileContextMenu.pubKey, null)
            onRemoveTrustedMark: Global.openRemoveIDVerificationDialog(profileContextMenu.pubKey, null)

            onOpened: root.setMessageActive(root.messageId, true)
            onClosed: {
                root.setMessageActive(root.messageId, false)
                destroy()
            }
        }
    }
    Component {
        id: messageContextMenuComponent

        MessageContextMenuView {
            id: messageContextMenuView
            emojiReactionLimitReached: root.emojiReactionLimitReached
            emojiModel: root.reactionEmojiModel
            disabledForChat: !root.rootStore.isUserAllowedToSendMessage
            forceEnableEmojiReactions: !root.rootStore.isUserAllowedToSendMessage && d.addReactionAllowed
            messageLinkSharingEnabled: root.messageLinkSharingEnabled
            onPinMessage: root.messageStore.pinMessage(messageContextMenuView.messageId)
            onUnpinMessage: root.messageStore.unpinMessage(messageContextMenuView.messageId)
            onPinnedMessagesLimitReached: {
                if (!root.chatContentModule) {
                    console.warn("error on open pinned messages limit reached from message context menu - chat content module is not set")
                    return
                }
                Global.openPinnedMessagesPopupRequested(root.rootStore,
                                                        root.messageStore,
                                                        root.chatContentModule.pinnedMessagesModel,
                                                        messageContextMenuView.messageId,
                                                        root.chatId)
            }
            onMarkMessageAsUnread: root.messageStore.markMessageAsUnread(messageContextMenuView.messageId)
            onToggleReaction: (hexcode) => root.emojiReactionToggled(root.messageId, hexcode)
            onDeleteMessage: root.messageStore.warnAndDeleteMessage(messageContextMenuView.messageId)
            onEditClicked: root.messageStore.setEditModeOn(messageContextMenuView.messageId)
            onShowReplyArea: (senderId) => {
                root.showReplyArea(messageContextMenuView.messageId, senderId)
            }
            onOpenThread: {
                root.openThread(root.hasThread ? (root.threadId || root.messageId) : "",
                                root.threadTitle, messageContextMenuView.messageId)
            }
            onCopyToClipboard: (text) => {
                ClipboardUtils.setText(text)
            }
            onCopyMessageLink: {
                const url = root.getMessageLinkUrl()
                if (url)
                    ClipboardUtils.setText(url)
            }
            onOpenEmojiPopup: (parent, mouse) => d.addReactionClicked(parent, mouse)
            onHoverChanged: (hovered) => {
                d.contextMenuHovered = hovered
                if (!hovered)
                    hoverMessageContextMenuCloseTimer.restart()
            }
            onOpened: {
                if (!d.contextMenuOpenedFromHover)
                    root.setMessageActive(root.messageId, true)
            }

            onClosed: {
                if (!d.contextMenuOpenedFromHover)
                    root.setMessageActive(root.messageId, false)
                d.contextMenuClosesOnHoverExit = false
                d.contextMenuOpenedFromHover = false
                d.contextMenuHovered = false
                d.contextMenuHoverAnchor = null
                destroy()
            }
        }
    }
}
