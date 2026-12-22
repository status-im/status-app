import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import StatusQ
import StatusQ.Components
import StatusQ.Core.Theme
import StatusQ.Core.Utils

import SortFilterProxyModel

import shared.status
import shared.stores

Item {
    id: root

    // Loaded via loadText in root.Component.onCompleted (not bound to
    // `text`) so textual mentions become pills.
    readonly property string sampleBody:
`Some **bold** text there!
Some *italic* text text there!

Some in-line emoji: 😎🤪🎃

This is ~~strikethrough~~ text.

Quote with nested code:

> A quote block here
> second quoted line
> \`\`\`
> code nested in the quote
> \`\`\`

Both bold and italics goes here: ***bold italic***
And **bold** and *italic* together in a single line.

**multi-
line bold here**

**Code:**

Sometimes it's enough to use \`inline code\`.

For bigger chunks of code it's better to use triple-ticks code block:

\`\`\`
#include <iostream>
using namespace std;

int main() {
    // This statement prints "Hello World"
    cout << "Hello World";

    return 0;
}
\`\`\`

**Links:**

Plain link: https://status.im
Bold link: **https://status.im/bold**
Star in URL (no italic): https://x.com/a*b*c
Link in code (not highlighted): \`https://status.im\`

**Status links (inline links when "Inline links" is on):**

Community: https://status.app/c/G00AAGS2#zQ3shZeEJqTC1xhGUjxuS4rtHSrhJ8vUYp64v6qWkLpvdy9L9 and channel https://status.app/cc/G-EAAAh#zQ3shZeEJqTC1xhGUjxuS4rtHSrhJ8vUYp64v6qWkLpvdy9L9
No access: https://status.app/c/GwkAAOQ#zQ3shRtpmQBpR4Tk7HJQ6YsBtHGtS3hCDkbHvWEUWJAWb7Hb6

**Unclosed code fence (toggle flag above to format):**

\`\`\`
unclosed fence here (no closing triple-tick)
**bold suppressed when format unclosed code fence flag on**
`

    readonly property var sampleMentions: [
        {
            name: "Alice",
            pubKey: root.randomPubKey()
        },
        {
            name: "Alicia",
            pubKey: root.randomPubKey()
        },
        {
            name: "Alan",
            pubKey: root.randomPubKey()
        },
        {
            name: "Albert",
            pubKey: root.randomPubKey()
        },
        {
            name: "Bob",
            pubKey: root.randomPubKey()
        },
        {
            name: "Bobby",
            pubKey: root.randomPubKey()
        },
        {
            name: "Charlie",
            pubKey: root.randomPubKey()
        },
        {
            name: "Dave",
            pubKey: root.randomPubKey()
        },
        {
            name: "Eve",
            pubKey: root.randomPubKey()
        },
        {
            name: "Frank",
            pubKey: root.randomPubKey()
        },
        {
            name: "Grace",
            pubKey: root.randomPubKey()
        },
        {
            name: "Heidi",
            pubKey: root.randomPubKey()
        },
        {
            name: "everyone",
            pubKey: "0x00001"
        }
    ]

    readonly property var node: textArea.nodeAt(textArea.cursorPosition)
    readonly property var delim: textArea.delimitersAt(textArea.cursorPosition)
    readonly property bool hasSelection: textArea.selectionStart !== textArea.selectionEnd
    readonly property var sel: textArea.delimitersAtSelection(textArea.selectionStart,
                                                              textArea.selectionEnd)

    // A detectable uncompressed key: "0x04" + 128 hex (what the parser's mention rule requires).
    function randomPubKey() {
        const chars = "0123456789abcdef"
        let s = "0x04"
        for (let i = 0; i < 128; ++i)
            s += chars[Math.floor(Math.random() * chars.length)]
        return s
    }

    // Names the textual mentions when rendering / loading: resolveFor(text) gives
    // { pubKey: displayName } for the mentions in a text, from the users model. Bindings calling
    // it re-evaluate when the model changes.
    MentionResolver {
        id: mentionResolver
        sourceModel: usersModel
    }

    // Load the initial sample through loadText (not the text property) so its textual mentions —
    // a real user's "@0x…" and the "@0x00001" everyone tag — are converted into pills.
    Component.onCompleted: {
        usersModel.initialize()

        const text = "/tableflip - adds ascii emoticon at the end, /shrug is also supported\n\n" +
                     "Mentions: @" + usersModel.get(0).pubKey +
                     " and @0x00001 (everyone).\n\n"
                     + root.sampleBody
        textArea.loadText(text, mentionResolver.resolveFor(text))

        Qt.callLater(() => {
            textArea.cursorPosition = 0
            scrollView.contentItem.contentY = 0
        })
    }

    // Replaces the "@filter" being typed with a mention pill + trailing space.
    function acceptSuggestion(name, pubKey) {
        const cursor = textArea.cursorPosition
        const at = cursor - textArea.mentionsFilter.length - 1 // the "@"
        textArea.remove(at, cursor)
        textArea.insertMention(at, "@" + name, pubKey)               // caret advances past the pill
        textArea.insert(textArea.cursorPosition, " ")
        d.dismissed = false
    }

    // Replaces the ":filter" being typed with the selected emoji character + a trailing space.
    // `hexcode` is the catalogue's code-point id (a suggestion's `unicode` field). Caret ends
    // past the space.
    function acceptEmoji(hexcode) {
        const cursor = textArea.cursorPosition
        const at = cursor - textArea.emojiFilter.length - 1 // the ":"
        textArea.remove(at, cursor)
        textArea.insert(at, Emoji.emojiModel.getEmojiFromHexcode(hexcode) + " ")
        d.emojiDismissed = false
    }

    // Accepts the highlighted item of whichever suggestion popup is open (mention or emoji);
    // otherwise lets the key fall through to the editor's default handling.
    function acceptOrPassSuggestion(event) {
        if (suggestionsPopup.visible) {
            const item = suggestionsProxy.get(suggestionsList.currentIndex)
            if (item)
                acceptSuggestion(item.name, item.pubKey)
            event.accepted = true
        } else if (emojiPopup.visible) {
            const emoji = root.emojiSuggestions[emojiList.currentIndex]
            if (emoji)
                acceptEmoji(emoji.unicode)
            event.accepted = true
        } else {
            event.accepted = false
        }
    }

    // Enter/Return: first try to accept an open suggestion popup; otherwise, when "Flush on
    // Enter" is enabled, mimic the chat composer's send by clearing the input. Only Enter alone
    // flushes — Shift+Enter always falls through to insert a newline.
    function onReturnOrEnter(event) {
        acceptOrPassSuggestion(event)
        if (event.accepted)
            return

        if (flushOnEnterSwitch.checked && !(event.modifiers & Qt.ShiftModifier)) {
            textArea.clear() // simulate send
            event.accepted = true
        }
    }

    // Pops the click bubble at the last pointer position over the static render.
    function showClickBubble(message) {
        documentBubble.message = message
        documentBubble.x = documentHover.point.position.x
        documentBubble.y = documentHover.point.position.y
        documentBubble.open()
        documentBubbleTimer.restart()
    }

    QtObject {
        id: d

        // True while the user has dismissed (Escape) the popup for the current @-token;
        // reset when the token changes so typing re-shows suggestions.
        property bool dismissed: false

        // Same, for the emoji (":"-token) popup.
        property bool emojiDismissed: false

        // Distinguishes successive renames of the exemplary mentioned user.
        property int renameCounter: 0
    }

    // Sample users to mention (display name + pub key). Some share prefixes so filtering
    // is visible (e.g. typing "@al").
    ListModel {
        id: usersModel

        function initialize() {
            if (count)
                return

            append(root.sampleMentions)
        }

        Component.onCompleted: initialize()
    }

    // The filtered subset shown in the popup — filtered live by the editor's mentionsFilter.
    SortFilterProxyModel {
        id: suggestionsProxy

        sourceModel: usersModel
        filters: SearchFilter {
            roleName: "name"
            searchPhrase: textArea.mentionsFilter
        }
    }

    // The suggestions shown in the emoji popup — filtered live by the editor's emojiFilter.
    readonly property var emojiSuggestions:
        textArea.enteringEmoji ? Emoji.getSuggestions(textArea.emojiFilter) : []

    Connections {
        target: textArea

        // A changed @-token (more typing, or moving away) re-arms the popup.
        function onMentionsFilterChanged() { d.dismissed = false }
        function onEnteringSuggestionChanged() { d.dismissed = false }

        // Same for the emoji (":"-token) popup.
        function onEmojiFilterChanged() { d.emojiDismissed = false }
        function onEnteringEmojiChanged() { d.emojiDismissed = false }
    }

    // Suggestions list shown over the caret.
    Popup {
        id: suggestionsPopup

        parent: textArea
        focus: false
        closePolicy: Popup.NoAutoClose
        padding: 1

        readonly property rect caret: {
            textArea.text; textArea.cursorPosition // reposition as the caret moves
            return textArea.positionToRectangle(textArea.cursorPosition)
        }
        x: caret.x
        y: caret.y + caret.height

        visible: textArea.enteringSuggestion && suggestionsProxy.count > 0 && !d.dismissed

        background: Rectangle {
            color: "white"
            border.color: "#cccccc"
            radius: 4
        }

        contentItem: ListView {
            id: suggestionsList

            implicitWidth: 260
            implicitHeight: Math.min(contentHeight, 6 * 40)
            clip: true
            model: suggestionsProxy

            onCountChanged: currentIndex = 0
            onVisibleChanged: currentIndex = 0

            delegate: ItemDelegate {
                width: ListView.view.width
                highlighted: ListView.isCurrentItem

                contentItem: Column {
                    spacing: 0
                    Text {
                        width: parent.width
                        font.bold: true
                        text: model.name
                        elide: Text.ElideRight
                    }
                    Text {
                        width: parent.width
                        font.pixelSize: 11
                        color: "#888888"
                        text: model.pubKey
                        elide: Text.ElideMiddle
                    }
                }

                HoverHandler {
                    onHoveredChanged: if (hovered) suggestionsList.currentIndex = index
                }
                onClicked: root.acceptSuggestion(model.name, model.pubKey)
            }
        }
    }

    // Emoji suggestions list shown over the caret (parallel to the mention popup).
    Popup {
        id: emojiPopup

        parent: textArea
        focus: false
        closePolicy: Popup.NoAutoClose
        padding: 1

        readonly property rect caret: {
            textArea.text; textArea.cursorPosition // reposition as the caret moves
            return textArea.positionToRectangle(textArea.cursorPosition)
        }
        x: caret.x
        y: caret.y + caret.height

        visible: textArea.enteringEmoji && root.emojiSuggestions.length > 0 && !d.emojiDismissed

        background: Rectangle {
            color: "white"
            border.color: "#cccccc"
            radius: 4
        }

        contentItem: ListView {
            id: emojiList

            implicitWidth: 260
            implicitHeight: Math.min(contentHeight, 8 * 32)
            clip: true
            model: root.emojiSuggestions

            onCountChanged: currentIndex = 0
            onVisibleChanged: currentIndex = 0

            delegate: ItemDelegate {
                required property int index
                required property var modelData

                width: ListView.view.width
                highlighted: ListView.isCurrentItem

                contentItem: Row {
                    spacing: 8
                    StatusEmoji {
                        width: 20
                        height: 20
                        emoji: modelData.emoji
                    }
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: modelData.shortname
                        elide: Text.ElideRight
                    }
                }

                HoverHandler {
                    onHoveredChanged: if (hovered) emojiList.currentIndex = parent.index
                }
                onClicked: root.acceptEmoji(modelData.unicode)
            }
        }
    }

    SpellCheckStore {
        id: spellCheckSettings
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 12

        SplitView {
            orientation: Qt.Vertical

            Layout.fillWidth: true
            Layout.fillHeight: true

            // Input (left) and static HTML render (right), side by side, 50% each.
            RowLayout {
                SplitView.fillHeight: true
                SplitView.minimumHeight: 160

                spacing: 12

                ColumnLayout {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    Layout.preferredWidth: 1

                    spacing: 4

                    Label {
                        Layout.fillWidth: true
                        font.bold: true
                        text: "Input:"
                    }

                    ScrollView {
                        id: scrollView

                        Layout.fillWidth: true
                        Layout.fillHeight: true

                        contentWidth: availableWidth

                        ChatTextArea {
                            id: textArea

                            background: Rectangle {
                                color: root.Theme.palette.background
                                radius: 4
                            }

                            textMargin: 10
                            font.pixelSize: fontSizeSlider.value
                            codeBackground: root.Theme.palette.baseColor4
                            quoteBarVisible: quoteBarSwitch.checked
                            asciiEmojiConversion: asciiEmojiSwitch.checked

                            characterLimit: limitSpinBox.value
                            onAttemptToExceedHardLimit: limitInfo.hitCount++

                            inlineLinksEnabled: inlineLinksSwitch.checked
                            // Stands in for InlineLinkResolver.links.
                            inlineLinks: inlineLinksSwitch.checked ? {
                                "https://status.app/c/G00AAGS2#zQ3shZeEJqTC1xhGUjxuS4rtHSrhJ8vUYp64v6qWkLpvdy9L9":
                                    {title: "Status", path: [], trailingIcons: []},
                                "https://status.app/cc/G-EAAAh#zQ3shZeEJqTC1xhGUjxuS4rtHSrhJ8vUYp64v6qWkLpvdy9L9":
                                    {title: "Status", path: [{text: "# general"}, {text: "Release plan", icon: "thread"}],
                                     trailingIcons: []},
                                "https://status.app/c/GwkAAOQ#zQ3shRtpmQBpR4Tk7HJQ6YsBtHGtS3hCDkbHvWEUWJAWb7Hb6":
                                    {title: "Secret club", emoji: "🔒", path: [{text: "# no access"}], trailingIcons: []}
                            } : ({})
                            onInlineLinkClicked: url => inlineLinksInfo.lastClicked = url

                            spellCheckEnabled: spellCheckSettings.enabled
                            spellCheckDictsDir: spellCheckSettings.spellCheckDictsDir
                            spellCheckLanguages: spellCheckSettings.activeLanguages
                            spellCheckSkipCapitalizedWords: spellCheckSettings.skipCapitalizedWords

                            // Mention/emoji-suggestions navigation is handled here (in the page),
                            // not inside ChatTextArea. These attached handlers coexist with
                            // the component's own Keys.onPressed and only act while a popup is
                            // open; otherwise the keys pass through to the editor. The two popups
                            // are mutually exclusive ("@" vs ":" tokens).
                            Keys.onUpPressed: (event) => {
                                // Stop at the first item (no wrap-around).
                                if (suggestionsPopup.visible) {
                                    suggestionsList.currentIndex =
                                        Math.max(suggestionsList.currentIndex - 1, 0)
                                    event.accepted = true
                                } else if (emojiPopup.visible) {
                                    emojiList.currentIndex =
                                        Math.max(emojiList.currentIndex - 1, 0)
                                    event.accepted = true
                                } else {
                                    event.accepted = false
                                }
                            }
                            Keys.onDownPressed: (event) => {
                                // Stop at the last item (no wrap-around).
                                if (suggestionsPopup.visible) {
                                    suggestionsList.currentIndex =
                                        Math.min(suggestionsList.currentIndex + 1,
                                                 suggestionsList.count - 1)
                                    event.accepted = true
                                } else if (emojiPopup.visible) {
                                    emojiList.currentIndex =
                                        Math.min(emojiList.currentIndex + 1,
                                                 emojiList.count - 1)
                                    event.accepted = true
                                } else {
                                    event.accepted = false
                                }
                            }
                            Keys.onReturnPressed: (event) => root.onReturnOrEnter(event)
                            Keys.onEnterPressed: (event) => root.onReturnOrEnter(event)
                            Keys.onTabPressed: (event) => root.acceptOrPassSuggestion(event)
                            Keys.onEscapePressed: (event) => {
                                if (suggestionsPopup.visible) {
                                    d.dismissed = true
                                    event.accepted = true
                                } else if (emojiPopup.visible) {
                                    d.emojiDismissed = true
                                    event.accepted = true
                                } else {
                                    event.accepted = false
                                }
                            }
                        }
                    }
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    Layout.preferredWidth: 1

                    spacing: 4

                    Label {
                        Layout.fillWidth: true
                        font.bold: true
                        text: `ChatTextItem render (${selectableSwitch.checked ? "" : "not "}selectable):`
                    }

                    ScrollView {
                        id: htmlScroll

                        Layout.fillWidth: true
                        Layout.fillHeight: true

                        contentWidth: availableWidth

                        Control {
                            id: preview
                            width: htmlScroll.availableWidth
                            padding: 10
                            background: Rectangle { color: root.Theme.palette.background; radius: 4 }

                            contentItem: ChatTextItem {
                                id: chatTextPreview

                                appearance: ChatTextAppearance {
                                    font.family: Fonts.baseFont.family
                                    font.pixelSize: textArea.font.pixelSize
                                    color: root.Theme.palette.directColor1
                                    linkColor: root.Theme.palette.primaryColor1
                                    hoverHighlightColor: root.Theme.palette.primaryColor3
                                    codeFontFamily: Fonts.codeFont.family
                                    mentionColor: root.Theme.palette.primaryColor1
                                    mentionBackground: root.Theme.palette.baseColor2
                                    inlineLinkColor: root.Theme.palette.primaryColor1
                                    inlineLinkBackground: root.Theme.palette.baseColor2
                                    quoteColor: root.Theme.palette.baseColor1
                                    codeBackground: root.Theme.palette.baseColor4
                                    codeBorderColor: root.Theme.palette.baseColor2
                                    quoteBarColor: quoteBarSwitch.checked
                                                   ? root.Theme.palette.baseColor1 : "transparent"
                                    selectionColor: preview.palette.highlight
                                    lineHeight: 22
                                    editedMarkerFontSize: root.Theme.tertiaryTextFontSize
                                    editedMarkerColor: root.Theme.palette.baseColor1
                                    emojiOnlyPixelSize: Math.round(font.pixelSize * 2.2)
                                }

                                selectable: selectableSwitch.checked
                                edited: editedSwitch.checked
                                segments: {
                                    textArea.text
                                    const text = StringUtils.expandAsciiEmoticonShortcuts(
                                        textArea.sendableText())
                                    return MarkdownUtils.toChatTextSegments(
                                        text, mentionResolver.resolveFor(text), textArea.formatUnclosedCodeFence)
                                }
                                onLinkActivated: href => {
                                    chatTextPreview.highlightedLink = href
                                    if (href.indexOf("://") >= 0 || href.startsWith("//")) {
                                        root.showClickBubble("Link: " + href)
                                    } else {
                                        const name = mentionResolver.resolveFor("@" + href)[href]
                                        root.showClickBubble("Mention: @" + (name || href))
                                    }
                                }
                            }
                            HoverHandler { id: documentHover }
                            Popup {
                                id: documentBubble
                                property string message
                                padding: 8
                                closePolicy: Popup.NoAutoClose
                                contentItem: Text { text: documentBubble.message; color: "white" }
                                background: Rectangle { color: "#333333"; radius: 6 }
                                Timer { id: documentBubbleTimer; interval: 1500; onTriggered: documentBubble.close() }
                            }
                        }
                    }
                }
            }

            ColumnLayout {
                SplitView.preferredHeight: 200
                SplitView.minimumHeight: 80

                visible: debugSwitch.checked
                spacing: 4

                Text {
                    Layout.fillWidth: true
                    font.bold: true
                    text: "AST dump:"
                }

                ScrollView {
                    Layout.fillWidth: true
                    Layout.fillHeight: true

                    contentWidth: availableWidth

                    TextArea {
                        readOnly: true
                        wrapMode: TextEdit.NoWrap
                        font.family: Fonts.codeFont.family
                        font.pixelSize: 13
                        text: MarkdownUtils.dumpAst(textArea.text,
                                                    textArea.formatUnclosedCodeFence,
                                                    rangesSwitch.checked)
                    }
                }
            }

            ColumnLayout {
                SplitView.preferredHeight: 160
                SplitView.minimumHeight: 80

                visible: debugSwitch.checked
                spacing: 4

                Label {
                    Layout.fillWidth: true
                    font.bold: true
                    text: "detected links:"
                }

                ListView {
                    id: linksListView

                    Layout.fillWidth: true
                    Layout.fillHeight: true

                    clip: true
                    model: textArea.linksModel

                    delegate: Label {
                        width: ListView.view.width
                        text: model.text + " @ " + model.start + " +" + model.length

                        elide: Text.ElideMiddle

                        MouseArea {
                            id: linkMouseArea

                            hoverEnabled: true

                            anchors.fill: parent
                        }

                        Rectangle {
                            parent: textArea

                            z: -1

                            visible: linkMouseArea.containsMouse

                            readonly property rect position: {
                                textArea.text
                                textArea.contentWidth

                                const start = textArea.positionToRectangle(model.start)
                                const end = textArea.positionToRectangle(model.start + model.length)

                                const rect = Qt.rect(
                                    start.x,
                                    start.y,
                                    end.x - start.x,
                                    start.height
                                )

                                return rect
                            }

                            x: position.x
                            y: position.y
                            width: position.width
                            height: position.height

                            border.color: "darkblue"
                            color: "lightblue"
                        }
                    }
                }
            }
        }

        ColumnLayout {
            Layout.fillWidth: true
            Layout.fillHeight: false

            MenuSeparator {
                Layout.fillWidth: true
            }

            Label {
                Layout.fillWidth: true
                font.bold: true
                text: "Single-line render:"
            }

            Rectangle {
                Layout.fillWidth: true
                implicitHeight: singleLinePreview.implicitHeight + 20
                color: root.Theme.palette.background
                border.color: "lightgray"
                radius: 4

                ChatSingleLineTextItem {
                    appearance: ChatTextAppearance {
                        font.family: Fonts.baseFont.family
                        font.pixelSize: fontSizeSlider.value - 2
                        color: root.Theme.palette.directColor1
                        linkColor: root.Theme.palette.primaryColor1
                        quoteColor: root.Theme.palette.baseColor1
                        codeBackground: root.Theme.palette.baseColor4
                        codeFontFamily: Fonts.codeFont.family
                        mentionColor: root.Theme.palette.mentionColor1
                        mentionBackground: root.Theme.palette.mentionColor4
                        editedMarkerFontSize: root.Theme.tertiaryTextFontSize
                        editedMarkerColor: root.Theme.palette.baseColor1
                    }

                    id: singleLinePreview
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.top: parent.top
                    anchors.margins: 10
                    clip: true
                    edited: editedSwitch.checked

                    readonly property string sourceText: {
                        textArea.text // rebuild on every edit
                        return StringUtils.expandAsciiEmoticonShortcuts(textArea.sendableText())
                    }
                    segments: MarkdownUtils.toChatTextSegments(sourceText, mentionResolver.resolveFor(sourceText))
                }
            }

            Flow {
                Layout.fillWidth: true
                spacing: 10

                Switch {
                    text: "Format unclosed code fence"
                    checked: textArea.formatUnclosedCodeFence
                    onToggled: textArea.formatUnclosedCodeFence = checked
                }
                Switch {
                    id: debugSwitch

                    text: "Show AST dump & detected links"
                }
                Switch {
                    id: rangesSwitch

                    text: "AST ranges"
                    checked: true
                    enabled: debugSwitch.checked
                }
                Switch {
                   id: quoteBarSwitch

                   text: "Quote block vertical line"
                   checked: true
                }
                Switch {
                    text: "Full line height emojis"
                    checked: textArea.fullLineHeightEmojis
                    onToggled: textArea.fullLineHeightEmojis = checked
                }
                Switch {
                    id: asciiEmojiSwitch

                    text: "Convert ASCII emoticons"
                    checked: true
                }
                Switch {
                    id: flushOnEnterSwitch

                    // Enter inserts a newline (default ChatTextArea behavior).
                    // When on, Enter mimics the chat composer's "send" by clearing the input.
                    text: "Flush on Enter"
                }
                Switch {
                    id: selectableSwitch

                    checked: true
                    text: "Selectable static text"
                }
                Switch {
                    id: editedSwitch

                    text: "Edited marker"
                }
                Switch {
                    id: inlineLinksSwitch

                    checked: true
                    text: "Link links"
                }
                Label {
                    id: inlineLinksInfo

                    property string lastClicked
                    text: lastClicked ? "Inline link clicked: " + lastClicked.slice(0, 40) + "…" : ""
                }

                // Renames the exemplary mentioned user (row 0) in the users model. The renders
                // resolve mentions through mentionResolver, so the mention in the static render updates
                // live to the new name — without touching the text.
                Button {
                    text: "Rename mentioned user"
                    focusPolicy: Qt.NoFocus
                    onClicked: usersModel.setProperty(0, "name", "Renamed-" + (++d.renameCounter))
                }
            }
            Row {
                spacing: 16
                Label { text: "In unclosed code fence:" }
                Label {
                    text: {
                        textArea.text
                        return textArea.inUnclosedCodeFence(textArea.cursorPosition) ? "true" : "false"
                    }
                }
            }

            Row {
                spacing: 16
                Label { text: "entering suggestion: " + textArea.enteringSuggestion }
                Label { text: "mentions filter: \"" + textArea.mentionsFilter + "\"" }
            }

            Row {
                spacing: 16
                Label { text: "entering emoji: " + textArea.enteringEmoji }
                Label { text: "emoji filter: \"" + textArea.emojiFilter + "\"" }
            }

            Row {
                id: limitInfo

                property int hitCount: 0

                spacing: 16
                Label {
                    text: "char limit:"
                    anchors.verticalCenter: parent.verticalCenter
                }
                SpinBox {
                    id: limitSpinBox
                    from: 1
                    to: 10000
                    value: 2000
                    editable: true
                }
                Label {
                    text: "length: " + textArea.length + ", exceed attempts: "
                          + limitInfo.hitCount
                    anchors.verticalCenter: parent.verticalCenter
                }
            }

            Row {
                spacing: 16

                Label {
                    text: "font size:"
                    anchors.verticalCenter: parent.verticalCenter
                }
                Slider {
                    id: fontSizeSlider
                    anchors.verticalCenter: parent.verticalCenter
                    from: 8
                    to: 40
                    stepSize: 1
                    value: root.Theme.primaryTextFontSize
                }
                Label {
                    text: fontSizeSlider.value + " px"
                    anchors.verticalCenter: parent.verticalCenter
                }
            }

            Label {
                Layout.fillWidth: true
                elide: Text.ElideRight
                text: "hovered link (view): " + (chatTextPreview.hoveredLink || "—")
            }

            Label {
                Layout.fillWidth: true
                elide: Text.ElideRight
                text: "highlighted link (view) - click link to highlight for 5s: "
                      + (chatTextPreview.highlightedLink || "—")

                Timer {
                    running: chatTextPreview.highlightedLink
                    interval: 5000
                    onTriggered: chatTextPreview.highlightedLink = ""
                }
            }

            Row {
                spacing: 16
                Label { text: "cursor: " + textArea.cursorPosition }
                Label {
                    readonly property bool hasSelection:
                        textArea.selectionStart !== textArea.selectionEnd
                    text: hasSelection
                          ? "selection: [" + textArea.selectionStart + ", " + textArea.selectionEnd + ")"
                          : "selection: none"
                }
            }

            // Formatting toggle buttons. The checked state reflects the formatting at the caret /
            // across the selection: with a selection from delimitersAtSelection (`sel`); with just a
            // caret from the parsed tree (nodeAt, `node`) or the raw delimiters (delimitersAt,
            // `delim`). Clicking toggles: when unchecked it adds the formatting (addFormatting); when
            // checked it removes it — across the selection (removeDelimitersAtSelection) or at the
            // caret (removeFormatting when nodeAt matched, else removeDelimitersAt).
            Row {
                spacing: 8

                function addFormatting(kind) {
                    textArea.addFormatting(textArea.selectionStart, textArea.selectionEnd, kind)
                    textArea.forceActiveFocus()
                }

                function removeFormatting(selectionKind, byNode, byDelimiters, caretKind) {
                    if (hasSelection)
                        textArea.removeDelimitersAtSelection(textArea.selectionStart,
                                                             textArea.selectionEnd, selectionKind)
                    else if (byNode)
                        textArea.removeFormatting(textArea.cursorPosition, caretKind)
                    else if (byDelimiters)
                        textArea.removeDelimitersAt(textArea.cursorPosition, caretKind)
                    textArea.forceActiveFocus()
                }

                function replaceFormatting(fromKind, toKind) {
                    textArea.replaceFormatting(textArea.cursorPosition, fromKind, toKind)
                    textArea.forceActiveFocus()
                }

                Button { id: boldButton; text: "Bold"
                         checked: hasSelection ? sel.bold : (node.bold || delim.bold)
                         onClicked: checked ? parent.removeFormatting("bold", node.bold, delim.bold, "bold")
                                            : parent.addFormatting("bold") }
                Button { id: italicButton; text: "Italic"
                         checked: hasSelection ? sel.italic : (node.italic || delim.italic)
                         onClicked: checked ? parent.removeFormatting("italic", node.italic, delim.italic, "italic")
                                            : parent.addFormatting("italic") }
                Button { id: strikethroughButton; text: "Strikethrough"
                         checked: hasSelection ? sel.strikethrough
                                               : (node.strikethrough || delim.strikethrough)
                         onClicked: checked ? parent.removeFormatting("strikethrough", node.strikethrough,
                                                                      delim.strikethrough, "strikethrough")
                                            : parent.addFormatting("strikethrough") }
                // Tri-state: empty caret/selection inserts a code span; a code span is upgraded to a
                // code block; a code block is removed.
                Button { id: codeButton; text: "Code"
                         readonly property bool hasCodeSpan: hasSelection ? sel.codeSpan
                                                                          : (node.codeSpan || delim.codeSpan)
                         readonly property bool hasCodeBlock: hasSelection ? sel.codeBlock
                                                                           : (node.codeBlock || delim.codeBlock)
                         checked: hasCodeSpan || hasCodeBlock
                         onClicked: {
                             if (hasCodeBlock)
                                 parent.removeFormatting("codeBlock", node.codeBlock,
                                                         delim.codeBlock, "codeBlock")
                             else if (hasCodeSpan)
                                 parent.replaceFormatting("codeSpan", "codeBlock")
                             else
                                 parent.addFormatting("codeSpan")
                         } }
                Button { id: quoteButton; text: "Quote"
                         checked: hasSelection ? sel.quote : node.quote
                         onClicked: checked ? parent.removeFormatting("quote", node.quote, false, "quote")
                                            : parent.addFormatting("quote") }
            }
        }
    }
}

// category: Chat
// status: good
