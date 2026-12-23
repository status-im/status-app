pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import QtQuick.Controls

import StatusQ
import StatusQ.Core
import StatusQ.Core.Theme
import StatusQ.Core.Utils
import StatusQ.Controls

import QtModelsToolkit

import "./private/statusMessage"

Control {
    id: root

    property ChatTextAppearance textAppearance
    property ChatTextAppearance previewAppearance
    // Shared by every message of a view (or of the app, for pooled rows):
    // the header's appearance, clock, tooltip and resend control. Required, so
    // a message nobody wired fails at creation instead of silently rendering
    // English, unthemed headers without tooltip or Resend.
    required property MessageHeaderServices headerServices

    enum ContentType {
        Unknown = 0,
        Text = 1,
        Emoji = 2,
        Image = 3,
        Sticker = 4,
        Audio = 5, // Not used
        Transaction = 6,
        Invitation = 7,
        DiscordMessage = 8,
        SystemMessagePinnedMessage = 14,
        SystemMessageMutualEventSent = 15,
        SystemMessageMutualEventAccepted = 16,
        SystemMessageMutualEventRemoved = 17,
        BridgeMessage = 18
    }

    enum OutgoingStatus {
        Unknown = 0,
        Sending,
        Sent,
        Delivered,
        Expired,
        FailedResending
    }

    // Content may expose hasContent to collapse this section without unloading it.
    property alias linksComponent: linksLoader.sourceComponent
    property alias invitationComponent: invitationBubbleLoader.sourceComponent

    property string pinnedMsgInfoText: ""

    property string messageAttachments: ""
    property var linkPreviewModel
    property var paymentRequestModel
    property var gifLinks

    property string messageId: ""
    property bool editMode: false
    property bool isAReply: false
    readonly property bool showReply: isAReply &&
                                      messageDetails.contentType !== StatusMessage.ContentType.SystemMessagePinnedMessage &&
                                      messageDetails.contentType !== StatusMessage.ContentType.SystemMessageMutualEventSent &&
                                      messageDetails.contentType !== StatusMessage.ContentType.SystemMessageMutualEventAccepted &&
                                      messageDetails.contentType !== StatusMessage.ContentType.SystemMessageMutualEventRemoved
    property bool isEdited: false

    property bool hasMention: false
    property bool isPinned: false
    property string pinnedBy: ""
    property string resendError: ""
    property int outgoingStatus: StatusMessage.OutgoingStatus.Unknown
    property double timestamp: 0
    property var reactionsModel
    property int maxEmojiReactionsPerMessage

    property bool showHeader: true
    property bool isActiveMessage: false
    // Keeps the message looking hovered (highlight, outgoing status) without affecting hover
    // tracking, e.g. while a menu opened by hovering the message is under the pointer instead.
    property bool highlighted: false
    property bool disableHover: false
    property bool disableEmojis: false
    property color overrideBackgroundColor: "transparent"
    property bool overrideBackground: false
    property bool profileClickable: true
    property bool hideMessage: false
    property bool isInPinnedPopup
    property string highlightedLink: ""
    property string hoveredLink: ""
    property bool linkAddressAndEnsName
    property string disabledTooltipText
    readonly property string selectedText: d.selectedText

    // Optional content rendered below the message body and reactions.
    property Component messageAttachmentComponent

    // When true (default), the text selection is dropped when the message text loses active focus.
    // Set to false to keep the selection while focus temporarily moves elsewhere (e.g. a context menu).
    property bool clearSelectionOnLostFocus: true

    property bool isMobile: Utils.isMobile

    property StatusMessageDetails messageDetails: StatusMessageDetails {}
    property StatusMessageDetails replyDetails: StatusMessageDetails {}

    signal profilePictureClicked(var sender, var mouse)
    signal senderNameClicked(var sender)
    signal replyProfileClicked(var sender, var mouse)
    signal replyMessageClicked(var mouse)

    signal addReactionClicked(var sender, var mouse)
    signal toggleReactionClicked(string hexcode)
    signal imageClicked(var image, var mouse, var imageSource, point pos)
    signal stickerClicked()
    signal resendClicked()

    signal stickerLoaded()
    signal linkActivated(string link)

    signal hoverChanged(string messageId, bool hovered)

    function startMessageFoundAnimation() {
        root.stopMessageFoundAnimation()
        messageFoundAnimation.start()
    }

    function stopMessageFoundAnimation() {
        messageFoundAnimation.stop()
        highlightRect.opacity = 0
        foundAccent.opacity = 0
    }

    onMessageAttachmentsChanged: {
        root.prepareAttachmentsModel()
    }

    function prepareAttachmentsModel() {
        attachmentsModel.clear()
        if (!root.messageAttachments) {
            return
        }
        root.messageAttachments.split(" ").forEach(source => {
            attachmentsModel.append({source})
        })
    }

    HoverHandler {
        acceptedDevices: PointerDevice.TouchScreen
        onHoveredChanged: {
            if (hovered)
                d.touchHoverSuppressed = true
            else if (!root.hovered) // Qt >= 6.12.1 sends no synthesized hover after the tap
                d.touchHoverSuppressed = false
        }
    }

    hoverEnabled: (!root.isActiveMessage && !root.disableHover)
    onHoveredChanged: if (!hovered) d.touchHoverSuppressed = false
    readonly property alias effectiveHovered: d.effectiveHovered

    background: Rectangle {
        color: {
            if (root.overrideBackground)
                return root.overrideBackgroundColor;

            if (root.editMode)
                return Theme.palette.baseColor2;

            if (d.hoveredLook || root.isActiveMessage) {
                if (root.hasMention)
                    return Theme.palette.mentionColor3;
                if (root.isPinned)
                    return Theme.palette.pinColor2;
                return Theme.palette.baseColor2;
            }

            if (root.hasMention)
                return Theme.palette.mentionColor4;
            if (root.isPinned)
                return Theme.palette.pinColor3;
            return "transparent";
        }

        SequentialAnimation {
            id: messageFoundAnimation
            objectName: "messageFoundAnimation"

            ParallelAnimation {
                NumberAnimation {
                    target: highlightRect
                    property: "opacity"
                    to: 1
                    duration: 300
                    easing.type: Easing.InOutSine
                }
                NumberAnimation {
                    target: foundAccent
                    property: "opacity"
                    to: 1
                    duration: 300
                    easing.type: Easing.InOutSine
                }
            }
            NumberAnimation {
                target: highlightRect
                property: "opacity"
                to: 0.35
                duration: 400
                easing.type: Easing.InOutSine
            }
            NumberAnimation {
                target: highlightRect
                property: "opacity"
                to: 0.8
                duration: 300
                easing.type: Easing.InOutSine
            }
            PauseAnimation {
                duration: 2000
            }
            ParallelAnimation {
                NumberAnimation {
                    target: highlightRect
                    property: "opacity"
                    to: 0
                    duration: 1000
                    easing.type: Easing.InOutSine
                }
                NumberAnimation {
                    target: foundAccent
                    property: "opacity"
                    to: 0
                    duration: 1000
                    easing.type: Easing.InOutSine
                }
            }
        }

        Rectangle {
            id: highlightRect
            objectName: "highlightRect"
            anchors.fill: parent
            opacity: 0
            visible: opacity > 0.001
            color: Theme.palette.messageHighlightColor
        }

        Rectangle {
            anchors {
                top: parent.top
                bottom: parent.bottom
                left: parent.left
            }
            width: 2
            visible: root.isPinned || root.hasMention
            color: root.hasMention ? Theme.palette.mentionColor1 : root.isPinned ? Theme.palette.pinColor1
                                                                                 : "transparent" // not visible really
        }

        Rectangle {
            id: foundAccent
            objectName: "foundAccent"
            anchors {
                top: parent.top
                bottom: parent.bottom
                left: parent.left
            }
            width: 4
            opacity: 0
            visible: opacity > 0.001
            color: Theme.palette.primaryColor1
        }
    }

    contentItem: Item {

        implicitWidth: messageLayout.implicitWidth
        implicitHeight: messageLayout.implicitHeight

        ColumnLayout {
            id: messageLayout
            anchors.fill: parent
            spacing: 2

            Loader {
                Layout.fillWidth: true
                active: root.showReply

                visible: active
                sourceComponent: StatusMessageReply {
                    appearance: root.previewAppearance
                    objectName: "StatusMessage_replyDetails"
                    isMobile: root.isMobile
                    replyDetails: root.replyDetails
                    profileClickable: root.profileClickable
                    onReplyProfileClicked: (sender, mouse) => root.replyProfileClicked(sender, mouse)
                    onMessageClicked: mouse => root.replyMessageClicked(mouse)
                }
            }

            RowLayout {
                id: messageRow

                Layout.fillWidth: true
                Layout.leftMargin: Theme.padding
                Layout.rightMargin: Theme.padding
                spacing: Theme.halfPadding

                Item {
                    id: messageRail

                    Layout.alignment: Qt.AlignTop
                    Layout.preferredWidth: root.messageDetails.sender.profileImage.assetSettings.width
                    Layout.fillHeight: true

                    StatusUserImage {
                        id: profileImage
                        objectName: "messageProfileImage"
                        width: imageWidth
                        height: imageHeight
                        anchors.top: parent.top
                        anchors.horizontalCenter: parent.horizontalCenter
                        // The avatar stack (identicon/image + mask effect) is one
                        // of the heaviest parts of a row; incubate it off the
                        // creation path behind a fixed-size skeleton.
                        asynchronous: true
                        active: root.showHeader
                        visible: active
                        name: root.messageDetails.sender.displayName
                        usesDefaultName: root.messageDetails.sender.usesDefaultName
                        userColor: root.messageDetails.sender.profileImage.assetSettings.color
                        image: root.messageDetails.sender.profileImage.assetSettings.name
                        interactive: true
                        imageWidth: root.messageDetails.sender.profileImage.assetSettings.width
                        imageHeight: root.messageDetails.sender.profileImage.assetSettings.height
                        isBridgedAccount: root.messageDetails.contentType === StatusMessage.ContentType.BridgeMessage
                        bridgeBadgeImage: root.messageDetails.sender.badgeImage || Assets.svg("bridge")
                        onClicked: (mouse) => root.profilePictureClicked(this, mouse)

                        // static on purpose: a shimmer per message row costs an animator and a draw call each
                        Rectangle {
                            objectName: "avatarLoadingSkeleton"
                            anchors.fill: parent
                            radius: width / 2
                            color: Theme.palette.statusLoadingHighlight
                            visible: profileImage.active && profileImage.status !== Loader.Ready
                        }
                    }
                }

                ColumnLayout {
                    id: messageContentColumn

                    spacing: 2
                    Layout.alignment: Qt.AlignTop
                    Layout.fillWidth: true

                    StatusPinMessageDetails {
                        Layout.maximumWidth: parent.width
                        active: root.isPinned
                        visible: active
                        pinnedMsgInfoText: root.pinnedMsgInfoText
                        pinnedBy: root.pinnedBy
                    }
                    Loader {
                        Layout.fillWidth: true
                        active: root.showHeader
                        visible: active
                        sourceComponent: MessageHeaderItem {
                            objectName: "StatusMessage_header"
                            services: root.headerServices
                            // One snapshot of every input. A rebind may
                            // re-evaluate it per changed input, but the header
                            // ignores equal ones and prepares once per polish.
                            // tertiaryDetail stays unset and falls back to
                            // senderId; an empty id (ENS) hides it.
                            headerData: ({
                                senderId: root.messageDetails.sender.id,
                                displayName: root.messageDetails.sender.displayName,
                                secondaryName: root.messageDetails.sender.secondaryName,
                                isContact: root.messageDetails.sender.isContact,
                                trustIndicator: root.messageDetails.sender.trustIndicator,
                                amISender: root.messageDetails.amISender,
                                messageOriginInfo: root.messageDetails.messageOriginInfo,
                                resendError: root.messageDetails.amISender ? root.resendError : "",
                                timestamp: root.timestamp,
                                outgoingStatus: root.outgoingStatus
                            })
                            displayNameClickable: root.profileClickable
                            isMobile: root.isMobile
                            showOutgoingStatusLabel: d.hoveredLook && !root.isInPinnedPopup
                            onClicked: (sender) => root.senderNameClicked(sender)
                            onResendClicked: root.resendClicked()
                        }
                    }
                    Loader {
                        Layout.fillWidth: true
                        Layout.rightMargin: d.textRightMargin
                        active: (!!root.messageDetails.unparsedText && !root.hideMessage
                                 && ((root.messageDetails.contentType === StatusMessage.ContentType.Text) ||
                                     (root.messageDetails.contentType === StatusMessage.ContentType.Emoji) ||
                                     (root.messageDetails.contentType === StatusMessage.ContentType.DiscordMessage) ||
                                     (root.messageDetails.contentType === StatusMessage.ContentType.Invitation) ||
                                     (root.messageDetails.contentType === StatusMessage.ContentType.BridgeMessage)))
                        visible: active
                        sourceComponent: StatusTextMessageCommon {}
                    }
                    Loader {
                        active: root.messageDetails.contentType === StatusMessage.ContentType.Image
                        visible: active
                        Layout.fillWidth: true

                        sourceComponent: Column {
                            id: imagesColumn
                            spacing: Theme.halfPadding
                            Loader {
                                active: root.messageDetails.unparsedText !== ""
                                anchors.left: parent.left
                                anchors.right: parent.right
                                anchors.rightMargin: d.textRightMargin
                                visible: active
                                sourceComponent: StatusTextMessageCommon {}
                            }

                            Loader {
                                active: true
                                sourceComponent: StatusMessageImageAlbum {
                                    objectName: "StatusMessage_imageAlbum"
                                    readonly property int effectiveAlbumCount: Math.max(1, root.messageDetails.albumCount)

                                    // Deliberately no `width: messageLayout.width`: the Loader mirrors it
                                    // back as implicitWidth, which livelocks QQuickLayout hosts.
                                    album: root.messageDetails.albumCount > 0 ? root.messageDetails.album : [root.messageDetails.messageContent]
                                    albumCount: effectiveAlbumCount
                                    singleImageFormat: root.messageDetails.messageContentFormat
                                    imageWidth: Math.max(1, Math.min((messageLayout.width - spacing * (effectiveAlbumCount - 1)) / effectiveAlbumCount, 144))
                                    shapeType: StatusImageMessage.ShapeType.LEFT_ROUNDED
                                    onImageClicked: (image, mouse, imageSource, pos) => root.imageClicked(image, mouse, imageSource, pos)
                                }
                            }
                        }
                    }

                    Loader {
                        active: root.messageAttachments
                        visible: active
                        sourceComponent: Column {
                            spacing: 4
                            Layout.fillWidth: true
                            Repeater {
                                model: attachmentsModel
                                delegate: StatusImageMessage {
                                    required property var model

                                    source: model.source
                                    onClicked: (image, mouse, imageSource, pos) => root.imageClicked(image, mouse, imageSource, pos)
                                    shapeType: StatusImageMessage.ShapeType.LEFT_ROUNDED
                                }
                            }
                        }
                    }
                    StatusSticker {
                        active: root.messageDetails.contentType === StatusMessage.ContentType.Sticker
                        visible: active
                        asset.isImage: true
                        asset.name: root.messageDetails.messageContent
                        onStickerLoaded: root.stickerLoaded()
                        onClicked: root.stickerClicked()
                    }
                    Loader {
                        id: linksLoader
                        Layout.fillWidth: true
                        Layout.preferredHeight: implicitHeight
                        active: parent.visible &&
                                ((!!root.linkPreviewModel && root.linkPreviewModel.count > 0)
                                || (!!root.gifLinks && root.gifLinks.length > 0)
                                || (!!root.paymentRequestModel && root.paymentRequestModel.ModelCount.count > 0))
                        visible: active && (item?.hasContent ?? true)
                    }
                    Loader {
                        id: invitationBubbleLoader
                        // TODO remove this component in #12570
                        active: root.messageDetails.contentType === StatusMessage.ContentType.Invitation
                        visible: active
                    }

                    Loader {
                        active: !!root.reactionsModel && root.reactionsModel.ModelCount.count > 0
                        visible: active
                        Layout.fillWidth: true
                        Layout.bottomMargin: root.editMode ? Theme.halfPadding : 0
                        sourceComponent: StatusMessageEmojiReactions {
                            enabled: !root.disableEmojis
                            reactionsModel: root.reactionsModel
                            limitReached: !!root.reactionsModel && root.reactionsModel.ModelCount.count >= root.maxEmojiReactionsPerMessage
                            messageHighlighted: d.hoveredLook || root.isActiveMessage

                            onAddEmojiClicked: (sender, mouse) => root.addReactionClicked(sender, mouse)
                            onToggleReaction: (hexcode) => root.toggleReactionClicked(hexcode)
                        }
                    }

                    Item {
                        id: messageAttachmentHost

                        Layout.fillWidth: true
                        implicitHeight: messageAttachmentLoader.implicitHeight
                        visible: messageAttachmentLoader.active

                        // Y (in this host) where the connector meets the attachment.
                        readonly property real connectorY: messageAttachmentLoader.item
                            ? (messageAttachmentLoader.item.connectorY !== undefined
                               ? messageAttachmentLoader.item.connectorY
                               : messageAttachmentLoader.item.height / 2)
                            : 0

                        Loader {
                            objectName: "messageAttachmentConnector"
                            x: -(messageRow.spacing + messageRail.width / 2)
                            y: profileImage.height - messageAttachmentHost.y
                            width: messageRow.spacing + messageRail.width / 2
                            height: Math.max(0, messageAttachmentHost.connectorY - y)
                            active: messageAttachmentLoader.active && root.showHeader
                            visible: active
                            sourceComponent: StatusMessageConnector {
                                direction: StatusMessageConnector.Direction.Down
                            }
                        }

                        Loader {
                            id: messageAttachmentLoader

                            anchors.left: parent.left
                            anchors.right: parent.right
                            active: !!root.messageAttachmentComponent
                            sourceComponent: root.messageAttachmentComponent
                        }
                    }
                }
            }
        }

    }

    ListModel {
        id: attachmentsModel
        Component.onCompleted: {
            root.prepareAttachmentsModel()
        }
    }

    QtObject {
        id: d
        property string selectedText
        // Keeps the text clear of the "Unpin" floating button.
        readonly property real textRightMargin: root.isInPinnedPopup ? Theme.xlPadding : 0

        // Hover must be reported for real pointing devices only. A touch tap makes Qt synthesize a
        // mouse move (a "core pointer" event, indistinguishable from a real mouse by
        // `acceptedDevices` on a HoverHandler), which would otherwise set `hovered` and trigger
        // hover-driven UI such as the quick-actions context menu. On touch that menu is the
        // long-press gesture instead, so a touch-originated hover is latched as suppressed until
        // the hover genuinely ends. A latch rather than a timer is required because the synthesized
        // hover stays active for as long as the pointer "rests" on the message after the tap.
        //
        // A HoverHandler (passive, never takes a grab) is used deliberately here: the read-only
        // TextEdits rendering the message text take the exclusive grab on any touch point, which
        // would keep a PointHandler at this level from ever becoming active.
        property bool touchHoverSuppressed: false
        readonly property bool effectiveHovered: (root.hovered || d.textHovered) && !d.touchHoverSuppressed
        onEffectiveHoveredChanged: root.hoverChanged(root.messageId, d.effectiveHovered)
        // How the message looks while hovered, also kept by `highlighted`.
        readonly property bool hoveredLook: d.effectiveHovered || root.highlighted
        property bool textHovered
    }

    component StatusTextMessageCommon: StatusTextMessage {
        id: statusTextMessage

        messageDetails: root.messageDetails
        isEdited: root.isEdited
        highlightedLink: root.highlightedLink
        linkAddressAndEnsName: root.linkAddressAndEnsName
        disabledTooltipText: root.disabledTooltipText
        isMobile: root.isMobile
        clearSelectionOnLostFocus: root.clearSelectionOnLostFocus
        appearance: root.textAppearance
        onMessageLinkActivated: link => root.linkActivated(link)
        onHoveredLinkChanged: root.hoveredLink = hoveredLink
        onHoveredChanged: hovered => d.textHovered = hovered
        onSelectionChanged: d.selectedText = selectedText
    }
}
