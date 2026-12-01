import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

import StatusQ
import StatusQ.Core.Theme

import Models
import shared.status

// Every kind of Status link the chat input shows as an inline link, as the resolver
// (InlineLinkResolver) hands them over: profiles, communities, channels,
// messages and threads, plus the no-access, unavailable and long-name cases.
Item {
    id: root

    // One entry per case: what it shows, its link and what the resolver
    // returns for it (the link as InlineLinkUtils.definition() takes it).
    readonly property var cases: [
        {
            name: "Profile",
            url: "https://status.app/u/CwyACgoKCEFsaWNlIEIDAQ==#zQ3shUeGm5mRcsTqWEdNkR6JZ7jrEEpBG1JyfYB5ZcQhhy9iV",
            link: {title: "Alice", image: ModelsData.icons.dribble}
        },
        {
            name: "Profile without a picture",
            url: "https://status.app/u/CwyACgoKCEJvYiBCAQ==#zQ3shVHcdh1GSdj2v4rRoHTykmbn1Du2NP8yjU8WBk7AdtHpD",
            link: {title: "Bob"}
        },
        {
            name: "Community",
            url: "https://status.app/c/G00AAGS2#zQ3shZeEJqTC1xhGUjxuS4rtHSrhJ8vUYp64v6qWkLpvdy9L9",
            link: {title: "Status", image: ModelsData.icons.status, path: [], trailingIcons: []}
        },
        {
            name: "Channel",
            url: "https://status.app/cc/G-EAAAh#zQ3shZeEJqTC1xhGUjxuS4rtHSrhJ8vUYp64v6qWkLpvdy9L9",
            link: {title: "Status", image: ModelsData.icons.status, path: [{text: "# general"}], trailingIcons: []}
        },
        {
            name: "Message in a channel",
            url: "https://status.app/m/GwQAAMSVIGeDj2oMYBf5Ww#zQ3shZeEJqTC1xhGUjxuS4rtHSrhJ8vUYp64v6qWkLpvdy9L9",
            link: {title: "Status", image: ModelsData.icons.status, path: [{text: "# general"}],
                   trailingIcons: [{image: Assets.svg("message-link")}]}
        },
        {
            name: "Thread in a channel",
            url: "https://status.app/cc/G-EAAAh?thread-id=0x7a1b#zQ3shZeEJqTC1xhGUjxuS4rtHSrhJ8vUYp64v6qWkLpvdy9L9",
            link: {title: "Status", image: ModelsData.icons.status,
                   path: [{text: "# general"}, {text: "Release plan", icon: "thread"}], trailingIcons: []}
        },
        {
            name: "Message in a group chat",
            url: "https://status.app/m/GwUAAMTJmfqHlYxDcg#zQ3shVHcdh1GSdj2v4rRoHTykmbn1Du2NP8yjU8WBk7AdtHpD",
            link: {title: "Weekend trip", path: [], trailingIcons: [{image: Assets.svg("message-link")}]}
        },
        {
            name: "Thread in a group chat",
            url: "https://status.app/g/GwkAAKQQoQ?thread-id=0x3c9d#zQ3shVHcdh1GSdj2v4rRoHTykmbn1Du2NP8yjU8WBk7AdtHpD",
            link: {title: "Weekend trip", path: [{text: "Packing list", icon: "thread"}], trailingIcons: []}
        },
        {
            name: "No access",
            url: "https://status.app/c/GwkAAOQ#zQ3shRtpmQBpR4Tk7HJQ6YsBtHGtS3hCDkbHvWEUWJAWb7Hb6",
            link: {title: "Secret club", emoji: "🔒", path: [{text: "# no access"}], trailingIcons: []}
        },
        {
            name: "Content unavailable",
            url: "https://status.app/m/GwYAAOQx1F2bDcR#zQ3shRtpmQBpR4Tk7HJQ6YsBtHGtS3hCDkbHvWEUWJAWb7Hb6",
            link: {title: "Content unavailable", emoji: "⚠️", path: [], trailingIcons: []}
        },
        {
            name: "Long name (cut short)",
            url: "https://status.app/c/GxAAAGUv#zQ3shYSHp7GoiXaauJMnDcjwU2yNjdzpXLosAWapPS4CFxc11",
            link: {title: "The community with a name far too long to fit in one line of the chat input",
                   image: ModelsData.icons.socks, path: [{text: "# announcements-and-everything-else"}],
                   trailingIcons: []}
        }
    ]

    readonly property var resolvedLinks: {
        const links = {}
        for (const entry of cases)
            links[entry.url] = entry.link
        return links
    }

    function draft() {
        return cases.map(entry => entry.name + ": " + entry.url).join("\n")
    }

    // The input in use; rebuilt from scratch by rebuild().
    readonly property ChatTextArea textArea: inputLoader.item?.textArea ?? null

    // A fresh input remembers no resolved links, so the draft shows what the
    // resolver hands over now: inline links, or links still waiting as text.
    function rebuild() {
        inputLoader.active = false
        inputLoader.active = true
    }

    Component {
        id: inputComponent

        ScrollView {
            readonly property alias textArea: area

            contentWidth: availableWidth

            ChatTextArea {
                id: area

                background: Rectangle {
                    color: root.Theme.palette.background
                    radius: 4
                }

                textMargin: 10
                font.pixelSize: fontSizeSlider.value
                spellCheckEnabled: false
                characterLimit: 10000

                inlineLinksEnabled: true
                // Stands in for InlineLinkResolver.links.
                inlineLinks: resolvedSwitch.checked ? root.resolvedLinks : ({})
                onInlineLinkClicked: url => {
                    const entry = root.cases.find(entry => entry.url === url)
                    clickedLabel.text = "Clicked: " + (entry ? entry.name : url)
                }

                Component.onCompleted: {
                    loadText(root.draft())
                    Qt.callLater(() => cursorPosition = 0)
                }
            }
        }
    }

    RowLayout {
        anchors.fill: parent
        anchors.margins: 16
        spacing: 16

        ColumnLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.preferredWidth: 2

            Label {
                Layout.fillWidth: true
                font.bold: true
                text: "Chat input:"
            }

            Loader {
                id: inputLoader

                Layout.fillWidth: true
                Layout.fillHeight: true

                sourceComponent: inputComponent
            }

            Label {
                id: clickedLabel

                Layout.fillWidth: true
                elide: Text.ElideRight
                text: "Clicked: –"
            }

            Label {
                Layout.fillWidth: true
                font.pixelSize: root.Theme.tertiaryTextFontSize
                color: root.Theme.palette.baseColor1
                text: {
                    if (!root.textArea)
                        return ""
                    root.textArea.text
                    return "Sent as: " + root.textArea.textWithMentions().length + " characters"
                            + " (links go out as their links)"
                }
            }
        }

        ColumnLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.preferredWidth: 1
            Layout.maximumWidth: 360

            spacing: 8

            Switch {
                id: resolvedSwitch

                objectName: "resolvedSwitch"
                text: "Links resolved"
                checked: true
                onToggled: root.rebuild()
            }

            Label {
                Layout.fillWidth: true
                wrapMode: Text.Wrap
                font.pixelSize: root.Theme.tertiaryTextFontSize
                color: root.Theme.palette.baseColor1
                text: "Off: the links wait as text for the resolver. "
                      + "On: they are resolved and become links."
            }

            Button {
                text: "Reset input"
                onClicked: root.rebuild()
            }

            Label {
                Layout.fillWidth: true
                wrapMode: Text.Wrap
                font.pixelSize: root.Theme.tertiaryTextFontSize
                color: root.Theme.palette.baseColor1
                text: "Flipping the switch or resetting starts a new input with the draft, "
                      + "dropping your edits and the links it knew."
            }

            RowLayout {
                Label { text: "Font size:" }
                Slider {
                    id: fontSizeSlider

                    Layout.fillWidth: true
                    from: 10
                    to: 30
                    stepSize: 1
                    value: 15
                }
            }

            Label {
                Layout.topMargin: 8
                font.bold: true
                text: "Insert at the caret:"
            }

            ListView {
                Layout.fillWidth: true
                Layout.fillHeight: true

                clip: true
                spacing: 4
                model: root.cases

                delegate: Button {
                    required property var modelData

                    width: ListView.view.width
                    text: modelData.name
                    // Inserted with a space after it, so the caret leaves the
                    // link and it turns into an inline link as a typed link does.
                    onClicked: {
                        const textArea = root.textArea
                        const position = textArea.cursorPosition
                        textArea.insert(position, modelData.url + " ")
                        textArea.cursorPosition = position + modelData.url.length + 1
                        textArea.forceActiveFocus()
                    }
                }
            }
        }
    }
}

// category: Chat
// status: good
