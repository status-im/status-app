import QtQuick
import QtTest

import StatusQ
import shared.status

import Storybook.Testing

Item {
    id: root
    width: 600
    height: 400

    readonly property string url: "https://status.app/c/G00AAGS2#zQ3shZeEJqTC1xhGUjxuS4rtHSrhJ8vUYp64v6qWkLpvdy9L9"
    readonly property string otherUrl: "https://status.app/cc/G-EAAAh#zQ3shZeEJqTC1xhGUjxuS4rtHSrhJ8vUYp64v6qWkLpvdy9L9"
    readonly property string objectChar: String.fromCharCode(0xFFFC)
    readonly property var resolved: ({
        [root.url]: {title: "Status", path: [{text: "# general"}], trailingIcons: []},
        [root.otherUrl]: {title: "Other", emoji: "🔒", path: [], trailingIcons: []}
    })

    Component {
        id: componentUnderTest

        ChatTextArea {
            anchors.fill: parent
            spellCheckEnabled: false
            inlineLinksEnabled: true
        }
    }

    Repeater {
        id: inlineLinksRepeater
        model: testCase.control ? testCase.control.inlineLinksModel : null
        delegate: Item {
            required property int position
            required property string url
        }
    }

    FontMetrics {
        id: fontMetrics
    }

    InputMethodTester {
        id: ime
    }

    SignalSpy {
        id: clickSpy
        target: testCase.control
        signalName: "inlineLinkClicked"
    }

    TestCase {
        id: testCase
        name: "ChatTextAreaInlineLinks"
        when: windowShown

        property ChatTextArea control: null

        function init() {
            control = createTemporaryObject(componentUnderTest, root)
            verify(control)
            control.forceActiveFocus()
            clickSpy.clear()
        }

        function typeText(text) {
            for (const ch of text)
                keyClick(ch)
        }

        function pills() {
            return findChildren(control, "chatTextAreaInlineLinkPill").filter(pill => pill.visible)
        }

        function findChildren(item, name) {
            let found = []
            for (const child of item.children) {
                if (child.objectName === name)
                    found.push(child)
                found = found.concat(findChildren(child, name))
            }
            return found
        }

        // Deleted, its URL dropped by the resolver, then brought back by undo:
        // the inline link still has its label.
        function test_undoneDeleteKeepsLabel() {
            control.inlineLinks = root.resolved
            control.loadText("Join " + root.url + " now")
            tryCompare(inlineLinksRepeater, "count", 1)
            control.select(4, 7)
            keyClick(Qt.Key_Delete)
            compare(inlineLinksRepeater.count, 0)
            control.inlineLinks = ({})

            keySequence(StandardKey.Undo)
            tryCompare(inlineLinksRepeater, "count", 1)
            tryVerify(() => pills().length === 1)
            verify(pills()[0].definition !== null)
        }

        // A resolver update with the same labels leaves the inline links as they are.
        function test_unchangedResolverUpdateKeepsDefinitions() {
            control.inlineLinks = root.resolved
            control.loadText("Join " + root.url + " now")
            tryVerify(() => pills().length === 1)
            const definition = pills()[0].definition
            verify(definition !== null)

            control.inlineLinks = JSON.parse(JSON.stringify(root.resolved))
            wait(50)
            verify(pills()[0].definition === definition)
        }

        // Labels resolved for one draft don't label inline links in the next.
        function test_labelsDoNotCarryAcrossDrafts() {
            control.inlineLinks = root.resolved
            control.loadText(root.url)
            tryCompare(inlineLinksRepeater, "count", 1)
            control.selectAll()
            control.copySelection()

            control.inlineLinks = ({})
            control.loadText("")
            control.pasteText()
            tryCompare(inlineLinksRepeater, "count", 1)
            tryVerify(() => pills().length === 1)
            compare(pills()[0].definition, null)
        }

        function test_disablingChipsPreventsConversionAndClipboardRestoration() {
            control.inlineLinks = root.resolved
            control.loadText(root.url)
            tryCompare(inlineLinksRepeater, "count", 1)
            control.selectAll()
            control.copySelection()

            control.inlineLinksEnabled = false
            control.inlineLinks = ({})
            control.loadText(root.url)
            wait(50)
            compare(control.text, root.url)

            control.loadText("")
            control.pasteText()
            compare(control.text, root.url)
            compare(inlineLinksRepeater.count, 0)
        }

        function test_cachedChipDefinitionDoesNotConvertNewText() {
            control.inlineLinks = root.resolved
            control.loadText(root.url)
            tryCompare(inlineLinksRepeater, "count", 1)

            control.inlineLinks = ({})
            control.insert(control.length, " " + root.url)
            control.cursorPosition = 0
            wait(50)
            compare(control.text, root.objectChar + " " + root.url)
            compare(inlineLinksRepeater.count, 1)
        }

        function test_expandingChipAtLimitPreservesDraft() {
            control.inlineLinks = root.resolved
            control.loadText(root.url + " original tail")
            tryCompare(inlineLinksRepeater, "count", 1)
            control.characterLimit = root.url.length
            verify(!control.expandInlineLink(0))
            compare(control.text, root.objectChar + " original tail")
        }

        function test_pasteSpacingAtLimitPreservesDraft() {
            control.loadText("headTAIL")
            control.characterLimit = control.length + root.url.length
            control.cursorPosition = 4
            ClipboardUtils.setText(root.url)
            control.pasteText()
            compare(control.text, "headTAIL")
        }

        function test_duplicateUrlOutsidePasteConvertsSeparately() {
            const original = root.url + " "
            control.text = original
            control.cursorPosition = control.length
            ClipboardUtils.setText(root.url)
            control.pasteText()
            control.inlineLinks = root.resolved
            tryCompare(inlineLinksRepeater, "count", 2)

            keySequence(StandardKey.Undo)
            compare(control.text, original + root.objectChar + " ")
            keySequence(StandardKey.Undo)
            compare(control.text, original)
        }

        function test_loadedLinkBecomesInlineLink() {
            control.inlineLinks = root.resolved
            const text = "Join " + root.url + " now"
            control.loadText(text)

            tryCompare(inlineLinksRepeater, "count", 1)
            compare(inlineLinksRepeater.itemAt(0).url, root.url)
            compare(control.text, "Join " + root.objectChar + " now")
            compare(control.sendableText(), text)
        }

        function test_linkOnlyDraftBecomesInlineLink() {
            control.inlineLinks = root.resolved
            control.loadText(root.url)
            tryCompare(inlineLinksRepeater, "count", 1)
            compare(control.sendableText(), root.url)
        }

        function test_unresolvedLinkStaysText() {
            control.loadText("Join " + root.url)
            wait(50)
            compare(inlineLinksRepeater.count, 0)
            compare(control.text, "Join " + root.url)
        }

        function test_typedLinkWaitsForCaretToLeave() {
            control.inlineLinks = root.resolved
            control.loadText("Join " + root.url.slice(0, -1))
            control.cursorPosition = control.length
            keyClick(root.url.slice(-1))
            wait(50)
            compare(inlineLinksRepeater.count, 0)

            keyClick(Qt.Key_Space)
            tryCompare(inlineLinksRepeater, "count", 1)
            compare(control.text, "Join " + root.objectChar + " ")
            compare(control.cursorPosition, control.length)
        }

        function test_linkResolvedLaterBecomesInlineLink() {
            control.loadText("Join " + root.url + " now")
            wait(50)
            compare(inlineLinksRepeater.count, 0)
            control.inlineLinks = root.resolved
            tryCompare(inlineLinksRepeater, "count", 1)
        }

        function test_explicitLinkStaysText() {
            control.inlineLinks = root.resolved
            const text = "[" + root.url + "](" + root.url + ") and `" + root.url + "`"
            control.loadText(text)
            wait(50)
            compare(inlineLinksRepeater.count, 0)
            compare(control.sendableText(), text)
        }

        function test_undoRestoresUrlAndDeclinesIt() {
            control.inlineLinks = root.resolved
            control.loadText("Join " + root.url + " ")
            tryCompare(inlineLinksRepeater, "count", 1)

            keySequence(StandardKey.Undo)
            compare(control.text, "Join " + root.url + " ")
            wait(50)
            compare(inlineLinksRepeater.count, 0)

            // Resolving again does not convert it back either.
            control.inlineLinks = Object.assign({}, root.resolved)
            control.cursorPosition = 0
            wait(50)
            compare(inlineLinksRepeater.count, 0)
        }

        // A pasted link converts as part of the paste: undo takes the whole
        // paste back, and the link isn't declined.
        function test_undoAfterPasteTakesWholePaste() {
            control.inlineLinks = root.resolved
            control.loadText("Join ")
            control.cursorPosition = control.length
            ClipboardUtils.setText(root.url)
            control.pasteText()
            tryCompare(inlineLinksRepeater, "count", 1)
            compare(control.text, "Join " + root.objectChar + " ")
            compare(control.cursorPosition, control.length)

            keySequence(StandardKey.Undo)
            compare(control.text, "Join ")
            compare(control.cursorPosition, control.length)

            control.pasteText()
            tryCompare(inlineLinksRepeater, "count", 1)
        }

        // Resolved only after the paste, as in the app: still part of the paste.
        function test_linkResolvedAfterPasteIsPartOfIt() {
            control.loadText("Join ")
            control.cursorPosition = control.length
            ClipboardUtils.setText(root.url)
            control.pasteText()
            wait(50)
            compare(inlineLinksRepeater.count, 0)

            control.inlineLinks = root.resolved
            tryCompare(inlineLinksRepeater, "count", 1)
            keySequence(StandardKey.Undo)
            compare(control.text, "Join ")
        }

        // Without inline links a paste is as it was: no spaces added.
        function test_pasteWithoutInlineLinksAddsNoSpaces() {
            control.inlineLinksEnabled = false
            control.loadText("ab")
            control.cursorPosition = 1
            ClipboardUtils.setText(root.url)
            control.pasteText()
            compare(control.text, "a" + root.url + "b")
        }

        function test_inlineLinkPastedWithInlineLinksOffIsSpaced_data() {
            return [
                {tag: "between letters", text: "ab", caret: 1, expected: "a " + root.url + " b"},
                {tag: "at the start", text: "ab", caret: 0, expected: root.url + " ab"},
                {tag: "at the end", text: "ab", caret: 2, expected: "ab " + root.url},
                {tag: "after a space", text: "a b", caret: 2, expected: "a " + root.url + " b"},
                {tag: "before trailing punctuation", text: "a.", caret: 1, expected: "a " + root.url + "."},
            ]
        }

        // An inline link copied into an input with inline links off is pasted as
        // its URL, kept apart from the text around it so it still reads as the link.
        function test_inlineLinkPastedWithInlineLinksOffIsSpaced(data) {
            control.inlineLinks = root.resolved
            control.loadText("Join " + root.url)
            tryCompare(inlineLinksRepeater, "count", 1)
            control.select(5, 6)
            control.copySelection()

            control.inlineLinksEnabled = false
            control.inlineLinks = {}
            control.loadText(data.text)
            control.cursorPosition = data.caret
            control.pasteText()
            compare(control.text, data.expected)
            compare(inlineLinksRepeater.count, 0)
        }

        // A link pasted and typed after before it is resolved converts later,
        // as a step of its own.
        function test_linkResolvedAfterTypingConvertsOnItsOwn() {
            control.loadText("Join:")
            control.cursorPosition = control.length
            ClipboardUtils.setText(root.url)
            control.pasteText()
            keyClick("!")
            wait(50)
            compare(inlineLinksRepeater.count, 0)

            control.inlineLinks = root.resolved
            tryCompare(inlineLinksRepeater, "count", 1)
            compare(control.text, "Join: " + root.objectChar + " !")

            keySequence(StandardKey.Undo)
            compare(control.text, "Join: " + root.url + " !")
        }

        function test_pastedLinkIsSpaced_data() {
            return [
                {tag: "between letters", text: "ab", at: 1, expected: "a # b", caret: 4},
                {tag: "empty input", text: "", at: 0, expected: "# ", caret: 2},
                {tag: "spaces around", text: "a  b", at: 2, expected: "a # b", caret: 3},
                {tag: "line start", text: "a\nb", at: 2, expected: "a\n# b", caret: 4},
                {tag: "before punctuation", text: "a.", at: 1, expected: "a # .", caret: 4}
            ]
        }

        function test_pastedLinkIsSpaced(data) {
            control.inlineLinks = root.resolved
            control.loadText(data.text)
            control.cursorPosition = data.at
            ClipboardUtils.setText(root.url)
            control.pasteText()
            tryCompare(inlineLinksRepeater, "count", 1)
            compare(control.text, data.expected.replace("#", root.objectChar))
            // After the pasted text: the inline link, and the space added after it.
            compare(control.cursorPosition, data.caret)
        }

        // Only a paste adds spaces: a loaded link converts in place.
        function test_loadedLinkIsNotSpaced() {
            control.inlineLinks = root.resolved
            control.loadText("(" + root.url + ")")
            tryCompare(inlineLinksRepeater, "count", 1)
            compare(control.text, "(" + root.objectChar + ")")
        }

        function test_expandSelectsUrlAndDeclinesIt() {
            control.inlineLinks = root.resolved
            control.loadText("Join " + root.url + " now")
            tryCompare(inlineLinksRepeater, "count", 1)

            compare(control.inlineLinkAt(5), root.url)
            compare(control.inlineLinkAt(4), "")
            verify(control.expandInlineLink(5))
            compare(control.selectedText, root.url)
            control.cursorPosition = 0
            wait(50)
            compare(inlineLinksRepeater.count, 0)
            compare(control.text, "Join " + root.url + " now")
            verify(!control.expandInlineLink(0))
        }

        // Pasting the URL over its own inline link is not turning it back: the
        // pasted URL becomes an inline link again.
        function test_urlPastedOverInlineLinkBecomesInlineLink() {
            control.inlineLinks = root.resolved
            control.loadText("Join " + root.url)
            tryCompare(inlineLinksRepeater, "count", 1)

            control.select(5, 6)
            ClipboardUtils.setText(root.url)
            control.pasteText()
            tryCompare(inlineLinksRepeater, "count", 1)
            compare(control.text, "Join " + root.objectChar + " ")
        }

        // Undoing a paste of an inline link removes it without declining its URL.
        function test_undoingPastedInlineLinkDeclinesNothing() {
            control.inlineLinks = root.resolved
            control.loadText("Join " + root.url + " ")
            tryCompare(inlineLinksRepeater, "count", 1)
            control.select(5, 6)
            control.copySelection()
            control.cursorPosition = control.length
            control.pasteText()
            tryCompare(inlineLinksRepeater, "count", 2)

            keySequence(StandardKey.Undo)
            tryCompare(inlineLinksRepeater, "count", 1)
            ClipboardUtils.setText(root.url)
            control.pasteText()
            tryCompare(inlineLinksRepeater, "count", 2)
        }

        // Editing an inline link is an undo step of its own: undo after typing at the end
        // of the URL takes the typing back first, then the expansion.
        function test_editThenTypingUndoesInSteps() {
            control.inlineLinks = root.resolved
            control.loadText(root.url)
            tryCompare(inlineLinksRepeater, "count", 1)
            verify(control.expandInlineLink(0))
            control.cursorPosition = control.length
            typeText(" x")
            compare(control.text, root.url + " x")

            keySequence(StandardKey.Undo)
            compare(control.text, root.url)
            keySequence(StandardKey.Undo)
            compare(control.text, root.objectChar)
        }

        // A link pasted right before an inline link ends at it, so it becomes an inline link too.
        function test_linkPastedBeforeInlineLinkBecomesInlineLink() {
            control.inlineLinks = root.resolved
            control.loadText(root.url)
            tryCompare(inlineLinksRepeater, "count", 1)
            control.cursorPosition = 0
            ClipboardUtils.setText(root.otherUrl)
            control.pasteText()
            tryCompare(inlineLinksRepeater, "count", 2)
            compare(control.text, root.objectChar + " " + root.objectChar)
        }

        // An inline link's URL is kept apart from what is right next to it, as the
        // inline link shows it, so it is sent as the same link.
        function test_inlineLinkIsSentApartFromItsNeighbours() {
            control.inlineLinks = root.resolved
            control.loadText(root.url + " " + root.otherUrl)
            tryCompare(inlineLinksRepeater, "count", 2)
            // Two inline links side by side, with text right before and after them.
            control.cursorPosition = 1
            keyClick(Qt.Key_Delete)
            control.cursorPosition = 0
            keyClick("a")
            control.cursorPosition = control.length
            keyClick("b")
            compare(control.text, "a" + root.objectChar + root.objectChar + "b")

            const expected = "a " + root.url + " " + root.otherUrl + " b"
            compare(control.sendableText(), expected)
            control.selectAll()
            control.copySelection()
            compare(ClipboardUtils.text, expected)

            // Whitespace and punctuation after an inline link need no space.
            control.cursorPosition = control.length - 1
            keyClick(Qt.Key_Delete)
            keyClick(".")
            compare(control.sendableText(), "a " + root.url + " " + root.otherUrl + ".")

            // Unless more follows that the link would take in.
            keyClick("x")
            compare(control.sendableText(), "a " + root.url + " " + root.otherUrl + " .x")
            keyClick(Qt.Key_Space)
            keyClick("y")
            compare(control.sendableText(), "a " + root.url + " " + root.otherUrl + " .x y")
        }

        function test_backspaceRemovesWholeInlineLink() {
            control.inlineLinks = root.resolved
            control.loadText("Join " + root.url)
            tryCompare(inlineLinksRepeater, "count", 1)
            control.cursorPosition = control.length
            keyClick(Qt.Key_Backspace)
            tryCompare(inlineLinksRepeater, "count", 0)
            compare(control.sendableText(), "Join ")

            // Typing the link again converts it again: deleting declines nothing.
            control.loadText("Join " + root.url + " ")
            tryCompare(inlineLinksRepeater, "count", 1)
        }

        function test_inlineLinkStaysWhenLinkNoLongerResolved() {
            control.inlineLinks = root.resolved
            control.loadText("Join " + root.url)
            tryCompare(inlineLinksRepeater, "count", 1)
            tryVerify(() => pills().length === 1)
            const label = findChild(pills()[0], "inlineLinkPillLabel").text

            control.inlineLinks = {}
            wait(50)
            compare(inlineLinksRepeater.count, 1)
            compare(findChild(pills()[0], "inlineLinkPillLabel").text, label)
            verify(label.includes("Status"))
            verify(label.includes("# general"))
        }

        function test_copyPasteKeepsInlineLink() {
            control.inlineLinks = root.resolved
            control.loadText("Join " + root.url)
            tryCompare(inlineLinksRepeater, "count", 1)

            control.selectAll()
            control.copySelection()
            compare(ClipboardUtils.text, "Join " + root.url)

            // Pasted into a draft that has no resolved links, it is still an inline link.
            control.inlineLinks = {}
            control.cursorPosition = control.length
            control.pasteText()
            tryCompare(inlineLinksRepeater, "count", 2)
            // Kept apart from the text after it, as the inline link shows it.
            compare(control.sendableText(), "Join " + root.url + " Join " + root.url)
        }

        function test_pasteWithMentionsDisabledKeepsInlineLink() {
            control.inlineLinks = root.resolved
            control.loadText("Join " + root.url)
            tryCompare(inlineLinksRepeater, "count", 1)
            control.insertMention(0, "@alice", "0xabc")
            tryVerify(() => control.mentionsModel.rowCount() === 1)

            control.selectAll()
            control.copySelection()

            // With mentions off the mention is pasted as its name; the inline link stays.
            control.mentionsEnabled = false
            control.inlineLinks = {}
            control.text = ""
            control.pasteText()
            tryCompare(inlineLinksRepeater, "count", 1)
            compare(control.mentionsModel.rowCount(), 0)
            compare(control.sendableText(), "@aliceJoin " + root.url)
        }

        function test_inlineLinkInCodeIsDemoted() {
            control.inlineLinks = root.resolved
            control.loadText("a " + root.url + " b")
            tryCompare(inlineLinksRepeater, "count", 1)

            control.cursorPosition = 2
            keyClick("`")
            control.cursorPosition = 4
            keyClick("`")
            tryCompare(inlineLinksRepeater, "count", 0)
            compare(control.text, "a `" + root.url + "` b")
        }

        function test_pillShowsLabelAndIcons() {
            control.inlineLinks = root.resolved
            control.loadText("Join " + root.url + " and " + root.otherUrl)
            tryCompare(inlineLinksRepeater, "count", 2)
            tryVerify(() => pills().length === 2)

            const pill = pills().find(pill => pill.url === root.url)
            tryVerify(() => pill.width > 0 && Math.abs(pill.width - pill.fullWidth) < 1)
            verify(findChildren(pill, "inlineLinkPillIcon").length === 1)
            const other = pills().find(pill => pill.url === root.otherUrl)
            verify(findChild(other, "inlineLinkPillLabel").text.includes("Other"))
        }

        function test_longInlineLinkIsCutShort() {
            control.inlineLinks = {
                [root.url]: {title: "A very long community name ".repeat(10), path: [], trailingIcons: []}
            }
            control.loadText("Join " + root.url)
            tryVerify(() => pills().length === 1)
            const pill = pills()[0]
            tryVerify(() => pill.fullWidth > control.width)
            verify(pill.x + pill.width <= control.width + 0.5)
            verify(findChild(pill, "inlineLinkPillLabel").truncated)
        }

        function test_inlineLinkResizesWhenLabelChanges() {
            control.inlineLinks = root.resolved
            control.loadText(root.url + " end")
            tryVerify(() => pills().length === 1)
            const pill = pills()[0]
            tryVerify(() => Math.abs(pill.width - pill.fullWidth) < 1)
            const width = pill.width

            control.inlineLinks = {
                [root.url]: {title: "Status with a longer name", path: [{text: "# general"}], trailingIcons: []}
            }
            tryVerify(() => pill.width > width + 10)
            tryVerify(() => Math.abs(pill.width - pill.fullWidth) < 1)
            // The text after the inline link moves with it.
            tryVerify(() => control.positionToRectangle(1).x >= pill.width - 1)
        }

        function test_inlineLinkFollowsFontSize() {
            control.inlineLinks = root.resolved
            control.loadText(root.url + " end")
            tryVerify(() => pills().length === 1)
            const pill = pills()[0]
            const icon = () => findChildren(pill, "inlineLinkPillIcon")[0]
            tryVerify(() => Math.abs(pill.width - pill.fullWidth) < 1)

            // In the input's weight, as mentions (#23378).
            verify(!findChild(pill, "inlineLinkPillLabel").font.bold)

            control.font.pixelSize = control.font.pixelSize * 2
            // Measured as the inline link measures: its label, in the input's weight, an em per icon.
            fontMetrics.font = Qt.font({family: pill.font.family, pixelSize: control.font.pixelSize})
            const label = findChild(pill, "inlineLinkPillLabel").text
            const emSpace = String.fromCharCode(0x2003)
            // The icons, the label and the inline link itself all take the new size.
            tryCompare(icon(), "width", fontMetrics.advanceWidth(emSpace))
            tryVerify(() => Math.abs(icon().x - (2 + fontMetrics.advanceWidth(label.slice(0, label.indexOf(emSpace))))) < 1)
            tryVerify(() => Math.abs(pill.fullWidth - (Math.ceil(fontMetrics.advanceWidth(label)) + 4)) < 1)
            tryVerify(() => Math.abs(pill.width - pill.fullWidth) < 1)
        }

        function test_hoverUsesHighlightTint() {
            control.inlineLinks = root.resolved
            control.loadText("Join " + root.url + " now")
            tryVerify(() => pills().length === 1)
            const pill = pills()[0]
            tryVerify(() => pill.width > 0)
            mouseMove(pill, pill.width / 2, pill.height / 2)
            const tint = pill.appearance.hoverHighlightColor
            tryVerify(() => Qt.colorEqual(pill.color, tint))
            verify(tint.a < 1)
        }

        function test_pastedInlineLinksKeepWidth() {
            control.inlineLinks = root.resolved
            control.anchors.fill = undefined
            control.width = 200
            // Pasted inline links fill lines and wrap: each keeps its width, whether
            // it ends a line or joins one.
            ClipboardUtils.setText(root.url)
            for (let i = 1; i <= 5; ++i) {
                control.pasteText()
                tryCompare(inlineLinksRepeater, "count", i)
            }
            let links = []
            tryVerify(() => (links = pills()).length === 5)
            links.sort((a, b) => a.position - b.position)
            verify(links[4].y > links[0].y)
            verify(links[0].width > 0)
            for (const link of links)
                tryVerify(() => Math.abs(link.width - links[0].width) < 1, 5000,
                          "link at %1 is %2 wide".arg(link.position).arg(link.width))
        }

        function test_clickOpensLink() {
            control.inlineLinks = root.resolved
            control.loadText("Join " + root.url + " now")
            tryVerify(() => pills().length === 1)
            const pill = pills()[0]
            tryVerify(() => pill.width > 0)
            mouseClick(pill, pill.width / 2, pill.height / 2)
            tryCompare(clickSpy, "count", 1)
            compare(clickSpy.signalArguments[0][0], root.url)
        }

        function test_doubleClickEditsInlineLink() {
            control.inlineLinks = root.resolved
            control.loadText("Join " + root.url + " now")
            tryVerify(() => pills().length === 1)
            const pill = pills()[0]
            tryVerify(() => pill.width > 0)
            // A double tap: QtTest's mouse events can't make one, as they move
            // its clock past the double-click interval after each release.
            for (let i = 0; i < 2; ++i) {
                touchEvent(pill).press(0, pill, pill.width / 2, pill.height / 2).commit()
                touchEvent(pill).release(0, pill, pill.width / 2, pill.height / 2).commit()
            }

            tryCompare(inlineLinksRepeater, "count", 0)
            compare(control.text, "Join " + root.url + " now")
            compare(control.selectedText, root.url)
            // The first click of the double-click doesn't open the link.
            wait(Application.styleHints.mouseDoubleClickInterval + 50)
            compare(clickSpy.count, 0)
        }

        function test_undoRedoOfEditKeepsCaretAtLink_data() {
            return [
                {tag: "at the end", before: "Join ", after: ""},
                {tag: "in the middle", before: "Join ", after: " now"},
            ]
        }

        // Redo puts the caret after the URL, not at the start of the text.
        function test_undoRedoOfEditKeepsCaretAtLink(data) {
            control.inlineLinks = root.resolved
            control.loadText(data.before)
            control.cursorPosition = control.length
            ClipboardUtils.setText(root.url)
            control.pasteText()
            tryCompare(inlineLinksRepeater, "count", 1)
            control.insert(control.length, data.after)
            const pos = data.before.length
            const linkEnd = pos + root.url.length

            verify(control.expandInlineLink(pos))
            compare(inlineLinksRepeater.count, 0)

            keySequence(StandardKey.Undo)
            tryCompare(inlineLinksRepeater, "count", 1)
            compare(control.cursorPosition, pos + 1)

            keySequence(StandardKey.Redo)
            tryCompare(inlineLinksRepeater, "count", 0)
            compare(control.getText(pos, linkEnd), root.url)
            compare(control.cursorPosition, linkEnd)

            keySequence(StandardKey.Undo)
            tryCompare(inlineLinksRepeater, "count", 1)
            compare(control.cursorPosition, pos + 1)
        }

        // A link declined in one draft converts in the next one loaded.
        function test_loadedTextForgetsDeclinedLinks() {
            control.inlineLinks = root.resolved
            control.loadText("Join " + root.url + " now")
            tryCompare(inlineLinksRepeater, "count", 1)
            verify(control.expandInlineLink(5))
            compare(inlineLinksRepeater.count, 0)

            control.loadText("Also " + root.url + " here")
            tryCompare(inlineLinksRepeater, "count", 1)
        }

        // IME composition before an inline link moves it along and keeps its
        // width: the composed text is in the layout, not in the document.
        function test_preeditBeforeInlineLinkKeepsIt_data() {
            return [
                {tag: "earlier in the line", caret: 2},
                {tag: "right before it", caret: 5}
            ]
        }

        function test_preeditBeforeInlineLinkKeepsIt(data) {
            control.inlineLinks = root.resolved
            control.loadText("Join " + root.url + " now")
            tryVerify(() => pills().length === 1)
            const pill = pills()[0]
            tryVerify(() => pill.width > 0 && Math.abs(pill.width - pill.fullWidth) < 1)
            const x = pill.x
            const width = pill.width

            control.cursorPosition = data.caret
            ime.setPreedit(control, "hello")
            tryVerify(() => pill.x > x + 1, 1000, "the inline link moves after the composed text")
            tryVerify(() => Math.abs(pill.width - width) < 1, 1000, "the inline link keeps its width")

            ime.setPreedit(control, "")
            tryVerify(() => Math.abs(pill.x - x) < 1)
            tryVerify(() => Math.abs(pill.width - width) < 1)
        }

        function test_readOnlyInlineLinkIsNotEdited() {
            control.inlineLinks = root.resolved
            control.loadText("Join " + root.url)
            tryCompare(inlineLinksRepeater, "count", 1)
            control.readOnly = true
            verify(!control.expandInlineLink(5))
            compare(inlineLinksRepeater.count, 1)
        }
    }
}
