import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

import StatusQ
import StatusQ.Components
import StatusQ.Core
import StatusQ.Controls
import StatusQ.Core.Theme
import StatusQ.Core.Utils

Control {
    id: root

    objectName: "statusChatInputReplyArea"

    property string nameText
    // The replied-to message's text as sent (markdown, mentions as "@0x…"),
    // shown as the quote of the reply in the chat shows it.
    property string messageText
    // pubKey -> display name of the mentions in messageText.
    property var mentionsMap: ({})
    // URL -> resolved link: the message's Status links show as inline links.
    property var inlineLinks: ({})
    property string extraContentText

    readonly property list<chatTextSegment> messageSegments:
        root.messageText ? MarkdownUtils.toChatTextSegments(root.messageText, root.mentionsMap) : []

    property url avatarImage
    property color avatarColor: Theme.palette.miscColor5

    signal closeClicked

    QtObject {
        id: d

        // The sender's name in bold, then the message.
        readonly property list<chatTextSegment> segments: {
            const name = {text: root.nameText, bold: true}
            const message = Array.from(root.messageSegments)
            return message.length ? [name, {text: " "}].concat(message) : [name]
        }

        // Lines 1.1 times the font height apart.
        readonly property int lineHeight: Math.round(metrics.height * 1.1)

        readonly property ChatTextAppearance appearance: ReplyTextAppearance {
            theme: root.Theme
            font.pixelSize: Theme.tertiaryTextFontSize
            lineHeight: d.lineHeight
        }

        readonly property bool hasImage: avatarImg.status === Image.Ready

        readonly property string avatarLetterText: {
            const words = root.nameText.trim().split(/\s+/)
            if (words.length >= 2)
                return (words[0][0] + words[1][0]).toUpperCase()
            return root.nameText.trim().charAt(0).toUpperCase()
        }

        readonly property color avatarLetterColor: {
            const lum = ColorUtils.luminance(root.avatarColor)
            return lum > 0.5 ? Qt.rgba(0, 0, 0, 0.5) : Qt.rgba(1, 1, 1, 0.7)
        }
    }

    contentItem: RowLayout {
        Item {
            clip: true

            Layout.preferredWidth: 10
            Layout.preferredHeight: 10
            Layout.alignment: Qt.AlignTop
            Layout.topMargin: metrics.height / 2

            Rectangle {
                width: parent.width * 2
                height: parent.height * 2

                radius: width / 2

                border.color:  Theme.palette.baseColor1
                border.width: 2
                color: StatusColors.transparent
            }
        }

        Rectangle {
            Layout.alignment: Qt.AlignTop
            Layout.topMargin: (metrics.height - Layout.preferredHeight) / 2

            Layout.preferredWidth: 16
            Layout.preferredHeight: 16
            radius: width / 2

            color: d.hasImage ? Theme.palette.baseColor1 : root.avatarColor

            // circular in the pass drawing the image's own texture
            StatusRoundedImage {
                id: avatarImg

                anchors.fill: parent

                source: root.avatarImage
                asynchronous: true
                fillMode: Image.PreserveAspectCrop
                unsetBorderWidth: 0
            }

            StatusBaseText {
                anchors.fill: parent

                horizontalAlignment: Qt.AlignHCenter
                verticalAlignment: Qt.AlignVCenter

                visible: !d.hasImage

                text: d.avatarLetterText
                color: d.avatarLetterColor
                font.pixelSize: parent.height / 2
                font.weight: Font.Medium
            }
        }


        ChatSingleLineTextItem {
            id: replyText

            objectName: "statusChatInputReplyText"

            // Wraps into the room left, whatever its one-line width.
            Layout.fillWidth: true
            Layout.preferredWidth: 0
            Layout.alignment: Qt.AlignTop

            appearance: d.appearance
            maximumLineCount: 3
            segments: replyLinks.item ? replyLinks.item.segments : d.segments
            // Kept whole: the message is elided before it.
            trailingText: root.extraContentText

            FontMetrics {
                id: metrics

                font: d.appearance.font
            }

            // Inline links show as their labels with their icons, as in the
            // quote of a reply in the chat.
            Loader {
                id: replyLinks

                active: Object.keys(root.inlineLinks ?? {}).length > 0
                sourceComponent: StatusInlineLinkSupport {
                    textItem: replyText
                    sourceSegments: d.segments
                    links: root.inlineLinks
                }
            }
        }

        StatusFlatButton {
            id: closeButton

            Layout.topMargin: (metrics.height - height) / 2
            Layout.rightMargin: Layout.topMargin

            Layout.alignment: Qt.AlignTop
            icon.name: "close"

            icon.color: pressed ? Theme.palette.background
                                : Theme.palette.primaryColor1
            radius: width / 2

            Binding on hoverColor {
                when: closeButton.pressed
                value: Theme.palette.primaryColor1
            }

            onClicked: root.closeClicked()
        }
    }
}
