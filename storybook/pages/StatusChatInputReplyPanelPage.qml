import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

import StatusQ.Core.Theme

import Models
import shared.status

Item {
    id: root

    readonly property string nameText: "Mr Pink"

    readonly property string communityUrl:
        "https://status.app/c/G00AAGS2#zQ3shZeEJqTC1xhGUjxuS4rtHSrhJ8vUYp64v6qWkLpvdy9L9"
    readonly property string channelUrl:
        "https://status.app/cc/G-EAAAh#zQ3shZeEJqTC1xhGUjxuS4rtHSrhJ8vUYp64v6qWkLpvdy9L9"
    readonly property string profileUrl:
        "https://status.app/u/CwyACgoKCEFsaWNlIEIDAQ==#zQ3shUeGm5mRcsTqWEdNkR6JZ7jrEEpBG1JyfYB5ZcQhhy9iV"
    readonly property string threadUrl:
        "https://status.app/cc/G-EAAAh?thread-id=0x7a1b#zQ3shZeEJqTC1xhGUjxuS4rtHSrhJ8vUYp64v6qWkLpvdy9L9"
    readonly property string alicePubKey: "0x04" + "a1".repeat(64)

    // The messages to reply to, as sent: markdown, mentions as "@0x…".
    readonly property var messages: [
        {
            name: "Plain text",
            text: "Oh wow! It looks wicked! We will use 3 lines max for quote. All dyna" +
                  "mic text goes in one line and we’re only change style of text bla bla"
        },
        {
            name: "Community and channel links",
            text: `Join ${root.communityUrl} and say hi in ${root.channelUrl} please!`
        },
        {
            name: "Profile link and mention",
            text: `@${root.alicePubKey} meet ${root.profileUrl}, she knows everything about it`
        },
        {
            name: "Only a link",
            text: root.threadUrl
        },
        {
            name: "Links in a long message",
            text: "Here is a really long message that goes on and on to show how the reply " +
                  `preview elides it. Look at ${root.communityUrl} first, then ${root.channelUrl} ` +
                  `and finally the thread ${root.threadUrl}, which won't fit anymore.`
        },
        {
            name: "Markdown",
            text: `**Bold**, _italic_, \`code\` and a [labelled link](${root.communityUrl}) ` +
                  "and https://example.com\n> a quote on its own line"
        }
    ]

    // What the resolver (InlineLinkResolver) hands over for the links above.
    readonly property var links: ({
        [root.communityUrl]: {title: "Status", image: ModelsData.icons.status, path: [], trailingIcons: []},
        [root.channelUrl]: {title: "Status", image: ModelsData.icons.status,
                            path: [{text: "# general"}], trailingIcons: []},
        [root.profileUrl]: {title: "Alice", image: ModelsData.icons.dribble},
        [root.threadUrl]: {title: "Status", image: ModelsData.icons.status,
                           path: [{text: "# general"}, {text: "Release plan", icon: "thread"}],
                           trailingIcons: []}
    })

    readonly property string messageText: root.messages[messageSelector.currentIndex].text

    Rectangle {
        anchors.fill: replyPanel
        anchors.margins: -10
        color: Theme.palette.background
        border.width: 1
        border.color: "lightgray"
    }

    StatusChatInputReplyPanel {
        id: replyPanel

        anchors.centerIn: parent
        width: Math.round(widthSlider.value * root.width / 100)

        nameText: (root.nameText + " ").repeat(nameLengthSlider.value)
        messageText: root.messageText.substring(0, messageLengthSlider.value)
        extraContentText: group.checkedButton.text === "None"
                          ? "" : group.checkedButton.text

        mentionsMap: ({[root.alicePubKey]: "Alice"})
        inlineLinks: resolvedCheckBox.checked ? root.links : ({})

        avatarImage: "https://i.pravatar.cc/128?img=45"
    }

    ColumnLayout {
        RowLayout {
            ComboBox {
                id: messageSelector

                Layout.preferredWidth: 280

                model: root.messages.map(message => message.name)
                currentIndex: 1
            }

            CheckBox {
                id: resolvedCheckBox

                text: "Links resolved"
                checked: true
            }
        }

        RowLayout {
            Slider {
                id: widthSlider

                from: 20
                to: 100

                value: 30
            }

            Label {
                text: `width: ${widthSlider.value}%`
            }
        }

        RowLayout {
            Slider {
                id: nameLengthSlider

                from: 1
                to: 5
                stepSize: 1
            }
            Label {
                text: `name size: ${Math.round(nameLengthSlider.value)}`
            }
        }

        RowLayout {
            Slider {
                id: messageLengthSlider

                from: 0
                to: root.messageText.length
                stepSize: 1

                value: to

                // Back to the whole of a newly picked message.
                onToChanged: value = to
            }

            Label {
                text: `message length: ${messageLengthSlider.value}`
            }
        }
    }

    GroupBox {
        title: "extra content"

        anchors.bottom: parent.bottom

        ButtonGroup {
            id: group

            buttons: buttons.children
        }

        ColumnLayout {
            id: buttons

            RadioButton {
                text: "None"
            }

            RadioButton {
                text: "5 Images"
            }

            RadioButton {
                text: "Sticker"
            }

            RadioButton {
                text: "Payment Request 2000 DAI"
                checked: true
            }
        }
    }
}

// category: Panels
// status: good
