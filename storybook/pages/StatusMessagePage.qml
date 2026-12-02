import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import QtQml.Models

import StatusQ
import StatusQ.Core
import StatusQ.Components
import StatusQ.Core.Theme

import AppLayouts.Chat.controls
import Storybook
import Models

SplitView {
    id: root

    readonly property ChatTextAppearance textAppearance: MessageTextAppearance {
        theme: root.Theme
        selectionPalette: root.palette
    }
    readonly property ChatTextAppearance previewAppearance: ReplyTextAppearance {
        theme: root.Theme
        selectionPalette: root.palette
    }
    readonly property MessageHeaderServices messageHeaderServices: StatusMessageHeaderServices { theme: root.Theme }

    Logs { id: logs }

    QtObject {
        id: d

        readonly property var exampleAlbum: [ModelsData.banners.coinbase, ModelsData.icons.status]

        readonly property var reactionsModels: ReactionsModels {}

        readonly property var threadParticipantsModel: ListModel {
            ListElement { name: "Alice"; image: ""; colorId: 0 }
            ListElement { name: "Bob"; image: ""; colorId: 1 }
            ListElement { name: "Charlie"; image: ""; colorId: 2 }
        }

        readonly property var messageWithThreeReactions: [{
            timestamp: new Date().valueOf(),
            senderId: "zq123456790",
            senderDisplayName: "Alice",
            contentType: StatusMessage.ContentType.Text,
            message: "This message has 3 reactions and should have current timestamp",
            isContact: true,
            isAReply: false,
            trustIndicator: StatusContactVerificationIcons.TrustedType.None,
            outgoingStatus: StatusMessage.OutgoingStatus.Delivered,
            reactionsModel: d.reactionsModels.threeReactions
        }]
        readonly property var messageWithTwentyReactions: [{
            timestamp: 1667937830125,
            senderId: "zq123456790",
            senderDisplayName: "Alice",
            contentType: StatusMessage.ContentType.Text,
            message: "This message has 20 reactions (max)",
            isContact: true,
            isAReply: false,
            trustIndicator: StatusContactVerificationIcons.TrustedType.None,
            outgoingStatus: StatusMessage.OutgoingStatus.Delivered,
            reactionsModel: d.reactionsModels.twentyReactions
        }]
        readonly property var longMessage: [{
            timestamp: 1667937830123,
            senderId: "zq123456791",
            senderDisplayName: "Paperback Writer",
            contentType: StatusMessage.ContentType.Text,
            message: ModelsData.descriptions.longLoremIpsum,
            isContact: false,
            isAReply: false,
            trustIndicator: StatusContactVerificationIcons.TrustedType.None,
            outgoingStatus: StatusMessage.OutgoingStatus.Delivered,
            reactionsModel: []
        }]


        readonly property var messagesModel: ListModel {
            Component.onCompleted:  {
                append(d.messageWithThreeReactions)
                append(d.messageWithTwentyReactions)
                append(d.longMessage)
            }

            ListElement {
                timestamp: 1656937930123
                senderId: "zq123456789"
                senderDisplayName: "simon"
                profileImage: "data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAADIAAAAyCAYAAAAeP4ixAAAAlklEQVR4nOzW0QmDQBAG4SSkl7SUQlJGCrElq9F3QdjjVhh/5nv3cFhY9vUIYQiNITSG0BhCExPynn1gWf9bx498P7/
                              nzPcxEzGExhBdJGYihtAYQlO+tUZvqrPbqeudo5iJGEJjCE15a3VtodH3q2ImYgiNITTlTdG1nUZ5a92VITQxITFiJmIIjSE0htAYQrMHAAD//+wwFVpz+yqXAAAAAElFTkSuQmCC"
                contentType: StatusMessage.ContentType.Text
                message: "Hello, this is awesome! Feels like decentralized Discord! And it even supports HTML markup, like **bold**, *italics* or ~~strikethrough~~"
                isContact: true
                isAReply: false
                trustIndicator: StatusContactVerificationIcons.TrustedType.Verified
                outgoingStatus: StatusMessage.OutgoingStatus.Delivered
                reactionsModel: []
            }
            ListElement {
                timestamp: 1657937930135
                senderId: "zqABCDEFG"
                senderDisplayName: "Mark Cuban"
                contentType: StatusMessage.ContentType.Text
                message: "I know a lot of you really seem to get off or be validated by arguing with strangers online but please know it's a complete waste of your time and energy"
                isContact: false
                isAReply: false
                trustIndicator: StatusContactVerificationIcons.TrustedType.Untrustworthy
                outgoingStatus: StatusMessage.OutgoingStatus.Delivered
                reactionsModel: []
            }
            ListElement {
                timestamp: 1667937930159
                senderId: "zqdeadbeef"
                senderDisplayName: "replicator.stateofus.eth"
                contentType: StatusMessage.ContentType.Text
                message: "Test reply; the original text above should have a horizontal gradient mask"
                isContact: true
                isAReply: true
                trustIndicator: StatusContactVerificationIcons.TrustedType.None
                outgoingStatus: StatusMessage.OutgoingStatus.Delivered
                reactionsModel: []
            }
            ListElement {
                timestamp: 1667937930489
                senderId: "zqdeadbeef"
                senderDisplayName: "replicator.stateofus.eth"
                contentType: StatusMessage.ContentType.Text
                message: "Test message with a link https://github.com/. Try to click the link!"
                isContact: true
                isAReply: true
                trustIndicator: StatusContactVerificationIcons.TrustedType.None
                outgoingStatus: StatusMessage.OutgoingStatus.Delivered
                reactionsModel: []
            }
            ListElement {
                timestamp: 1667937930159
                senderId: "zqdeadbeef86"
                senderDisplayName: "8⃣6⃣.stateofus.eth"
                contentType: StatusMessage.ContentType.Text
                message: "Test message for a user with emoji + ENS name"
                isContact: false
                isAReply: false
                trustIndicator: StatusContactVerificationIcons.TrustedType.None
                outgoingStatus: StatusMessage.OutgoingStatus.Delivered
                reactionsModel: []
            }
            ListElement {
                timestamp: 1719769718000
                senderId: "zq123456790"
                senderDisplayName: "Alice"
                contentType: StatusMessage.ContentType.Text
                message: "Sending message"
                isAReply: false
                isContact: true
                amISender: true
                trustIndicator: StatusContactVerificationIcons.TrustedType.None
                outgoingStatus: StatusMessage.OutgoingStatus.Sending
                reactionsModel: []
            }
            ListElement {
                timestamp: 1719769718000
                senderId: "zq123456790"
                senderDisplayName: "Alice"
                contentType: StatusMessage.ContentType.Text
                message: "Sent message"
                isAReply: false
                isContact: true
                amISender: true
                trustIndicator: StatusContactVerificationIcons.TrustedType.None
                outgoingStatus: StatusMessage.OutgoingStatus.Sent
                resendError: ""
                reactionsModel: []
            }
            ListElement {
                timestamp: 1719769718000
                senderId: "zq123456790"
                senderDisplayName: "Alice"
                contentType: StatusMessage.ContentType.Text
                message: "Delivered message"
                isAReply: false
                isContact: true
                amISender: true
                trustIndicator: StatusContactVerificationIcons.TrustedType.None
                outgoingStatus: StatusMessage.OutgoingStatus.Delivered
                resendError: ""
                reactionsModel: []
            }
            ListElement {
                timestamp: 1719769718000
                senderId: "zq123456790"
                senderDisplayName: "Alice"
                contentType: StatusMessage.ContentType.Text
                message: "Expired message"
                isAReply: false
                isContact: true
                amISender: true
                trustIndicator: StatusContactVerificationIcons.TrustedType.None
                outgoingStatus: StatusMessage.OutgoingStatus.Expired
                resendError: ""
                reactionsModel: []
            }
            ListElement {
                timestamp: 1719769718000
                senderId: "zq123456790"
                senderDisplayName: "Alice"
                contentType: StatusMessage.ContentType.Text
                message: "Message with resend error"
                isAReply: false
                isContact: true
                amISender: true
                trustIndicator: StatusContactVerificationIcons.TrustedType.None
                outgoingStatus: StatusMessage.OutgoingStatus.Expired
                resendError: "can't send message on Tuesday"
                reactionsModel: []
            }
            ListElement {
                timestamp: 1667937930159
                senderId: "zqdeadbeef"
                senderDisplayName: "replicator.stateofus.eth"
                contentType: StatusMessage.ContentType.Text
                message:
`Test message with a link https://github.com/. Hey annyah! 0x16437e05858c1a34f0ae63c9ca960d61a5583d5e
this is my wallet address eth:opt:arb:0x16437e05858c1a34f0ae63c9ca960d61a5583d5e,
0x75d5673fc25bb4993ea1218d9d415487c3656853`
                isContact: true
                isAReply: true
                trustIndicator: StatusContactVerificationIcons.TrustedType.None
                outgoingStatus: StatusMessage.OutgoingStatus.Delivered
                reactionsModel: []
            }
            ListElement {
                timestamp: 1667937930159
                senderId: "zqdeadbeef"
                senderDisplayName: "replicator.stateofus.eth"
                contentType: StatusMessage.ContentType.Text
                message: "Ola!! qwerty.stateofus.eth hey this is my ens name"
                isContact: true
                isAReply: false
                trustIndicator: StatusContactVerificationIcons.TrustedType.None
                outgoingStatus: StatusMessage.OutgoingStatus.Delivered
                reactionsModel: []
            }
            ListElement {
                timestamp: 1667937830123
                senderId: "zq123456790"
                senderDisplayName: "Alice"
                contentType: StatusMessage.ContentType.Image
                message: "This message contains 2 images"
                isContact: true
                isAReply: false
                trustIndicator: StatusContactVerificationIcons.TrustedType.None
                outgoingStatus: StatusMessage.OutgoingStatus.Delivered
                reactionsModel: []
            }
            ListElement {
                timestamp: 1719769718000
                senderId: "zq12345676767"
                senderDisplayName: "Bob"
                contentType: StatusMessage.ContentType.Text
                message:
`> This is a block quoted text paragraph
> from a verified contact
Some other thext there`
                isContact: true
                isAReply: false
                trustIndicator: StatusContactVerificationIcons.TrustedType.Verified
                outgoingStatus: StatusMessage.OutgoingStatus.Delivered
                reactionsModel: []
            }
            ListElement {
                timestamp: 1719769718000
                senderId: "zq12345676767"
                senderDisplayName: "Bob"
                contentType: StatusMessage.ContentType.Text
                message:
`> This is a block quoted text paragraph
Some other thext there
> Another quoted text paragraph
Some other comment there`
                isContact: true
                isAReply: false
                trustIndicator: StatusContactVerificationIcons.TrustedType.Verified
                outgoingStatus: StatusMessage.OutgoingStatus.Delivered
                reactionsModel: []
            }
        }
    }

    Component {
        id: threadCardComponent

        Item {
            implicitHeight: threadCard.implicitHeight

            ThreadCard {
                id: threadCard

                width: Math.min(maximumWidth, parent.width)
                threadId: "storybook-thread"
                originalMessageId: "storybook-parent-message"
                title: "Thread connector preview"
                messagesCount: 4
                participantsPreviewModel: d.threadParticipantsModel
                participantsCount: 3
                lastMessage: ({
                    sender: { name: "Alice", color: root.Theme.palette.primaryColor1 },
                    text: "Latest reply in this thread",
                    timestamp: Date.now()
                })
            }
        }
    }

    SplitView {
        orientation: Qt.Vertical
        SplitView.fillWidth: true


        Rectangle {
            SplitView.fillWidth: true
            SplitView.fillHeight: true
            color: Theme.palette.statusAppLayout.rightPanelBackgroundColor
            clip: true

            ListView {
                anchors.margins: 16
                anchors.fill: parent
                spacing: 16
                model: d.messagesModel
                delegate: StatusMessage {
                    required property int index
                    required property var model

                    textAppearance: root.textAppearance
                    previewAppearance: root.previewAppearance
                    headerServices: root.messageHeaderServices
                    readonly property bool hasThreadCard: index < 2
                                                          || model.message === d.messageWithThreeReactions[0].message

                    width: ListView.view.width
                    timestamp: model.timestamp
                    isAReply: model.isAReply
                    outgoingStatus: model.outgoingStatus
                    resendError: model.outgoingStatus === StatusMessage.OutgoingStatus.Expired ? model.resendError : ""
                    linkAddressAndEnsName: true
                    disabledTooltipText: disableLinkCheckbox.checked ? "Send not available": ""
                    reactionsModel: model.reactionsModel
                    maxEmojiReactionsPerMessage: 20
                    isMobile: ctrlIsMobile.checked
                    messageAttachmentComponent: hasThreadCard && showMessageAttachmentCheckbox.checked
                                                ? threadCardComponent : null

                    messageDetails {
                        readonly property bool isEnsVerified: model.senderDisplayName.endsWith(".eth")
                        unparsedText: model.message
                        contentType: model.contentType
                        amISender: model.amISender
                        sender.id: isEnsVerified ? "" : model.senderId
                        sender.displayName: model.senderDisplayName
                        sender.isContact: model.isContact
                        sender.trustIndicator: model.trustIndicator
                        sender.isEnsVerified: isEnsVerified
                        sender.profileImage {
                            name: model.profileImage || ""
                            color: Theme.palette.userCustomizationColors[
                                       index % Theme.palette.userCustomizationColors.length]
                        }
                        album: model.contentType === StatusMessage.ContentType.Image ? d.exampleAlbum : []
                        albumCount: model.contentType === StatusMessage.ContentType.Image ? d.exampleAlbum.length : 0
                    }

                    replyDetails {
                        amISender: index % 2
                        sender.id: "0xdeadbeef"
                        sender.displayName: "Foobar"
                        sender.profileImage {
                            width: 20
                            height: 20
                            name: index % 2 ? ModelsData.icons.dribble : ModelsData.icons.socks
                        }
                        unparsedText: "Reply with **bold**, `inline code` and a mention @0x00001 — "
                                      + ModelsData.descriptions.mediumLoremIpsum
                    }

                    onSenderNameClicked: logs.logEvent("StatusMessage::senderNameClicked")
                    onProfilePictureClicked: logs.logEvent("StatusMessage::profilePictureClicked")
                    onReplyProfileClicked: logs.logEvent("StatusMessage::replyProfileClicked")
                    onReplyMessageClicked: logs.logEvent("StatusMessage::replyMessageClicked")
                    onResendClicked: logs.logEvent("StatusMessage::resendClicked")
                    onLinkActivated: logs.logEvent("StatusMessage::linkActivated", ["link"], arguments)
                    onImageClicked: logs.logEvent("StatusMessage::imageClicked")
                    onAddReactionClicked: logs.logEvent("StatusMessage::addReactionClicked")
                    onToggleReactionClicked: logs.logEvent("StatusMessage::toggleReactionClicked", ["hexcode"], arguments)
                }
            }
        }

        LogsAndControlsPanel {
            id: logsAndControlsPanel

            SplitView.minimumHeight: 100
            SplitView.preferredHeight: 200

            logsView.logText: logs.logText

            ColumnLayout {
                anchors.fill: parent
                CheckBox {
                    id: ctrlIsMobile
                    text: "Is mobile"
                }

                CheckBox {
                    id: disableLinkCheckbox
                    text: "Disable Address/Ens link"
                }

                CheckBox {
                    id: showMessageAttachmentCheckbox
                    text: "Show thread attachment"
                    checked: true
                }
            }
        }
    }
}

// category: Components
// status: good
// https://www.figma.com/design/SGyfSjxs5EbzimHDXTlj8B/Qt-Responsive---v?node-id=3232-99870&t=Is21W638A25DzExb-0
