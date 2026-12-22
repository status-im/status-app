import QtQuick
import QtTest

import StatusQ
import shared.status

import Storybook.Testing

Item {
    id: root
    width: 600
    height: 400
    TextDocumentTester { id: documentTester }

    Component {
        id: componentUnderTest

        ChatTextArea {
            anchors.fill: parent
            spellCheckDictsDir: LanguageService.spellCheckDictsDir
        }
    }

    // A plain editor used to read back the clipboard's external (plain-text) form.
    Component {
        id: plainTextEditComponent

        TextEdit {}
    }

    // Helper views to read the (highlighter-backed) models from QML. They bind to the
    // control created per-test; `.count` / `itemAt` expose row count and roles.
    Repeater {
        id: mentionsRepeater
        model: testCase.control ? testCase.control.mentionsModel : null
        delegate: Item {
            required property int position
            required property string name
            required property string pubKey
        }
    }

    Repeater {
        id: linksRepeater
        model: testCase.control ? testCase.control.linksModel : null
        delegate: Item {
            required property string text
            required property int start
            required property int length
        }
    }

    // Drives the input-method (IME) path: dispatches a real QInputMethodEvent commit to the
    // control, the way an on-screen keyboard delivers text (e.g. Android's virtual-keyboard
    // context-menu "Paste").
    InputMethodTester {
        id: imeTester
    }

    SignalSpy {
        id: limitSpy
        target: testCase.control
        signalName: "attemptToExceedHardLimit"
    }

    SignalSpy {
        id: pasteImageSpy
        target: testCase.control
        signalName: "pasteImageRequested"
    }

    SignalSpy {
        id: spellingIssuesSpy
        target: testCase.control ? testCase.control.spellChecker : null
        signalName: "issuesChanged"
    }

    SignalSpy {
        id: spellingFinishedSpy
        target: testCase.control ? testCase.control.spellChecker : null
        signalName: "checkFinished"
    }

    TestCase {
        id: testCase
        name: "ChatTextArea"
        when: windowShown

        property ChatTextArea control: null

        function init() {
            control = createTemporaryObject(componentUnderTest, root)
            verify(control)
        }

        function test_spellCheck_waitsForCompletedWord() {
            control.forceActiveFocus()
            keyClick(Qt.Key_W)
            keyClick(Qt.Key_R)
            keyClick(Qt.Key_L)
            keyClick(Qt.Key_D)
            verify(waitForRendering(control))
            compare(control.spellChecker.issues.length, 0)
            keyClick(Qt.Key_Space)
            tryVerify(() => control.spellChecker.issues.length === 1)
            compare(control.spellChecker.issues[0].word, "wrld")
        }

        function test_spellCheck_typingIntoFlaggedWordKeepsUnderline() {
            control.forceActiveFocus()
            keyClick(Qt.Key_T)
            keyClick(Qt.Key_H)
            keyClick(Qt.Key_R)
            keyClick(Qt.Key_E)
            keyClick(Qt.Key_E)
            keyClick(Qt.Key_E)
            keyClick(Qt.Key_Space)
            tryVerify(() => control.spellChecker.issues.length === 1)
            keyClick(Qt.Key_Left)
            keyClick(Qt.Key_E)
            compare(control.text, "threeee ")
            compare(control.spellChecker.issues.length, 1)
            compare(control.spellChecker.issues[0].length, 7)
            tryVerify(() => !control.spellChecker.checkPending)
            compare(control.spellChecker.issues.length, 1)
            compare(control.spellChecker.issues[0].word, "threeee")
        }

        function test_spellCheck_ignoresStrikethrough() {
            control.text = "~~wrld~~ wrld "
            control.cursorPosition = control.length
            tryVerify(() => control.spellChecker.issues.length === 1)
            compare(control.spellChecker.issues[0].start, 9)
            verify(!documentTester.formatAt(control.textDocument, 4).spelling)
            verify(documentTester.formatAt(control.textDocument, 4).strikethrough)
        }

        function test_spellCheck_preservesInlineMentionGeometry() {
            control.spellCheckEnabled = false
            control.text = "hello "
            control.insertMention(control.length, "@alice", "0xabc")
            control.insert(control.length, " wrld ")
            control.cursorPosition = control.length
            let pill = null
            tryVerify(() => (pill = findChild(control, "chatTextAreaMentionPill")) && pill.width > 0)
            const before = [pill.x, pill.y, pill.width, pill.height]

            control.spellCheckEnabled = true
            tryVerify(() => control.spellChecker.issues.length === 1)
            waitForRendering(control)
            pill = findChild(control, "chatTextAreaMentionPill")
            verify(pill)
            compare([pill.x, pill.y, pill.width, pill.height], before)
        }

        function test_pastedMentionsKeepWidth() {
            control.spellCheckEnabled = false
            control.anchors.fill = undefined
            const findPills = (item) => {
                let found = []
                for (const child of item.children) {
                    if (child.objectName === "chatTextAreaMentionPill")
                        found.push(child)
                    found = found.concat(findPills(child))
                }
                return found
            }
            control.width = 200
            // Pasted copies of a mention fill lines and wrap: each pill keeps
            // the mention's width, whether it ends a line or joins one.
            control.insertMention(0, "@alice", "0xabc")
            control.selectAll()
            control.copySelection()
            control.cursorPosition = control.length
            for (let i = 0; i < 5; ++i)
                control.pasteText()
            let pills = []
            tryVerify(() => (pills = findPills(control)).length === 6)
            pills.sort((a, b) => a.position - b.position)
            verify(pills[5].y > pills[0].y)
            verify(pills[0].width > 0)
            for (const pill of pills)
                tryVerify(() => Math.abs(pill.width - pills[0].width) < 1, 5000,
                          "pill at %1 is %2 wide".arg(pill.position).arg(pill.width))
        }

        function test_spellCheck_preservesQuoteBarGeometry() {
            control.text = "> hello world\n> breaksss "
            control.cursorPosition = control.length
            tryVerify(() => control.spellChecker.issues.length === 1)
            waitForRendering(control)
            let quoteBar = null
            tryVerify(() => (quoteBar = findChild(control, "chatTextAreaQuoteBar")) !== null)
            compare(quoteBar.startPosition, 0)
            compare(quoteBar.endPosition, control.length)
            verify(quoteBar.lastRect.y > quoteBar.startRect.y,
                   "Last quoted line should be below the first line")
            verify(quoteBar.height >= control.font.pixelSize * 2,
                   "Quote bar must span both lines in a quote block: %1".arg(quoteBar.height))
            const before = [quoteBar.x, quoteBar.y, quoteBar.width, quoteBar.height]

            control.spellCheckEnabled = false
            tryVerify(() => control.spellChecker.issues.length === 0)
            waitForRendering(control)
            quoteBar = findChild(control, "chatTextAreaQuoteBar")
            verify(quoteBar)
            compare([quoteBar.x, quoteBar.y, quoteBar.width, quoteBar.height], before)
        }

        function test_spellCheck_undoRedo_data() {
            return [{tag: "direct", shortcut: false}, {tag: "shortcut", shortcut: true}]
        }

        function test_spellCheck_undoRedo(data) {
            control.forceActiveFocus()
            control.text = "wrld "
            control.cursorPosition = control.length
            tryVerify(() => control.spellChecker.issues.length === 1)
            control.spellChecker.requestSuggestions(1)
            tryVerify(() => !control.spellChecker.suggestionsPending)
            control.replaceSpellingSuggestion("world")
            compare(control.text, "world ")
            compare(control.spellChecker.issues.length, 0)
            if (data.shortcut)
                keySequence(StandardKey.Undo)
            else
                control.undo()
            compare(control.text, "wrld ")
            tryVerify(() => control.spellChecker.issues.length === 1)
            spellingFinishedSpy.clear()
            if (data.shortcut)
                keySequence(StandardKey.Redo)
            else
                control.redo()
            compare(control.text, "world ")
            tryVerify(() => spellingFinishedSpy.count > 0)
            tryVerify(() => control.spellChecker.issues.length === 0)
        }

        function test_spellCheck_redoWithoutBoundary() {
            control.forceActiveFocus()
            control.insert(0, "wrld")
            control.cursorPosition = control.length
            verify(waitForRendering(control))
            compare(control.spellChecker.issues.length, 0)
            control.undo()
            compare(control.text, "")
            control.redo()
            compare(control.text, "wrld")
            tryVerify(() => control.spellChecker.issues.length === 1)
            control.undo()
            spellingFinishedSpy.clear()
            keyClick(Qt.Key_A)
            verify(waitForRendering(control))
            compare(spellingFinishedSpy.count, 0, "A new edit after undo is not redo")
        }

        function test_spellCheck_visibleUnderline_data() {
            return [
                {tag: "qt-red", renderType: TextEdit.QtRendering, underlineColor: "#ff0000"},
                {tag: "qt-green", renderType: TextEdit.QtRendering, underlineColor: "#12ab34"},
                {tag: "native-red", renderType: TextEdit.NativeRendering, underlineColor: "#ff0000"},
                {tag: "native-green", renderType: TextEdit.NativeRendering, underlineColor: "#12ab34"}
            ]
        }

        function test_spellCheck_visibleUnderline(data) {
            control.renderType = data.renderType
            control.spellCheckUnderlineColor = data.underlineColor
            control.forceActiveFocus()
            control.text = "This is a trpo"
            control.cursorPosition = control.length
            verify(waitForRendering(control))
            compare(control.spellChecker.issues.length, 0)
            keyClick(Qt.Key_Space)
            tryVerify(() => control.spellChecker.issues.length === 1)
            compare(control.spellChecker.issues[0].word, "trpo")
            verify(waitForRendering(control))

            function underlinePixels() {
                const image = grabImage(control)
                const color = control.spellCheckUnderlineColor
                const tolerance = 30
                let count = 0
                for (let y = 0; y < image.height; ++y) {
                    for (let x = 0; x < image.width; ++x) {
                        if (Math.abs(image.red(x, y) - color.r * 255) < tolerance
                                && Math.abs(image.green(x, y) - color.g * 255) < tolerance
                                && Math.abs(image.blue(x, y) - color.b * 255) < tolerance)
                            ++count
                    }
                }
                return count
            }

            tryVerify(() => underlinePixels() > 0, 1000, "Completed typo must have an underline in the configured color")
            spellingIssuesSpy.clear()
            for (const key of [Qt.Key_Left, Qt.Key_Right]) {
                for (let step = 0; step < 6; ++step) {
                    keyClick(key)
                    compare(control.spellChecker.issues.length, 1)
                    verify(waitForRendering(control))
                    verify(underlinePixels() > 0, "Caret navigation must keep the visible underline")
                }
            }
            compare(spellingIssuesSpy.count, 0, "Caret navigation must not clear or recompute issues")
            control.cursorPosition = control.length
            for (const key of [Qt.Key_H, Qt.Key_E, Qt.Key_L, Qt.Key_L, Qt.Key_O]) {
                keyClick(key)
                verify(waitForRendering(control))
                verify(underlinePixels() > 0, "Typing another word must keep the existing underline")
                compare(spellingIssuesSpy.count, 0, "Letters must not clear existing spelling issues")
            }
            control.spellCheckEnabled = false
            tryVerify(() => underlinePixels() === 0, 1000, "Disabling spell check must remove the underline")
        }

        function test_spellCheck_imeComposition() {
            control.forceActiveFocus()
            control.text = "wrld "
            control.cursorPosition = 2
            imeTester.setPreedit(control, "o")
            compare(control.spellChecker.composing, true)
            verify(waitForRendering(control))
            compare(control.spellChecker.issues.length, 0)
            imeTester.setPreedit(control, "")
            control.cursorPosition = control.length
            tryVerify(() => control.spellChecker.issues.length === 1)
        }

        function test_spellCheck_correctionPreservesReverseSelection() {
            control.text = "hello wrld friend "
            control.select(18, 11)
            tryVerify(() => control.spellChecker.issues.length === 1)
            control.spellChecker.requestSuggestions(7)
            tryVerify(() => !control.spellChecker.suggestionsPending)
            control.replaceSpellingSuggestion("world")
            compare(control.text, "hello world friend ")
            compare(control.selectedText, "friend ")
            compare(control.cursorPosition, 12)
        }

        function test_spellCheck_correctionRespectsLimit() {
            control.text = "wrld "
            control.cursorPosition = control.length
            control.characterLimit = control.length
            tryVerify(() => control.spellChecker.issues.length === 1)
            control.spellChecker.requestSuggestions(1)
            tryVerify(() => !control.spellChecker.suggestionsPending)
            limitSpy.clear()
            control.replaceSpellingSuggestion("world")
            compare(control.text, "wrld ")
            compare(limitSpy.count, 1)
        }

        // ── triple-backtick interception ────────────────────────────────────────

        // Typing the 3rd backtick right after "``" completes the fence as "```",
        // performed as our own edit (see TextDocumentUtils.handleTripleBacktick).
        function test_tripleBacktick_completesFence() {
            control.text = "``"
            control.cursorPosition = 2
            control.forceActiveFocus()

            keyClick(Qt.Key_QuoteLeft)

            compare(control.text, "```")
            compare(control.cursorPosition, 3)
        }

        // Without two preceding backticks the keystroke inserts normally.
        function test_tripleBacktick_normalInsertWhenNotTwoBackticks() {
            control.text = "ab"
            control.cursorPosition = 2
            control.forceActiveFocus()

            keyClick(Qt.Key_QuoteLeft)

            compare(control.text, "ab`")
        }

        // With an active selection the interception is suppressed; the typed backtick
        // replaces the selection.
        function test_tripleBacktick_suppressedWithSelection() {
            control.text = "``"
            control.select(0, 2)
            control.forceActiveFocus()

            keyClick(Qt.Key_QuoteLeft)

            compare(control.text, "`")
        }

        // ── Shift+Enter behaves like Enter (no soft U+2028 line separator) ──────

        // Outside a quote, Shift+Enter inserts a real newline (a new block), not a U+2028
        // soft line separator that would stay inside the current block.
        function test_shiftEnter_insertsNewlineNotSoftBreak() {
            control.text = "ab"
            control.cursorPosition = 2
            control.forceActiveFocus()

            keyClick(Qt.Key_Return, Qt.ShiftModifier)

            compare(control.text, "ab\n")
            verify(control.text.indexOf("\u2028") === -1)
        }

        // Inside a quote, Shift+Enter continues the quote exactly like Enter ("\n> ").
        function test_shiftEnter_continuesQuoteLikeEnter() {
            control.text = "> hi"
            control.cursorPosition = 4
            control.forceActiveFocus()

            keyClick(Qt.Key_Return, Qt.ShiftModifier)

            compare(control.text, "> hi\n> ")
        }

        // ── insertMention ───────────────────────────────────────────────────────

        // A mention is one embedded object (ObjectReplacementCharacter, U+FFFC).
        function test_insertMention_insertsObjectChar() {
            control.text = ""
            control.insertMention(0, "@alice", "0xabc")

            compare(control.length, 1)
            compare(control.getText(0, 1).charCodeAt(0), 0xFFFC)
        }

        // insertMention surfaces in the exposed mentionsModel with its roles.
        function test_insertMention_populatesMentionsModel() {
            control.text = ""
            control.insertMention(0, "@alice", "0xabc")

            tryCompare(mentionsRepeater, "count", 1)

            const item = mentionsRepeater.itemAt(0)
            verify(item)
            compare(item.position, 0)
            compare(item.name, "@alice")
            compare(item.pubKey, "0xabc")
        }

        // ── textual round-trip: getText / loadText ──────────────────────────────

        // getText() serializes each mention pill to its "@"+pubKey wire form.
        function test_getText_serializesMentionToPubKey() {
            control.text = ""
            control.insertMention(0, "@alice", "0xabc")
            compare(control.sendableText(), "@0xabc")
        }

        // loadText() detects textual mentions and rebuilds them as pills (name resolved from the
        // supplied map); getText() then round-trips back to the same wire text.
        function test_loadText_buildsPillsAndRoundTrips() {
            const key = "0x04" + "a".repeat(128) // a detectable uncompressed key
            const names = {}
            names[key] = "Alice"
            names["0x00001"] = "everyone"

            const wire = "hi @" + key + " and @0x00001 done"
            control.loadText(wire, names)

            tryCompare(mentionsRepeater, "count", 2)

            const a = mentionsRepeater.itemAt(0)
            const b = mentionsRepeater.itemAt(1)
            compare(a.pubKey, key)
            compare(a.name, "@Alice")
            compare(b.pubKey, "0x00001")
            compare(b.name, "@everyone")

            compare(control.sendableText(), wire)
        }

        // A pill directly followed by punctuation (#23430 ")", #23380 "'s") is sent as
        // "@0x…" glued to that text; loading it back must still give pills, not raw keys.
        function test_mentionFollowedByPunctuation_roundTrips_data() {
            return [
                { tag: "closing paren", before: "(", after: ")" },
                { tag: "apostrophe s", before: "", after: "'s reply" },
                { tag: "everyone + paren", before: "(", after: ")", everyone: true },
                { tag: "everyone + apostrophe", before: "", after: "'s", everyone: true },
            ]
        }
        function test_mentionFollowedByPunctuation_roundTrips(data) {
            const key = data.everyone ? "0x00001" : "0x04" + "c".repeat(128)
            control.text = ""
            control.insert(0, data.before)
            control.insertMention(control.length, "@alice", key)
            control.insert(control.length, data.after)

            const wire = data.before + "@" + key + data.after
            compare(control.sendableText(), wire)

            // start from an empty editor, so the pill below comes from loadText() alone
            control.text = ""
            tryCompare(mentionsRepeater, "count", 0)

            const names = {}
            names[key] = "Alice"
            control.loadText(wire, names)
            tryCompare(mentionsRepeater, "count", 1)
            compare(mentionsRepeater.itemAt(0).pubKey, key)
            compare(mentionsRepeater.itemAt(0).name, "@Alice")
            compare(control.sendableText(), wire)
        }

        // An id directly followed by a letter or a digit is plain text (same as in status-go).
        function test_mentionFollowedByLetterOrDigit_isPlainText_data() {
            return [
                { tag: "letters", id: "0x04" + "c".repeat(128), after: "xyz" },
                { tag: "everyone + letter", id: "0x00001", after: "s" },
                { tag: "everyone + hex", id: "0x00001", after: "f3a9c" },
            ]
        }
        function test_mentionFollowedByLetterOrDigit_isPlainText(data) {
            const names = {}
            names[data.id] = "Alice"
            const wire = "@" + data.id + data.after
            control.loadText(wire, names)
            compare(control.sendableText(), wire)
            compare(control.text, wire)
            compare(mentionsRepeater.count, 0)
        }

        // ── a mention is kept apart from a letter or a digit ───────────────────────

        // Fills the input with `before`, a pill and `after`; the caret goes right after the pill.
        function setMentionText(before, after) {
            control.text = before
            control.insertMention(control.length, "@alice", "0xabc")
            control.insert(control.length, after)
            control.forceActiveFocus()
            control.cursorPosition = before.length + 1
            tryCompare(mentionsRepeater, "count", 1)
        }

        function test_typingAfterMention_data() {
            return [
                { tag: "lower case letter", key: "a", expected: " a" },
                { tag: "upper case letter", key: "A", expected: " A" },
                { tag: "digit", key: "7", expected: " 7" },
                { tag: "apostrophe", key: "'", expected: "'" },
                { tag: "closing paren", key: ")", expected: ")" },
                { tag: "underscore", key: "_", expected: "_" },
                { tag: "space", key: " ", expected: " " },
            ]
        }
        function test_typingAfterMention(data) {
            setMentionText("hi ", "")
            keyClick(data.key)
            compare(control.sendableText(), "hi @0xabc" + data.expected)
            compare(control.cursorPosition, control.length)
            keyClick("b")
            compare(control.sendableText(), "hi @0xabc" + data.expected + "b")
        }

        function test_typingAfterMention_replacesSelection() {
            setMentionText("", " foo bar")
            control.select(1, 5)
            keyClick("x")
            compare(control.sendableText(), "@0xabc x bar")
            compare(control.cursorPosition, 3)
        }

        function test_typingAwayFromMention_addsNoSpace() {
            setMentionText("a", " b")
            control.cursorPosition = 1 // right before the pill
            keyClick("x")
            compare(control.sendableText(), "ax@0xabc b")
        }

        // The space goes away and comes back together with the typed text.
        function test_typingAfterMention_undoIsOneStep() {
            setMentionText("", "")
            keyClick("a")
            compare(control.sendableText(), "@0xabc a")
            keySequence(StandardKey.Undo)
            compare(control.sendableText(), "@0xabc")
            keySequence(StandardKey.Redo)
            compare(control.sendableText(), "@0xabc a")
        }

        // The space and the letter need two characters.
        function test_typingAfterMention_characterLimit() {
            setMentionText("", "")
            control.characterLimit = 2
            limitSpy.clear()
            keyClick("a")
            compare(control.sendableText(), "@0xabc")
            compare(limitSpy.count, 1)
            control.characterLimit = 3
            keyClick("a")
            compare(control.sendableText(), "@0xabc a")
        }

        function test_imeCommitAfterMention_data() {
            return [
                { tag: "word", commit: "hello", expected: " hello" },
                { tag: "cyrillic", commit: "привет", expected: " привет" },
                { tag: "letter outside the BMP", commit: "\u{1D4B3}", expected: " \u{1D4B3}" },
                { tag: "punctuation", commit: ")", expected: ")" },
                { tag: "emoji", commit: "\u{1F600}", expected: "\u{1F600}" },
            ]
        }
        function test_imeCommitAfterMention(data) {
            setMentionText("", "")
            imeTester.setPreedit(control, data.commit)
            imeTester.commit(control, data.commit)
            compare(control.sendableText(), "@0xabc" + data.expected)
            compare(control.cursorPosition, control.length)
        }

        // Removing what stands between a mention and a letter or a digit leaves a space.
        function test_deletionNextToMention_data() {
            return [
                { tag: "backspace on the space", after: " bob", caret: 2, key: Qt.Key_Backspace, expected: " bob" },
                { tag: "delete on the space", after: " bob", caret: 1, key: Qt.Key_Delete, expected: " bob" },
                { tag: "backspace before a digit", after: " 7", caret: 2, key: Qt.Key_Backspace, expected: " 7" },
                { tag: "backspace on punctuation", after: "-bob", caret: 2, key: Qt.Key_Backspace, expected: " bob" },
                { tag: "backspace on an emoji", after: "\u{1F600}bob", caret: 3, key: Qt.Key_Backspace, expected: " bob" },
                { tag: "backspace on a line break", after: "\nbob", caret: 2, key: Qt.Key_Backspace, expected: " bob" },
                { tag: "delete before a quote", after: "\n> bob", caret: 1, key: Qt.Key_Delete, expected: " bob" },
                { tag: "selection", after: " foo bar", select: 6, key: Qt.Key_Backspace, expected: " bar" },
                { tag: "cut", after: " foo bar", select: 6, key: Qt.Key_X, modifiers: Qt.ControlModifier, expected: " bar" },
                // not glued: the key works as usual
                { tag: "backspace before punctuation", after: " )", caret: 2, key: Qt.Key_Backspace, expected: ")" },
                { tag: "backspace at the end", after: " ", caret: 2, key: Qt.Key_Backspace, expected: "" },
                { tag: "one of two spaces", after: "  bob", caret: 2, key: Qt.Key_Backspace, expected: " bob" },
            ]
        }
        function test_deletionNextToMention(data) {
            setMentionText("", data.after)
            if (data.select)
                control.select(1, data.select)
            else
                control.cursorPosition = data.caret
            keyClick(data.key, data.modifiers ?? Qt.NoModifier)
            compare(control.sendableText(), "@0xabc" + data.expected)
            compare(control.cursorPosition, 1)
        }

        function test_wordDeletionNextToMention() {
            setMentionText("", " bob")
            keySequence(StandardKey.DeleteEndOfWord)
            compare(control.sendableText(), "@0xabc bob")

            setMentionText("", "-bob")
            control.cursorPosition = 2
            keySequence(StandardKey.DeleteStartOfWord)
            compare(control.sendableText(), "@0xabc bob")
        }

        // The kept space doesn't trap the caret: the next Backspace removes the mention.
        function test_backspaceOverKeptSpace_thenRemovesMention() {
            setMentionText("", " bob")
            control.cursorPosition = 2
            keyClick(Qt.Key_Backspace)
            keyClick(Qt.Key_Backspace)
            compare(control.sendableText(), " bob")
        }

        function test_deletionNextToMention_undoIsOneStep() {
            setMentionText("", "-bob")
            control.cursorPosition = 2
            keyClick(Qt.Key_Backspace)
            compare(control.sendableText(), "@0xabc bob")
            keyClick(Qt.Key_Z, Qt.ControlModifier)
            compare(control.sendableText(), "@0xabc-bob")
        }

        function test_imeDeletionNextToMention() {
            setMentionText("", " bob")
            control.cursorPosition = 2
            imeTester.replace(control, -1, 1, "")
            compare(control.sendableText(), "@0xabc bob")
            control.cursorPosition = control.length
            imeTester.replace(control, -1, 1, "")
            compare(control.sendableText(), "@0xabc bo")
        }

        function test_pasteAfterMention_data() {
            return [
                { tag: "text", text: "bob", expected: " bob" },
                { tag: "digit", text: "1", expected: " 1" },
                { tag: "punctuation", text: ", bob", expected: ", bob" },
                { tag: "leading space", text: " bob", expected: " bob" },
            ]
        }
        function test_pasteAfterMention(data) {
            setMentionText("", "")
            ClipboardUtils.setText(data.text)
            control.pasteText()
            compare(control.sendableText(), "@0xabc" + data.expected)
            compare(control.cursorPosition, control.length)
            keyClick(Qt.Key_Z, Qt.ControlModifier)
            compare(control.sendableText(), "@0xabc")
        }

        function test_pasteMentionBeforeText() {
            setMentionText("", "bob")
            control.select(0, 1)
            control.copySelection()
            control.loadText("bob", {})
            control.cursorPosition = 0
            control.pasteText()
            compare(control.sendableText(), "@0xabc bob")
        }

        function test_typingOverSelectedMention() {
            setMentionText("", " bob")
            control.select(0, 1)
            keyClick("x")
            compare(control.sendableText(), "x bob")
        }

        function test_pasteAfterMention_characterLimit() {
            setMentionText("", "")
            control.characterLimit = 4
            limitSpy.clear()
            ClipboardUtils.setText("bob")
            control.pasteText()
            compare(control.sendableText(), "@0xabc")
            compare(limitSpy.count, 1)
        }

        function test_removeFormattingNextToMention() {
            setMentionText("", "**bob**")
            control.removeFormatting(4, "bold")
            compare(control.sendableText(), "@0xabc bob")
        }

        // Unknown pub keys fall back to the pub key itself; the system tag to "everyone".
        function test_loadText_fallbackNames() {
            control.loadText("@0x00001", ({}))
            tryCompare(mentionsRepeater, "count", 1)
            compare(mentionsRepeater.itemAt(0).name, "@everyone")
            compare(control.sendableText(), "@0x00001")
        }

        // loadText() replaces the content (e.g. on a chat switch) without an undo step, so undo
        // can't bring back another chat's text (#21870); typing after the load stays undoable.
        function test_loadText_startsFreshUndoHistory() {
            control.forceActiveFocus()
            control.loadText("", ({}))
            keyClick(Qt.Key_A)
            keyClick(Qt.Key_B)
            compare(control.text, "ab")
            verify(control.canUndo)

            control.loadText("other chat draft", ({}))
            compare(control.text, "other chat draft")
            verify(!control.canUndo)
            verify(!control.canRedo)

            keySequence(StandardKey.Undo)
            compare(control.text, "other chat draft")

            control.loadText("", ({}))
            verify(!control.canUndo)
            keySequence(StandardKey.Undo)
            compare(control.text, "")

            keyClick(Qt.Key_C)
            compare(control.text, "c")
            verify(control.canUndo)
            keySequence(StandardKey.Undo)
            compare(control.text, "")
        }

        // ── emoji shortcode context (":" trigger) ───────────────────────────────

        // ":" at text start + two token chars ⇒ entering, filter is the typed shortcode.
        function test_enteringEmoji_triggersAfterTwoChars() {
            control.text = ":ab"
            control.cursorPosition = 3
            compare(control.enteringEmoji, true)
            compare(control.emojiFilter, "ab")
        }

        // A single char after ":" is not enough to trigger.
        function test_enteringEmoji_requiresTwoChars() {
            control.text = ":a"
            control.cursorPosition = 2
            compare(control.enteringEmoji, false)
        }

        // Digits and underscores are valid shortcode chars.
        function test_enteringEmoji_allowsDigitsAndUnderscore() {
            control.text = ":a_1"
            control.cursorPosition = 4
            compare(control.enteringEmoji, true)
            compare(control.emojiFilter, "a_1")
        }

        // The ":" must start a token (line start or after whitespace).
        function test_enteringEmoji_requiresTokenStart() {
            control.text = "x:ab"
            control.cursorPosition = 4
            compare(control.enteringEmoji, false)
        }

        // ":" right after whitespace triggers; filter is the text up to the caret.
        function test_enteringEmoji_afterWhitespace() {
            control.text = "hi :ab"
            control.cursorPosition = 6
            compare(control.enteringEmoji, true)
            compare(control.emojiFilter, "ab")
        }

        // A whitespace after the shortcode ends the token.
        function test_enteringEmoji_stopsAfterWhitespace() {
            control.text = ":ab "
            control.cursorPosition = 4
            compare(control.enteringEmoji, false)
        }

        // Shortcodes inside a code span are ignored.
        function test_enteringEmoji_notInCodeSpan() {
            control.text = "`:ab`"
            control.cursorPosition = 4 // between "b" and the closing backtick
            tryCompare(control, "enteringEmoji", false)
        }

        // ── mention demotion inside a (closing) code fence ──────────────────────

        // Initial document (formatUnclosedCodeFence stays off):
        //   ```        <- opening fence
        //   <mention>
        //   ``         <- incomplete closing fence
        // The fence is unclosed, so the mention is NOT yet code and stays a mention.
        // Typing the 3rd backtick completes the closing fence: the mention now sits
        // inside a closed code block and is demoted to its plain-text name. A single
        // undo must restore the original document with the mention back.
        function test_tripleBacktick_demotesMentionInClosedFence_undoRestores() {
            const M = String.fromCharCode(0xFFFC)

            control.text = "```\n"
            control.insertMention(control.length, "@alice", "0xabc") // M at index 4
            control.insert(control.length, "\n``")                   // -> ```\nM\n``
            control.forceActiveFocus()
            control.cursorPosition = control.length                  // end, after the ``

            // Unclosed fence -> still a mention.
            compare(control.text, "```\n" + M + "\n``")
            tryCompare(mentionsRepeater, "count", 1)

            // Complete the closing fence; the mention falls inside code and demotes.
            keyClick(Qt.Key_QuoteLeft)
            tryCompare(control, "text", "```\n@alice\n```")
            tryCompare(mentionsRepeater, "count", 0)

            // A single undo restores both the closing fence and the mention.
            keyClick(Qt.Key_Z, Qt.ControlModifier)
            compare(control.text, "```\n" + M + "\n``")
            tryCompare(mentionsRepeater, "count", 1)
            compare(mentionsRepeater.itemAt(0).name, "@alice")
            compare(mentionsRepeater.itemAt(0).pubKey, "0xabc")
        }

        // Mirror of the above, but the incomplete fence is the OPENING one:
        //   ``         <- incomplete opening fence
        //   <mention>
        //   ```        <- complete closing fence
        // Line 3's ``` is just a lone unclosed opener, so the mention isn't code yet.
        // Typing the 3rd backtick at the top completes the opening fence; the mention
        // now sits inside a closed code block and demotes. A single undo restores it.
        function test_tripleBacktick_completesOpeningFence_undoRestores() {
            const M = String.fromCharCode(0xFFFC)

            control.text = "``\n"
            control.insertMention(control.length, "@alice", "0xabc") // M at index 3
            control.insert(control.length, "\n```")                  // -> ``\nM\n```
            control.forceActiveFocus()
            control.cursorPosition = 2                               // end of line 1, after the ``

            // Lone opener below -> still a mention.
            compare(control.text, "``\n" + M + "\n```")
            tryCompare(mentionsRepeater, "count", 1)

            // Complete the opening fence; the mention falls inside code and demotes.
            keyClick(Qt.Key_QuoteLeft)
            tryCompare(control, "text", "```\n@alice\n```")
            tryCompare(mentionsRepeater, "count", 0)

            // A single undo restores both the opening fence and the mention.
            keyClick(Qt.Key_Z, Qt.ControlModifier)
            compare(control.text, "``\n" + M + "\n```")
            tryCompare(mentionsRepeater, "count", 1)
            compare(mentionsRepeater.itemAt(0).name, "@alice")
            compare(mentionsRepeater.itemAt(0).pubKey, "0xabc")
        }

        // Deleting a backtick can re-pair fences so a previously-outside mention ends
        // up inside code. Initial (single line, spaces around the mention):
        //   ```A``` <mention> ```
        // The first ``` pairs with the second (code block "A"); the trailing ``` is
        // unmatched, so the mention is NOT in code. Removing the first backtick leaves
        //   ``A``` <mention> ```
        // now the two remaining ``` runs pair, wrapping " <mention> " in a code block,
        // so the mention demotes.
        //
        // Deleting the first backtick is performed by ChatTextArea as a raw, joinable
        // edit, so the reactive demotion folds into the same undo command — a single
        // undo restores both the deleted backtick and the mention.
        function test_deleteBacktick_repairsFenceDemotesMention_undoRestores() {
            const M = String.fromCharCode(0xFFFC)
            const initial = "```A``` " + M + " ```"

            control.text = "```A``` "
            control.insertMention(control.length, "@alice", "0xabc")
            control.insert(control.length, " ```")            // -> ```A``` M ```
            compare(control.text, initial)
            tryCompare(mentionsRepeater, "count", 1)           // outside code -> still a mention

            control.forceActiveFocus()
            control.cursorPosition = 1
            keyClick(Qt.Key_Backspace)                         // delete the first backtick

            // Re-paired fences put the mention inside code -> demoted to plain text.
            tryCompare(control, "text", "``A``` " + "@alice" + " ```")
            tryCompare(mentionsRepeater, "count", 0)

            // A single undo restores both the deleted backtick and the mention.
            keyClick(Qt.Key_Z, Qt.ControlModifier)
            compare(control.text, initial)
            tryCompare(mentionsRepeater, "count", 1)
            compare(mentionsRepeater.itemAt(0).name, "@alice")
            compare(mentionsRepeater.itemAt(0).pubKey, "0xabc")
        }

        // Plain deletions (no backtick/mention in the removed range) fall through to
        // native handling, so consecutive backspaces keep Qt's undo coalescing: three
        // backspaces deleting "AAA" undo as a single step.
        function test_backspacePlainText_singleUndoRestores() {
            control.text = "AAA"
            control.forceActiveFocus()
            control.cursorPosition = control.length

            keyClick(Qt.Key_Backspace)
            keyClick(Qt.Key_Backspace)
            keyClick(Qt.Key_Backspace)
            compare(control.text, "")

            keyClick(Qt.Key_Z, Qt.ControlModifier) // single undo
            compare(control.text, "AAA")
        }

        // The highlighter enlarges emojis to fill the line height (they render smaller
        // than text otherwise), without making the line taller.
        function test_emoji_enlargedWithoutGrowingLine() {
            skip() // TODO: this test is failing on CI, probably because of
                   // specific emoji font metrics on the CI machine
            control.text = "AAA"
            control.forceActiveFocus()
            const plainLineH = control.positionToRectangle(0).height

            control.text = "A\u{1F60E}A" // A 😎 A; the emoji is a surrogate pair (positions 1..3)
            function emojiAdvance() {
                return control.positionToRectangle(3).x - control.positionToRectangle(1).x
            }

            // The (async) highlight grows the emoji's advance to ~the line height.
            tryVerify(() => emojiAdvance() >= plainLineH * 0.9)

            // ...but the line itself stays the same height.
            compare(control.positionToRectangle(0).height, plainLineH)
        }

        // With fullLineHeightEmojis off, the emoji keeps its base size (not grown to the line).
        function test_emoji_enlargingCanBeDisabled() {
            control.fullLineHeightEmojis = false

            control.text = "AAA"
            control.forceActiveFocus()
            const plainLineH = control.positionToRectangle(0).height

            control.text = "A\u{1F60E}A"
            const emojiAdvance = control.positionToRectangle(3).x - control.positionToRectangle(1).x

            // not enlarged -> advance stays clearly below the line height
            verify(emojiAdvance < plainLineH * 0.9)
        }

        // ── quoteBarVisible ─────────────────────────────────────────────────────

        function test_quoteBarVisible_defaultsTrueAndSettable() {
            compare(control.quoteBarVisible, true)
            control.quoteBarVisible = false
            compare(control.quoteBarVisible, false)
        }

        // ── quote continuation / atomic "> " editing ───────────────────────────

        // Enter inside a quote line starts a new "> " continuation line.
        function test_quoteEnterContinues() {
            control.text = "> A"
            control.forceActiveFocus()
            control.cursorPosition = control.length

            keyClick(Qt.Key_Return)

            compare(control.text, "> A\n> ")
            compare(control.cursorPosition, control.length)
        }

        // Enter on an empty quote line whose previous line is also an empty quote
        // line drops both, exiting the quote.
        function test_quoteDoubleEnterExits() {
            control.text = "> A\n> \n> "
            control.forceActiveFocus()
            control.cursorPosition = control.length

            keyClick(Qt.Key_Return)

            // The two trailing empty quote lines are gone; only "> A" remains quoted.
            verify(!control.text.endsWith("> "))
            compare(control.text, "> A\n")
        }

        // A single Backspace at the start of quote content removes the whole "> "
        // prefix (not the space then the ">" separately).
        function test_quoteBackspaceRemovesPrefix() {
            control.text = "> A"
            control.forceActiveFocus()
            control.cursorPosition = 2 // content start, right after "> "

            keyClick(Qt.Key_Backspace)

            compare(control.text, "A")
        }

        // The caret cannot sit inside the "> " prefix; it snaps to the content start.
        function test_quoteCaretSnap() {
            control.text = "> A"
            control.forceActiveFocus()
            control.cursorPosition = 1 // inside the "> " prefix

            tryCompare(control, "cursorPosition", 2)
        }

        // Delete at the end of a non-empty line before a quote joins the lines, dropping
        // the whole "\n> " (separator + prefix) so the content merges cleanly.
        function test_quoteDeleteJoinsNonEmptyLine() {
            control.text = "A\n> B"
            control.forceActiveFocus()
            control.cursorPosition = 1 // end of "A"

            keyClick(Qt.Key_Delete)

            compare(control.text, "AB")
        }

        // Delete at the end of an empty line before a quote removes only the paragraph
        // separator (not the "> "); the caret snap then lands at the quote content start.
        function test_quoteDeleteFromEmptyLine() {
            control.text = "\n> B"
            control.forceActiveFocus()
            control.cursorPosition = 0 // the empty first line

            keyClick(Qt.Key_Delete)

            compare(control.text, "> B")
            tryCompare(control, "cursorPosition", 2) // snapped past "> "
        }

        // Right arrow crossing into a quote line skips the "> " prefix in a single press
        // (native moves into the prefix, the caret snap forwards it to the content start).
        function test_quoteRightArrowSkipsPrefix() {
            control.text = "> A\n> B"
            control.forceActiveFocus()
            control.cursorPosition = 3 // end of the first quote line

            keyClick(Qt.Key_Right)

            tryCompare(control, "cursorPosition", 6) // content start of line 2, past "> "
        }

        // Left arrow at a quote line's content start jumps to the end of the previous
        // line rather than stepping into the "> " prefix.
        function test_quoteLeftArrowJumpsToPrevLine() {
            control.text = "> A\n> B"
            control.forceActiveFocus()
            control.cursorPosition = 6 // content start of line 2

            keyClick(Qt.Key_Left)

            compare(control.cursorPosition, 3) // end of line 1
        }

        // Outer strikethrough must not bleed onto a code span's backtick markers (they keep
        // their own kCode style). "~~`A`~~": ~~ at 0-1, ` at 2, A at 3, ` at 4, ~~ at 5-6.
        function test_codeSpanDelimitersNoStrikethroughBleed() {
            control.text = "~~`A`~~"
            control.forceActiveFocus()

            // Wait until the (async) highlight has struck the code content "A"...
            tryVerify(() => control.emphasisAt(3).strikethrough)
            // ...the backtick markers must NOT be struck.
            verify(!control.emphasisAt(2).strikethrough, "opening backtick must not be struck")
            verify(!control.emphasisAt(4).strikethrough, "closing backtick must not be struck")
        }

        // A "> " inside a code block is not a real quote line, so Enter does not start a
        // continuation — it falls through to a plain newline.
        function test_quoteNoContinuationInCodeBlock() {
            control.text = "```\n> A\n```"
            control.forceActiveFocus()
            control.cursorPosition = control.text.indexOf("A") + 1 // end of the "> A" line

            keyClick(Qt.Key_Return)

            compare(control.text, "```\n> A\n\n```") // plain newline, no new "> "
        }

        // ── mention suggestion context (enteringSuggestion / mentionsFilter) ──────

        // Sets text + caret and checks the two derived properties.
        function checkMention(text, cursor, entering, filter) {
            control.text = text
            control.forceActiveFocus()
            control.cursorPosition = cursor

            tryCompare(control, "enteringSuggestion", entering)
            tryCompare(control, "mentionsFilter", filter)
        }

        // A bare "@" (at text start) starts a suggestion with an empty filter.
        function test_mention_atStartEmptyFilter() {
            checkMention("@", 1, true, "")
        }

        // "@ab" -> entering, filter is the partial name.
        function test_mention_partialName() {
            checkMention("@ab", 3, true, "ab")
        }

        // An "@" right after a space is a valid anchor.
        function test_mention_afterSpace() {
            checkMention("hi @ab", 6, true, "ab")
        }

        // Caret in the middle of the token: filter is up to the caret.
        function test_mention_midToken() {
            checkMention("@abc", 2, true, "a")
        }

        // "@" glued to a word char (a@ab) is not a mention anchor.
        function test_mention_notAnchoredAfterWordChar() {
            checkMention("a@ab", 4, false, "")
        }

        // Whitespace between the "@" token and the caret breaks the suggestion.
        function test_mention_whitespaceBreaks() {
            checkMention("@a b", 4, false, "")
        }

        // Caret before the "@" is not entering a suggestion.
        function test_mention_caretBeforeAt() {
            checkMention("@ab", 0, false, "")
        }

        // A space-anchored "@" that lands inside an inline code span is suppressed.
        function test_mention_suppressedInCodeSpan() {
            checkMention("`a @b`", 5, false, "")
        }

        // An "@" inside a fenced code block is suppressed.
        function test_mention_suppressedInCodeBlock() {
            checkMention("```\n@ab\n```", 7, false, "")
        }

        // ── copy / cut / paste with mentions ─────────────────────────────────────

        // Builds "A<mention>B" and returns the object char for assertions.
        function makeMentionDoc() {
            const M = String.fromCharCode(0xFFFC)
            control.text = "A"
            control.insertMention(1, "@alice", "0xabc")
            control.insert(control.length, "B")
            compare(control.text, "A" + M + "B")
            tryCompare(mentionsRepeater, "count", 1)
            return M
        }

        // Copy a selection with a mention, clear, and paste it back: the mention object is
        // rebuilt (roles preserved) from the private clipboard MIME.
        function test_copyPaste_mentionRoundTrip() {
            const M = makeMentionDoc()
            control.forceActiveFocus()
            control.selectAll()
            keyClick(Qt.Key_C, Qt.ControlModifier)

            control.text = ""
            control.cursorPosition = 0
            keyClick(Qt.Key_V, Qt.ControlModifier)

            tryCompare(control, "text", "A" + M + "B")
            tryCompare(mentionsRepeater, "count", 1)
            compare(mentionsRepeater.itemAt(0).name, "@alice")
            compare(mentionsRepeater.itemAt(0).pubKey, "0xabc")
        }

        // ── mentionsEnabled: false ──────────────────────────────────────────────

        function test_mentionsDisabled_atNeverStartsAMention() {
            control.mentionsEnabled = false
            control.text = "hi @ab"
            control.forceActiveFocus()
            control.cursorPosition = 6
            compare(control.enteringSuggestion, false)
            compare(control.mentionsFilter, "")
        }

        function test_mentionsDisabled_pastingPillMimeInsertsPlainText() {
            makeMentionDoc()
            control.forceActiveFocus()
            control.selectAll()
            keyClick(Qt.Key_C, Qt.ControlModifier)

            control.mentionsEnabled = false
            control.text = ""
            control.cursorPosition = 0
            keyClick(Qt.Key_V, Qt.ControlModifier)

            tryCompare(control, "text", "A@aliceB")
            compare(mentionsRepeater.count, 0)
        }

        function test_mentionsDisabled_loadTextKeepsTextualMentions() {
            const key = "0x04" + "a".repeat(128)
            const names = {}
            names[key] = "Alice"
            const wire = "hi @" + key + " and @0x00001 done"

            control.mentionsEnabled = false
            control.loadText(wire, names)

            compare(control.text, wire)
            compare(mentionsRepeater.count, 0)
            compare(control.sendableText(), wire)
        }

        function test_mentionsDisabled_insertMentionIsNoOp() {
            control.mentionsEnabled = false
            control.text = "A"
            control.insertMention(1, "@alice", "0xabc")
            compare(control.text, "A")
            compare(mentionsRepeater.count, 0)
        }

        // Cut removes the selection (and its mention); a subsequent paste restores it.
        function test_cut_removesSelectionThenPasteRestores() {
            const M = makeMentionDoc()
            control.forceActiveFocus()
            control.selectAll()
            keyClick(Qt.Key_X, Qt.ControlModifier)

            tryCompare(control, "text", "")
            tryCompare(mentionsRepeater, "count", 0)

            control.cursorPosition = 0
            keyClick(Qt.Key_V, Qt.ControlModifier)
            tryCompare(control, "text", "A" + M + "B")
            tryCompare(mentionsRepeater, "count", 1)
        }

        // The clipboard's plain-text form renders the mention as its name, so pasting into a
        // plain editor yields "A@aliceB".
        function test_copy_externalPlainText() {
            makeMentionDoc()
            control.forceActiveFocus()
            control.selectAll()
            keyClick(Qt.Key_C, Qt.ControlModifier)

            const plain = createTemporaryObject(plainTextEditComponent, root)
            verify(plain)
            plain.forceActiveFocus()
            plain.paste()
            tryCompare(plain, "text", "A@aliceB")
        }

        // Internal round-trip of multi-line plain text: copying multiple blocks writes paragraph
        // separators into the private MIME (type-2 tokens), and pasting them back reconstructs the
        // block structure exactly.
        function test_copyPaste_multiLineRoundTrip() {
            control.text = "a\nb\nc"
            control.forceActiveFocus()
            control.selectAll()
            keyClick(Qt.Key_C, Qt.ControlModifier)

            control.text = ""
            control.cursorPosition = 0
            keyClick(Qt.Key_V, Qt.ControlModifier)

            tryCompare(control, "text", "a\nb\nc")
            compare(control.cursorPosition, control.length)
        }

        // Internal round-trip preserving a mention that sits across a paragraph break: the type-0
        // text, type-1 mention and type-2 paragraph-separator tokens all round-trip together.
        function test_copyPaste_mentionAcrossParagraphsRoundTrip() {
            const M = String.fromCharCode(0xFFFC)
            control.text = "A"
            control.insertMention(1, "@alice", "0xabc")
            control.insert(control.length, "\nB") // -> "A<mention>\nB"
            compare(control.text, "A" + M + "\nB")
            tryCompare(mentionsRepeater, "count", 1)

            control.forceActiveFocus()
            control.selectAll()
            keyClick(Qt.Key_C, Qt.ControlModifier)

            control.text = ""
            control.cursorPosition = 0
            keyClick(Qt.Key_V, Qt.ControlModifier)

            tryCompare(control, "text", "A" + M + "\nB")
            tryCompare(mentionsRepeater, "count", 1)
            compare(mentionsRepeater.itemAt(0).name, "@alice")
            compare(mentionsRepeater.itemAt(0).pubKey, "0xabc")
        }

        // A multi-line internal paste (several insertBlock/insertText tokens) collapses into a single
        // undo step: one Ctrl+Z removes the whole paste and restores the pre-paste text.
        function test_pasteInternalMultiLine_singleUndoRestores() {
            control.text = "a\nb"
            control.forceActiveFocus()
            control.selectAll()
            keyClick(Qt.Key_C, Qt.ControlModifier)

            control.text = "Z"
            control.cursorPosition = control.length
            keyClick(Qt.Key_V, Qt.ControlModifier)
            tryCompare(control, "text", "Za\nb")

            keyClick(Qt.Key_Z, Qt.ControlModifier)
            compare(control.text, "Z")
        }

        // Pasting over a selection replaces it in a single undo step: one Ctrl+Z restores the
        // replaced text directly (the selection removal and the insertion share one edit block),
        // with the caret left at the end of the restored text (not collapsed to its start).
        function test_pasteOverSelection_singleUndoRestores() {
            control.text = "abcde"
            control.forceActiveFocus()
            control.select(1, 3) // select "bc"
            ClipboardUtils.setText("XY")

            keyClick(Qt.Key_V, Qt.ControlModifier)
            tryCompare(control, "text", "aXYde")

            keyClick(Qt.Key_Z, Qt.ControlModifier)
            compare(control.text, "abcde")
            // Caret restored to the end of the originally-selected text ("bc"), not collapsed to
            // the document start.
            compare(control.cursorPosition, 3)
        }

        // ── paste into a quote block ─────────────────────────────────────────────

        // Pasting multi-line text into a quote keeps the whole paste inside the quote: the first
        // line merges into the current "> " line, every following line gains a "> " prefix. The
        // caret lands at the end of the pasted content.
        function test_pasteMultiLineIntoQuote_prefixesContinuationLines() {
            control.text = "> "
            control.forceActiveFocus()
            control.cursorPosition = 2 // quote content start, right after "> "
            ClipboardUtils.setText("a\nb\nc")

            keyClick(Qt.Key_V, Qt.ControlModifier)

            tryCompare(control, "text", "> a\n> b\n> c")
            compare(control.cursorPosition, control.length) // end of the last pasted line
        }

        // A single-line paste into a quote is unchanged (no continuation lines to prefix).
        function test_pasteSingleLineIntoQuote_unchanged() {
            control.text = "> "
            control.forceActiveFocus()
            control.cursorPosition = 2
            ClipboardUtils.setText("x")

            keyClick(Qt.Key_V, Qt.ControlModifier)

            tryCompare(control, "text", "> x")
            compare(control.cursorPosition, 3)
        }

        // Outside a quote block, a multi-line paste is inserted verbatim — no "> " prefixing.
        function test_pasteMultiLineOutsideQuote_unchanged() {
            control.text = ""
            control.forceActiveFocus()
            control.cursorPosition = 0
            ClipboardUtils.setText("a\nb")

            keyClick(Qt.Key_V, Qt.ControlModifier)

            tryCompare(control, "text", "a\nb")
            compare(control.cursorPosition, control.length)
        }

        // A multi-line paste into a quote (with its added "> " prefixes) is one undo step: a single
        // Ctrl+Z restores the pre-paste state.
        function test_pasteMultiLineIntoQuote_singleUndoRestores() {
            control.text = "> "
            control.forceActiveFocus()
            control.cursorPosition = 2
            ClipboardUtils.setText("a\nb\nc")

            keyClick(Qt.Key_V, Qt.ControlModifier)
            tryCompare(control, "text", "> a\n> b\n> c")

            keyClick(Qt.Key_Z, Qt.ControlModifier)
            compare(control.text, "> ")
        }

        // Undo then redo of a multi-line paste into a quote restores the text and leaves the caret
        // at the end of the pasted content — not on the second line (regression: the prefixes must
        // be inserted inline so the last edit ends at the paste end).
        function test_pasteMultiLineIntoQuote_redoKeepsCaretAtEnd() {
            control.text = "> "
            control.forceActiveFocus()
            control.cursorPosition = 2
            ClipboardUtils.setText("a\nb\nc")

            keyClick(Qt.Key_V, Qt.ControlModifier)
            tryCompare(control, "text", "> a\n> b\n> c")

            keySequence(StandardKey.Undo)
            compare(control.text, "> ")

            keySequence(StandardKey.Redo)
            tryCompare(control, "text", "> a\n> b\n> c")
            compare(control.cursorPosition, control.length) // end of paste, not the second line
        }

        // The internal (mention-preserving) paste path is quote-aware too: a multi-line selection
        // copied from the input keeps every continuation line in the quote when pasted into it.
        function test_pasteInternalMultiLineIntoQuote_prefixesContinuationLines() {
            control.text = "a\nb\nc"
            control.forceActiveFocus()
            control.selectAll()
            keyClick(Qt.Key_C, Qt.ControlModifier)

            control.text = "> "
            control.cursorPosition = 2
            keyClick(Qt.Key_V, Qt.ControlModifier)

            tryCompare(control, "text", "> a\n> b\n> c")
            compare(control.cursorPosition, control.length)
        }

        // ── paste URL over selection: link wrapping ──────────────────────────────

        // A link typed right before a mention ends there: the mention's object
        // character is not part of the URL.
        function test_linkEndsBeforeMention() {
            const url = "https://status.im/about"
            control.loadText("see " + url)
            control.insertMention(control.length, "@alice", "0xabc")
            tryCompare(linksRepeater, "count", 1)
            compare(linksRepeater.itemAt(0).text, url)
            compare(linksRepeater.itemAt(0).length, url.length)
        }

        // Pasting a URL while plain text is selected wraps the selection as the link's label
        // ("[selection](url)") instead of replacing it, with the caret left just after the ")".
        function test_pasteUrlOverSelection_wrapsAsLink() {
            control.text = "Hello world"
            control.forceActiveFocus()
            control.select(6, 11) // select "world"
            ClipboardUtils.setText("http://link.com")

            keyClick(Qt.Key_V, Qt.ControlModifier)

            tryCompare(control, "text", "Hello [world](http://link.com)")
            compare(control.cursorPosition, control.length) // right after the closing ")"
        }

        // With no selection, a pasted URL is inserted verbatim — no bracketing.
        function test_pasteUrlNoSelection_insertsVerbatim() {
            control.text = "Hello "
            control.forceActiveFocus()
            control.cursorPosition = control.length
            ClipboardUtils.setText("http://link.com")

            keyClick(Qt.Key_V, Qt.ControlModifier)

            tryCompare(control, "text", "Hello http://link.com")
        }

        // Pasting non-URL text over a selection still replaces it (the wrapping is URL-only).
        function test_pasteNonUrlOverSelection_replaces() {
            control.text = "Hello world"
            control.forceActiveFocus()
            control.select(6, 11) // select "world"
            ClipboardUtils.setText("there")

            keyClick(Qt.Key_V, Qt.ControlModifier)

            tryCompare(control, "text", "Hello there")
        }

        // The link wrap is one undo step: a single Ctrl+Z restores the pre-paste text.
        function test_pasteUrlOverSelection_singleUndoRestores() {
            control.text = "Hello world"
            control.forceActiveFocus()
            control.select(6, 11)
            ClipboardUtils.setText("http://link.com")

            keyClick(Qt.Key_V, Qt.ControlModifier)
            tryCompare(control, "text", "Hello [world](http://link.com)")

            keyClick(Qt.Key_Z, Qt.ControlModifier)
            compare(control.text, "Hello world")
        }

        // Undoing the link wrap restores the caret to the end of the originally-selected text
        // (like a normal paste-over-selection undo), not collapsed to the document start.
        function test_pasteUrlOverSelection_undoRestoresCaretAfterSelection() {
            control.text = "Hello world"
            control.forceActiveFocus()
            control.select(6, 11) // select "world"
            ClipboardUtils.setText("http://link.com")

            keyClick(Qt.Key_V, Qt.ControlModifier)
            tryCompare(control, "text", "Hello [world](http://link.com)")

            keyClick(Qt.Key_Z, Qt.ControlModifier)
            compare(control.text, "Hello world")
            compare(control.cursorPosition, 11) // end of the restored "world", not the doc start
        }

        // A selection containing a mention pill is not clean plain text, so the URL replaces the
        // selection (falls back to a normal paste) rather than wrapping it.
        function test_pasteUrlOverMentionSelection_fallsBack() {
            const M = makeMentionDoc() // "A<mention>B"
            control.forceActiveFocus()
            control.selectAll()
            ClipboardUtils.setText("http://link.com")

            keyClick(Qt.Key_V, Qt.ControlModifier)

            tryCompare(control, "text", "http://link.com")
            tryCompare(mentionsRepeater, "count", 0)
        }

        // A selection spanning a line break cannot be a single-line label, so the URL replaces it.
        function test_pasteUrlOverMultilineSelection_fallsBack() {
            control.text = "a\nb"
            control.forceActiveFocus()
            control.selectAll()
            ClipboardUtils.setText("http://link.com")

            keyClick(Qt.Key_V, Qt.ControlModifier)

            tryCompare(control, "text", "http://link.com")
        }

        // Link wrapping works inside a quote block: the selection is kept in the quote as the label.
        function test_pasteUrlOverSelectionInQuote_wraps() {
            control.text = "> Hello world"
            control.forceActiveFocus()
            control.select(8, 13) // select "world"
            ClipboardUtils.setText("http://link.com")

            keyClick(Qt.Key_V, Qt.ControlModifier)

            tryCompare(control, "text", "> Hello [world](http://link.com)")
        }

        // A wrap that would exceed the character limit is rejected whole: nothing is inserted and
        // attemptToExceedHardLimit fires (the kept selection plus wrapping syntax is counted).
        function test_pasteUrlWrapExceedsLimit_rejected() {
            control.characterLimit = 12
            control.text = "Hello world" // length 11
            control.forceActiveFocus()
            control.select(6, 11)
            ClipboardUtils.setText("http://link.com")
            limitSpy.clear()

            keyClick(Qt.Key_V, Qt.ControlModifier)

            compare(control.text, "Hello world") // unchanged
            compare(limitSpy.count, 1)
        }

        // ── IME commit paste ──────────────────

        // Pasting via the on-screen keyboard's context menu arrives as an IME commit string, not a
        // key event or the in-app "Paste" action — so it bypasses pasteText()/Keys.onPressed. When
        // the caret is in a quote block, the InputMethodEventFilter must reroute a multi-line commit
        // through the quote-aware paste path instead of letting the TextArea insert it verbatim
        // (which would break out of the quote). Continuation lines gain a "> " prefix.
        function test_imeCommitMultiLineIntoQuote_prefixesContinuationLines() {
            control.text = "> "
            control.forceActiveFocus()
            control.cursorPosition = 2
            ClipboardUtils.setText("a\nb\nc")

            imeTester.commit(control, "a\nb\nc")

            tryCompare(control, "text", "> a\n> b\n> c")
            compare(control.cursorPosition, control.length)
        }

        // The rerouted IME paste is one undo step (same as the Ctrl+V / in-app-menu path): a single
        // Ctrl+Z restores the pre-paste "> ".
        function test_imeCommitMultiLineIntoQuote_singleUndoRestores() {
            control.text = "> "
            control.forceActiveFocus()
            control.cursorPosition = 2
            ClipboardUtils.setText("a\nb\nc")

            imeTester.commit(control, "a\nb\nc")
            tryCompare(control, "text", "> a\n> b\n> c")

            keyClick(Qt.Key_Z, Qt.ControlModifier)
            compare(control.text, "> ")
        }

        // Outside a quote block the IME commit is left to the TextArea and inserted verbatim — the
        // filter must not intercept it (no "> " prefixing, no double insertion).
        function test_imeCommitMultiLineOutsideQuote_insertedVerbatim() {
            control.text = ""
            control.forceActiveFocus()
            control.cursorPosition = 0
            ClipboardUtils.setText("a\nb")

            imeTester.commit(control, "a\nb")

            tryCompare(control, "text", "a\nb")
        }

        // A single-line IME commit inside a quote is ordinary typing/paste with nothing to prefix —
        // the filter must not intercept it, so it inserts once, verbatim.
        function test_imeCommitSingleLineIntoQuote_insertedVerbatim() {
            control.text = "> "
            control.forceActiveFocus()
            control.cursorPosition = 2
            ClipboardUtils.setText("x")

            imeTester.commit(control, "x")

            tryCompare(control, "text", "> x")
        }

        // An OSK "Paste" of a single URL over a selection arrives as a plain (newline-free) IME
        // commit; the filter reroutes it through pasteText() so the selection is wrapped as the
        // link's label rather than replaced.
        function test_imeCommitUrlOverSelection_wrapsAsLink() {
            control.text = "Hello world"
            control.forceActiveFocus()
            control.select(6, 11) // select "world"
            ClipboardUtils.setText("http://link.com")

            imeTester.commit(control, "http://link.com")

            tryCompare(control, "text", "Hello [world](http://link.com)")
        }

        // ── IME commit: quote continuation (OSK new-line) ────────────────────────

        // The on-screen keyboard's new-line commits "\n" through the IME, bypassing Keys.onPressed.
        // Inside a quote block the filter applies the same continuation as desktop Enter: start a
        // new "> " line and consume the event so no bare "\n" is inserted. Mirrors
        // test_quoteEnterContinues via the IME path.
        function test_imeNewline_continuesQuoteBlock() {
            control.text = "> A"
            control.forceActiveFocus()
            control.cursorPosition = control.length

            imeTester.commit(control, "\n")

            compare(control.text, "> A\n> ")
            compare(control.cursorPosition, control.length)
        }

        // A new-line committed on the second of two consecutive empty quote lines drops both,
        // exiting the quote — the IME-path counterpart of test_quoteDoubleEnterExits.
        function test_imeNewline_doubleEmptyExitsQuote() {
            control.text = "> A\n> \n> "
            control.forceActiveFocus()
            control.cursorPosition = control.length

            imeTester.commit(control, "\n")

            compare(control.text, "> A\n")
        }

        // Outside a quote block the "\n" commit is not intercepted — the TextArea inserts a real
        // newline as usual (continueQuoteBlock returns false, event not accepted).
        function test_imeNewline_outsideQuoteInsertsNewline() {
            control.text = "ab"
            control.forceActiveFocus()
            control.cursorPosition = control.length

            imeTester.commit(control, "\n")

            compare(control.text, "ab\n")
        }

        // ── IME commit: ASCII-emoji conversion (OSK space / new-line) ─────────────

        // Completing an emoticon with a space committed through the IME converts it, just like the
        // desktop Space key: convertAsciiEmoji() runs before the TextArea inserts the space.
        function test_imeSpace_convertsAsciiEmoji() {
            control.asciiEmojiConversion = true
            control.text = "hi :)"
            control.forceActiveFocus()
            control.cursorPosition = control.length

            imeTester.commit(control, " ")

            compare(control.sendableText(), "hi " + slightlySmiling + " ")
        }

        // A new-line committed through the IME converts the emoticon too. Outside a quote block, so
        // the newline is inserted (no quote continuation) after the conversion.
        function test_imeNewline_convertsAsciiEmoji() {
            control.asciiEmojiConversion = true
            control.text = "hi :)"
            control.forceActiveFocus()
            control.cursorPosition = control.length

            imeTester.commit(control, "\n")

            compare(control.sendableText(), "hi " + slightlySmiling + "\n")
        }

        // ── IME preedit (composition) awareness ──────────────────────────────────

        // While an IME composition is active, the mention filter splices in the preedit text so
        // suggestions reflect what the user visually typed (committed "@a" + preedit "bc" → "abc").
        function test_preedit_extendsMentionFilter() {
            control.text = "@a"
            control.forceActiveFocus()
            control.cursorPosition = 2

            imeTester.setPreedit(control, "bc")

            tryCompare(control, "enteringSuggestion", true)
            tryCompare(control, "mentionsFilter", "abc")
        }

        // The emoji shortcode context is preedit-aware too: a committed ":a" plus a preedit reaches
        // the two-char trigger threshold and the filter includes the composition.
        function test_preedit_extendsEmojiFilter() {
            control.text = ":a"
            control.forceActiveFocus()
            control.cursorPosition = 2

            imeTester.setPreedit(control, "bc")

            tryCompare(control, "enteringEmoji", true)
            tryCompare(control, "emojiFilter", "abc")
        }

        // An active IME composition suppresses ASCII-emoji conversion: asciiEmojiBeforeCaret() bails
        // while preedit text is present, so a forced convert mid-composition is a no-op.
        function test_preedit_blocksAsciiEmojiConversion() {
            control.asciiEmojiConversion = true
            control.text = ":)"
            control.forceActiveFocus()
            control.cursorPosition = 2

            imeTester.setPreedit(control, "x")
            control.convertAsciiEmoji()

            compare(control.sendableText(), ":)")
        }

        // ── image paste ─────────────────────────────────────────────────────────

        // A valid PNG as a data URI, used to put a real image on the clipboard.
        readonly property string testImage:
            "data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAADIAAAAyCAYAAAAeP4ix"
            + "AAAAlklEQVR4nOzW0QmDQBAG4SSkl7SUQlJGCrElq9F3QdjjVhh/5nv3cFhY9vUI"
            + "YQiNITSG0BhCExPynn1gWf9bx498P7/nzPcxEzGExhBdJGYihtAYQlO+tUZvqrPb"
            + "qeudo5iJGEJjCE15a3VtodH3q2ImYgiNITTlTdG1nUZ5a92VITQxITFiJmIIjSE0"
            + "htAYQrMHAAD//+wwFVpz+yqXAAAAAElFTkSuQmCC"

        // Pasting while the clipboard holds an image emits pasteImageRequested (desktop only) and
        // inserts no text — the host is responsible for handling the image.
        function test_pasteImage_emitsRequestAndInsertsNoText() {
            ClipboardUtils.clear()
            ClipboardUtils.setImageByUrl(testImage)
            tryVerify(() => ClipboardUtils.hasImage)

            control.text = ""
            control.forceActiveFocus()
            pasteImageSpy.clear()

            keyClick(Qt.Key_V, Qt.ControlModifier)

            compare(pasteImageSpy.count, 1)
            compare(control.text, "") // no text inserted for an image paste
        }

        // A plain text paste must not emit the image signal.
        function test_pasteText_doesNotEmitImageRequest() {
            ClipboardUtils.setText("hello")
            tryVerify(() => ClipboardUtils.hasText && !ClipboardUtils.hasImage)

            control.text = ""
            control.forceActiveFocus()
            pasteImageSpy.clear()

            keyClick(Qt.Key_V, Qt.ControlModifier)

            compare(pasteImageSpy.count, 0)
            tryCompare(control, "text", "hello")
        }

        // ── hard character limit ────────────────────────────────────────────────

        function test_characterLimit_defaultsTo2000() {
            compare(control.characterLimit, 2000)
        }

        // Typing a character while the document is already at the limit is blocked before
        // insertion (text unchanged) and reports the attempt.
        function test_hardLimit_typingBlockedAtLimit() {
            control.characterLimit = 5
            control.text = "abcde"
            control.forceActiveFocus()
            control.cursorPosition = control.length

            limitSpy.clear()
            keyClick(Qt.Key_A)

            compare(control.text, "abcde")
            compare(limitSpy.count, 1)
        }

        // Typing below the limit inserts normally and does not report an attempt.
        function test_hardLimit_typingAllowedBelowLimit() {
            control.characterLimit = 5
            control.text = "abc"
            control.forceActiveFocus()
            control.cursorPosition = control.length

            limitSpy.clear()
            keyClick(Qt.Key_D)

            compare(control.text, "abcd")
            compare(limitSpy.count, 0)
        }

        // Typing that replaces a selection is allowed even at the limit, because the net length
        // does not grow.
        function test_hardLimit_selectionReplaceAllowedAtLimit() {
            control.characterLimit = 5
            control.text = "abcde"
            control.forceActiveFocus()
            control.select(0, 2) // replacing 2 chars with 1 keeps length within the cap

            limitSpy.clear()
            keyClick(Qt.Key_X)

            compare(control.text, "xcde")
            compare(limitSpy.count, 0)
        }

        // A paste that would exceed the limit is rejected whole (nothing inserted) and reports
        // the attempt.
        function test_hardLimit_pasteRejectedWhenExceeding() {
            control.characterLimit = 5
            control.text = ""
            control.forceActiveFocus()
            ClipboardUtils.setText("abcdefgh") // 8 > 5

            limitSpy.clear()
            keyClick(Qt.Key_V, Qt.ControlModifier)

            compare(control.text, "")
            compare(limitSpy.count, 1)
        }

        // A paste that fits is inserted and does not report an attempt.
        function test_hardLimit_pasteAllowedWhenFitting() {
            control.characterLimit = 5
            control.text = ""
            control.forceActiveFocus()
            ClipboardUtils.setText("ab")

            limitSpy.clear()
            keyClick(Qt.Key_V, Qt.ControlModifier)

            tryCompare(control, "text", "ab")
            compare(limitSpy.count, 0)
        }

        // Pasting over a selection fits when the replaced selection frees enough room, even
        // though the clipboard text alone would push the document over the cap.
        function test_hardLimit_pasteOverSelectionFits() {
            control.characterLimit = 5
            control.text = "abcde" // already at the limit
            control.forceActiveFocus()
            control.select(0, 3) // replacing "abc" frees room: 5 - 3 + 2 = 4 <= 5

            ClipboardUtils.setText("XY")

            limitSpy.clear()
            keyClick(Qt.Key_V, Qt.ControlModifier)

            tryCompare(control, "text", "XYde")
            compare(limitSpy.count, 0)
        }

        // Safety net: content inserted programmatically (bypassing Keys.onPressed) is trimmed
        // back to the limit by the onTextChanged backstop, and the attempt is reported.
        function test_hardLimit_safetyNetTrimsOverflow() {
            control.characterLimit = 5
            control.text = ""

            limitSpy.clear()
            control.insert(0, "abcdefgh") // 8 chars, not a key event

            compare(control.text, "abcde")
            compare(control.length, 5)
            compare(limitSpy.count, 1)
        }

        // ── Backspace over emoji sequences ──────────────────────────────────────

        // 👨‍👩‍👧 is 5 code points joined by ZWJ — 9 code units — but one grapheme cluster.
        readonly property string zwjFamily: "\u{1F468}\u200D\u{1F469}\u200D\u{1F467}"
        readonly property string flag: "\u{1F1F5}\u{1F1F1}"        // regional indicator pair
        readonly property string tonedThumb: "\u{1F44D}\u{1F3FD}"  // base + skin tone modifier

        function backspaceAtEnd(text) {
            control.text = text
            control.forceActiveFocus()
            control.cursorPosition = control.length
            keyClick(Qt.Key_Backspace)
        }

        // Qt deletes backwards by code point, which would strip one component of a ZWJ
        // sequence and leave a dangling joiner. The whole cluster must go at once.
        function test_backspaceEmoji_removesZwjSequence() {
            backspaceAtEnd("A" + zwjFamily)
            compare(control.sendableText(), "A")
        }

        function test_backspaceEmoji_removesFlag() {
            backspaceAtEnd("A" + flag)
            compare(control.sendableText(), "A")
        }

        function test_backspaceEmoji_removesSkinToneModifier() {
            backspaceAtEnd("A" + tonedThumb)
            compare(control.sendableText(), "A")
        }

        function test_backspaceEmoji_removesWholeSequence_data() {
            return [
                { tag: "keycap 1", text: "1️⃣" },
                { tag: "keycap #", text: "#️⃣" },
                { tag: "heart + VS16", text: "❤️" },
                { tag: "punctuation base + VS16 (‼️)", text: "‼️" },
                { tag: "letter base + VS16 (ℹ️)", text: "ℹ️" },
                { tag: "tag sequence flag (England)",
                  text: "\u{1F3F4}\u{E0067}\u{E0062}\u{E0065}\u{E006E}\u{E0067}\u{E007F}" },
                { tag: "ZWJ sequence with skin tone", text: "\u{1F469}\u{1F3FD}\u200D\u{1F4BB}" },
            ]
        }

        function test_backspaceEmoji_removesWholeSequence(data) {
            backspaceAtEnd("A" + data.text)
            compare(control.sendableText(), "A")
        }

        // Two adjacent flags are two clusters: one Backspace removes only the last flag.
        function test_backspaceEmoji_adjacentFlagsRemovedOneAtATime() {
            backspaceAtEnd("A" + flag + "\u{1F1E9}\u{1F1EA}")
            compare(control.sendableText(), "A" + flag)
        }

        // Single-unit content is untouched: it still falls through to native handling.
        function test_backspaceEmoji_plainTextStillDeletesOneUnit() {
            backspaceAtEnd("AB")
            compare(control.sendableText(), "A")
        }

        // Clusters other than emoji keep the native behaviour: Backspace removes only the
        // last code point, so a wrong vowel sign or accent can be corrected without
        // retyping its base letter.
        function test_backspaceNonEmojiCluster_removesLastCodePoint_data() {
            return [
                { tag: "devanagari ki", text: "कि", expected: "क" },
                { tag: "devanagari conjunct ksa", text: "क्ष",
                  expected: "क्" },
                { tag: "devanagari conjunct with ZWJ", text: "क्\u200Dष",
                  expected: "क्\u200D" },
                { tag: "thai ko kai + sara am", text: "กำ", expected: "ก" },
                { tag: "e + combining acute", text: "é", expected: "e" },
                { tag: "e + two combining marks", text: "ẹ́", expected: "é" },
                { tag: "hangul jamo", text: "각", expected: "가" },
            ]
        }

        function test_backspaceNonEmojiCluster_removesLastCodePoint(data) {
            backspaceAtEnd("A" + data.text)
            compare(control.sendableText(), "A" + data.expected)
        }

        // Being left to native handling, such deletions keep Qt's undo coalescing.
        function test_backspaceNonEmojiCluster_undoIsOneStep() {
            backspaceAtEnd("Aक्ष")
            keyClick(Qt.Key_Backspace)
            keyClick(Qt.Key_Backspace)
            compare(control.sendableText(), "A")

            keySequence(StandardKey.Undo)
            compare(control.sendableText(), "Aक्ष")
        }

        // Undo restoring a vowel sign after a flagged consonant must not leave the stale
        // underline ending inside the syllable: that split shapes the vowel sign apart,
        // widens the line and puts the caret past the end of the text.
        function test_backspaceNonEmojiCluster_undoKeepsCaretAtTextEnd() {
            const checker = control.spellChecker
            control.text = "किx" // "किx"
            control.forceActiveFocus()
            control.cursorPosition = control.length
            tryVerify(() => !checker.checkPending && checker.issues.length === 1)
            const endX = control.cursorRectangle.x

            keyClick(Qt.Key_Backspace)
            keyClick(Qt.Key_Backspace)
            compare(control.sendableText(), "क")
            tryVerify(() => !checker.checkPending && checker.issues.length === 1)
            compare(checker.issues[0].word, "क")

            keySequence(StandardKey.Undo)
            compare(control.sendableText(), "किx")
            compare(control.cursorPosition, 3)
            compare(control.cursorRectangle.x, endX)
        }

        // Forward Delete needs no handling of ours — it moves by cursor position, which Qt
        // places on grapheme boundaries. Guards the behaviour we rely on.
        function test_deleteEmoji_removesZwjSequenceNatively() {
            control.text = zwjFamily + "A"
            control.forceActiveFocus()
            control.cursorPosition = 0
            keyClick(Qt.Key_Delete)
            compare(control.sendableText(), "A")
        }

        // A selection is deleted as a selection, cluster expansion must not interfere.
        function test_backspaceEmoji_selectionUnaffected() {
            control.text = "A" + zwjFamily + "B"
            control.forceActiveFocus()
            control.select(0, 1)
            keyClick(Qt.Key_Backspace)
            compare(control.sendableText(), zwjFamily + "B")
        }

        // Word-delete keeps its native behaviour (removes the whole preceding word).
        function test_backspaceEmoji_ctrlBackspaceUnaffected() {
            control.text = "hello world"
            control.forceActiveFocus()
            control.cursorPosition = control.length
            keyClick(Qt.Key_Backspace, Qt.ControlModifier)
            compare(control.sendableText(), "hello ")
        }

        // ── Backspace over emoji: undo/redo ─────────────────────────────────────

        // The interception takes the deletion out of Qt's native undo handling, so it has to
        // still be one step: a single Ctrl+Z brings the whole sequence back, and the second
        // one goes further back rather than finishing a half-restored emoji.
        function test_backspaceEmoji_undoIsOneStep() {
            control.text = "A" + zwjFamily
            control.forceActiveFocus()
            control.cursorPosition = control.length

            keyClick(Qt.Key_Backspace)
            compare(control.sendableText(), "A")

            keySequence(StandardKey.Undo)
            compare(control.sendableText(), "A" + zwjFamily)
            compare(control.cursorPosition, control.length) // caret after the restored emoji

            // Further undos must never expose a half-restored sequence (setting .text is
            // not itself on the undo stack, so this one is a no-op).
            keySequence(StandardKey.Undo)
            compare(control.sendableText(), "A" + zwjFamily)
        }

        function test_backspaceEmoji_redoRemovesItAgain() {
            control.text = "A" + zwjFamily
            control.forceActiveFocus()
            control.cursorPosition = control.length

            keyClick(Qt.Key_Backspace)
            keySequence(StandardKey.Undo)
            compare(control.sendableText(), "A" + zwjFamily)

            keySequence(StandardKey.Redo)
            compare(control.sendableText(), "A")
        }

        // Pins how a run mixing native and intercepted deletions undoes, so the interaction
        // with Qt's coalescing is recorded behaviour rather than an accident.
        function test_backspaceEmoji_mixedRunUndoSteps() {
            control.text = "A" + emoji + "B"
            control.forceActiveFocus()
            control.cursorPosition = control.length

            keyClick(Qt.Key_Backspace) // native: drops "B"
            compare(control.sendableText(), "A" + emoji)
            keyClick(Qt.Key_Backspace) // intercepted: drops the emoji
            compare(control.sendableText(), "A")

            keySequence(StandardKey.Undo)
            compare(control.sendableText(), "A" + emoji)
            keySequence(StandardKey.Undo)
            compare(control.sendableText(), "A" + emoji + "B")
        }

        // Deleting an emoji that sits next to a mention still undoes as one step, so the
        // cluster branch does not break the joinable edit the mention path relies on.
        function test_backspaceEmoji_nextToMentionUndoesInOneStep() {
            control.text = ""
            control.forceActiveFocus()
            control.insertMention(0, "@alice", "0xabc")
            control.insert(control.length, zwjFamily)
            const withBoth = control.sendableText()
            control.cursorPosition = control.length

            keyClick(Qt.Key_Backspace)
            verify(!control.sendableText().includes(zwjFamily), "emoji removed")

            keySequence(StandardKey.Undo)
            compare(control.sendableText(), withBoth)
        }

        // ── emoji in the input ──────────────────────────────────────────────────

        // 😎 is U+1F60E — a 2-unit surrogate pair in the document string.
        readonly property string emoji: "\u{1F60E}"

        // Emoji are raw Unicode in the document; there is no inline-image representation.
        function test_emoji_keptAsUnicode() {
            control.text = "A" + emoji + "B"
            compare(control.length, 4) // A + 2 surrogate units + B
            compare(control.sendableText(), "A" + emoji + "B")
        }

        // The emoji picker path inserts the character as plain text.
        function test_emoji_insertedAsText() {
            control.text = ""

            control.insert(0, emoji + " ")

            compare(control.length, 3) // 2 surrogate units + space
            compare(control.sendableText(), emoji + " ")
        }

        // ── ASCII emoticon conversion ───────────────────────────────────────────

        readonly property string slightlySmiling: "\u{1F642}" // :)
        readonly property string smilingDevil: "\u{1F608}"    // >:)

        // Completing an emoticon with a space converts it; the space still types.
        function test_asciiEmoji_convertsOnSpace() {
            control.asciiEmojiConversion = true
            control.text = "hello :)"
            control.cursorPosition = control.length
            control.forceActiveFocus()

            keyClick(Qt.Key_Space)

            compare(control.sendableText(), "hello " + slightlySmiling + " ")
        }

        // Enter converts too, so "hi :)" + newline doesn't leave the emoticon behind.
        function test_asciiEmoji_convertsOnEnter() {
            control.asciiEmojiConversion = true
            control.text = "hi :)"
            control.cursorPosition = control.length
            control.forceActiveFocus()

            keyClick(Qt.Key_Return)

            compare(control.sendableText(), "hi " + slightlySmiling + "\n")
        }

        // The longest emoticon wins: ">:)" must not be matched as ":)".
        function test_asciiEmoji_longestMatchWins() {
            control.asciiEmojiConversion = true
            control.text = "hey >:)"
            control.cursorPosition = control.length
            control.forceActiveFocus()

            keyClick(Qt.Key_Space)

            compare(control.sendableText(), "hey " + smilingDevil + " ")
        }

        // Opt-in: nothing happens while the property is off (the default).
        function test_asciiEmoji_disabledByDefault() {
            compare(control.asciiEmojiConversion, false)
            control.text = "hello :)"
            control.cursorPosition = control.length
            control.forceActiveFocus()

            keyClick(Qt.Key_Space)

            compare(control.sendableText(), "hello :) ")
        }

        // The emoticon must be a whole word — "hello:)" is left alone.
        function test_asciiEmoji_requiresWordStart() {
            control.asciiEmojiConversion = true
            control.text = "hello:)"
            control.cursorPosition = control.length
            control.forceActiveFocus()

            keyClick(Qt.Key_Space)

            compare(control.sendableText(), "hello:) ")
        }

        // Emoticons inside a code span/block stay verbatim.
        function test_asciiEmoji_notInsideCode() {
            control.asciiEmojiConversion = true
            control.text = "`:)`"
            control.cursorPosition = 3 // between ":)" and the closing backtick
            control.forceActiveFocus()

            keyClick(Qt.Key_Space)

            compare(control.sendableText(), "`:) `")
        }

        // convertAsciiEmoji() lets the host force the conversion (e.g. right before sending)
        // without a completing keystroke.
        function test_asciiEmoji_forcedConversion() {
            control.asciiEmojiConversion = true
            control.text = "hello :)"
            control.cursorPosition = control.length

            control.convertAsciiEmoji()

            compare(control.sendableText(), "hello " + slightlySmiling)
        }

        // Remove + insert form a single undo step, so one Ctrl+Z brings the emoticon back.
        function test_asciiEmoji_undoIsOneStep() {
            control.asciiEmojiConversion = true
            control.text = "hello :)"
            control.cursorPosition = control.length
            control.forceActiveFocus()

            control.convertAsciiEmoji()
            compare(control.sendableText(), "hello " + slightlySmiling)

            keyClick(Qt.Key_Z, Qt.ControlModifier)

            compare(control.sendableText(), "hello :)")
        }

        // ── nodeAt: AST-based caret formatting (delimiters belong to their node) ──────

        // Each sample is the document text with "|" marking the caret; "flags" lists exactly the
        // fields nodeAt must report as true there (every other field must be false). Because a
        // node's full range includes its delimiters, a caret next to a marker still counts as
        // inside — e.g. "*italics|*" is italic; only the outer boundaries ("|**bold**",
        // "**bold**|") fall outside.
        function test_nodeAt_data() {
            return [
                {tag: "italic incl. closing delimiter", text: "*italics|*",  flags: ["italic"]},
                {tag: "before italic (boundary)",       text: "|*italics*",  flags: []},
                {tag: "after italic (boundary)",        text: "*italics*|",  flags: []},
                {tag: "bold, between opening markers",  text: "*|*bold**",   flags: ["bold"]},
                {tag: "bold, after opening markers",    text: "**|bold**",   flags: ["bold"]},
                {tag: "bold, between closing markers",  text: "**bold*|*",   flags: ["bold"]},
                {tag: "before bold (boundary)",         text: "|**bold**",   flags: []},
                {tag: "after bold (boundary)",          text: "**bold**|",   flags: []},
                {tag: "code span nested in bold",       text: "**`code|`**", flags: ["bold", "codeSpan"]},
                {tag: "bold but before code span",      text: "*|*`code`**", flags: ["bold"]},
                {tag: "quote",                          text: "> qu|ote",    flags: ["quote"]},
                {tag: "quote end of line",              text: "> quote|\n",    flags: ["quote"]},
                {tag: "quote end of input",             text: "> quote|",    flags: ["quote"]},
                {tag: "code block",                     text: "```\nco|de\n```", flags: ["codeBlock"]},
                {tag: "plain text",                     text: "pl|ain",      flags: []},
            ]
        }

        function test_nodeAt(data) {
            const position = data.text.indexOf("|")
            control.text = data.text.replace("|", "") // strip the marker; its index is the caret

            const fields = ["bold", "italic", "strikethrough", "quote", "codeSpan", "codeBlock"]
            const matches = () => fields.every(
                f => control.nodeAt(position)[f] === (data.flags.indexOf(f) !== -1))

            verify(matches(), "nodeAt(" + position + ") for \"" + data.text + "\""
                   + " expected " + JSON.stringify(data.flags))
        }

        // ── removeFormatting: strip the delimiters of the node around the caret ──────

        // "input"/"output" embed the caret as "|". removeFormatting deletes the delimiters of the
        // node of "kind" strictly containing the caret, keeping the content and the caret's place
        // within it. It is a no-op when the caret is not inside such a node. "kind" is the specific
        // node kind ("codeSpan"/"codeBlock", not a unified "code").
        function test_removeFormatting_data() {
            return [
                {tag: "caret in bold content",          input: "**bol|d**",     kind: "bold",     output: "bol|d"},
                {tag: "caret after opening markers",    input: "**|bold**",     kind: "bold",     output: "|bold"},
                {tag: "caret between opening markers",  input: "*|*bold**",     kind: "bold",     output: "|bold"},
                {tag: "caret outside bold (no-op)",     input: "|**bold**",     kind: "bold",     output: "|**bold**"},
                {tag: "italics around code block",      input: "*```co|de```*", kind: "italic",   output: "```co|de```"},
                {tag: "code span",                      input: "`co|de`",       kind: "codeSpan", output: "co|de"},
                {tag: "code block",                     input: "```co|de```",   kind: "codeBlock", output: "co|de"},
                {tag: "single-line quote",              input: "> qu|ote",      kind: "quote",    output: "qu|ote"},
                {tag: "single-line quote end of input", input: "> quote|",      kind: "quote",    output: "quote|"},
                // Bold spanning quote lines nests the later "> " prefixes under the Strong node; all
                // four prefixes must still be removed.
                {tag: "multi-line quote with bold",
                 input:  "> |quote\n> **\n> bold\n> **",
                 kind:   "quote",
                 output: "|quote\n**\nbold\n**"},
                // A quoted code block holds the "> " prefixes as its own children; removing the code
                // must strip only the ``` fences and keep every quote prefix.
                {tag: "code block inside a quote",
                 input:  "> A\n> ```\n> B|\n> ```",
                 kind:   "codeBlock",
                 output: "> A\n> \n> B|\n> "},
            ]
        }

        function test_removeFormatting(data) {
            const position = data.input.indexOf("|")
            control.text = data.input.replace("|", "")
            control.cursorPosition = position

            control.removeFormatting(position, data.kind)

            compare(control.text, data.output.replace("|", ""))
            compare(control.cursorPosition, data.output.indexOf("|"))
        }

        // The whole strip is a single edit block, so one undo restores the original text exactly
        // and puts the caret back where it was (not at the start of the document).
        function test_removeFormatting_singleUndo() {
            control.text = "**bold**"
            control.cursorPosition = 4

            control.removeFormatting(4, "bold")
            compare(control.text, "bold")

            control.undo()
            compare(control.text, "**bold**")
            compare(control.cursorPosition, 4)
        }

        // ── delimitersAt: formatting implied by the delimiter run around the caret ──────

        // Purely local (no AST): the same delimiter char must flank the caret; its run length maps
        // to flags. "code" is span for 1-2 backticks, block for 3+. Context is ignored, so a caret
        // between "*"s inside a code fence still reports italic.
        function test_delimitersAt_data() {
            return [
                {tag: "bold",                    input: "**|**",                 flags: ["bold"]},
                {tag: "italic",                  input: "A *|*",                 flags: ["italic"]},
                {tag: "bold + italic",           input: "***|***",               flags: ["bold", "italic"]},
                {tag: "strikethrough",           input: "~~|~~",                 flags: ["strikethrough"]},
                {tag: "strikethrough, 3 tildes",  input: "~~~|~~~",               flags: ["strikethrough"]},
                {tag: "code span, 1 backtick",   input: "some `|`",              flags: ["codeSpan"]},
                {tag: "code span, 2 backticks",  input: "``|``",                 flags: ["codeSpan"]},
                {tag: "code block, 3 backticks", input: "some ```|```",          flags: ["codeBlock"]},
                {tag: "local only, ignores ctx", input: "```code *|* code```",   flags: ["italic"]},
                {tag: "asymmetric uses min run", input: "**|*",                  flags: ["italic"]},
                {tag: "single tilde is nothing", input: "~|~",                   flags: []},
                {tag: "mismatched delimiters",   input: "*|~",                   flags: []},
                {tag: "not a delimiter",         input: "ab|cd",                 flags: []},
                {tag: "at start (not enclosed)", input: "|**bold**",             flags: []},
                {tag: "at end (not enclosed)",   input: "**bold**|",             flags: []},
            ]
        }

        function test_delimitersAt(data) {
            const position = data.input.indexOf("|")
            control.text = data.input.replace("|", "")

            const fields = ["bold", "italic", "strikethrough", "codeSpan", "codeBlock"]
            const m = control.delimitersAt(position)
            fields.forEach(f => compare(m[f], data.flags.indexOf(f) !== -1,
                                        f + " for \"" + data.input + "\""))
        }

        // ── delimitersAtSelection: delimitersAt generalized to a selection ──────

        // Two "|" mark the selection bounds. The context is expanded past every delimiter flanking
        // the selection (so its own edge delimiters merge with the outer ones); the emitted flags
        // are those the outermost delimiter char at each end denotes (its inward run, both ends the
        // same char). Inner delimiters, or ones split off by non-delimiters, don't count.
        function test_delimitersAtSelection_data() {
            return [
                {tag: "bold",                      input: "A **|B|**",  flags: ["bold"]},
                {tag: "bold + italic",             input: "***|B|***",  flags: ["bold", "italic"]},
                {tag: "italic (asymmetric run)",   input: "**|B|*`*",   flags: ["italic"]},
                {tag: "italic, inner backticks",   input: "*|A`B`C|*",  flags: ["italic"]},
                {tag: "none (mismatched ends)",    input: "~`~|A|~*~",  flags: []},
                {tag: "strikethrough",             input: "~~|B|~~",    flags: ["strikethrough"]},
                {tag: "code span",                 input: "`|B|`",      flags: ["codeSpan"]},
                {tag: "code block",                input: "```|B|```",  flags: ["codeBlock"]},
                // Nested layers: each matched delimiter run inward contributes its own flag.
                {tag: "strikethrough wrapping bold", input: "~~**|A|**~~", flags: ["strikethrough", "bold"]},
                {tag: "bold wrapping strikethrough", input: "**~~|A|~~**", flags: ["bold", "strikethrough"]},
                {tag: "strike/bold/italic nested",   input: "~~***|A|***~~", flags: ["strikethrough", "bold", "italic"]},
                // Crossed (not nested): the same char is matched on the other end regardless of
                // position, so both flags are still reported.
                {tag: "crossed strike/bold",         input: "~~**|A|~~**", flags: ["strikethrough", "bold"]},
                {tag: "crossed bold/strike",         input: "**~~|A|**~~", flags: ["bold", "strikethrough"]},
                // Lone leading "*" split off by a backtick isn't part of the "**" pair; "**"+"*" on
                // each end still resolve to bold and italic.
                {tag: "bold+italic across backtick",  input: "*`**|A|***", flags: ["bold", "italic"]},
                // Consuming "**" must not make the two separated "~" adjacent: no "~~" on the left,
                // so strikethrough is not reported — only bold.
                {tag: "split tildes, bold only",      input: "~**~|A|~~**", flags: ["bold"]},
                // Selection edges are just content; only the expanded outer ends decide the flags.
                {tag: "inner delim, outer italic", input: "B *|~B|`*F", flags: ["italic"]},
                {tag: "left edge merges, no right", input: "B *|*D**E|", flags: []},
                {tag: "right edge merges into **",  input: "**|B**|",   flags: ["bold"]},
                {tag: "no delimiters",             input: "x|B|y",      flags: []},
                {tag: "only one side",             input: "**|B|",      flags: []},
                // quote: true when every partially-selected line starts with "> ".
                {tag: "quote, single line",        input: "> A |B| C",         flags: ["quote"]},
                {tag: "quote, both lines quoted",  input: "> A | C\n> D |",    flags: ["quote"]},
                {tag: "quote false, plain 2nd line", input: "> A | B\nC|",     flags: []},
                {tag: "quote + bold",              input: "> **|B|**",         flags: ["bold", "quote"]},
            ]
        }

        function test_delimitersAtSelection(data) {
            const first = data.input.indexOf("|")
            const second = data.input.indexOf("|", first + 1)
            control.text = data.input.replace(/\|/g, "")
            const selectionStart = first
            const selectionEnd = second - 1 // removing the first "|" shifts the second left by one

            const fields = ["bold", "italic", "strikethrough", "codeSpan", "codeBlock", "quote"]
            const m = control.delimitersAtSelection(selectionStart, selectionEnd)
            fields.forEach(f => compare(m[f], data.flags.indexOf(f) !== -1,
                                        f + " for \"" + data.input + "\""))
        }

        // ── removeDelimitersAtSelection: strip a kind across the selection ──────

        // Counterpart to delimitersAtSelection: "|B|" marks the selection; the kind's share is
        // stripped from the expanded outer ends (or, for "quote", the "> " of every selected line).
        function test_removeDelimitersAtSelection_data() {
            return [
                {tag: "bold",                  input: "A **|B|**",     kind: "bold",          output: "A |B|"},
                {tag: "italic from ***",       input: "***|B|***",     kind: "italic",        output: "**|B|**"},
                {tag: "bold from ***",         input: "***|B|***",     kind: "bold",          output: "*|B|*"},
                {tag: "strikethrough",         input: "~~|B|~~",       kind: "strikethrough", output: "|B|"},
                {tag: "code span",             input: "`|B|`",         kind: "codeSpan",      output: "|B|"},
                {tag: "code block",            input: "```|B|```",     kind: "codeBlock",     output: "|B|"},
                {tag: "edge merges into **",   input: "**|B**|",       kind: "bold",          output: "|B|"},
                // Entangled with other delimiters: only the "*" italic pair is removed, the tildes/
                // bold stay put (blanked-not-removed keeps positions while locating the "*").
                {tag: "italic among tildes",   input: "*~~|A|~*~",     kind: "italic",        output: "~~|A|~~"},
                {tag: "italic past bold+tildes", input: "**~*|A|~~*~**", kind: "italic",      output: "**~|A|~~~**"},
                {tag: "wrong kind (no-op)",    input: "**|B|**",       kind: "codeSpan",      output: "**|B|**"},
                {tag: "no delimiters (no-op)", input: "x|B|y",         kind: "bold",          output: "x|B|y"},
                {tag: "quote, single line",    input: "> A |B| C",     kind: "quote",         output: "A |B| C"},
                {tag: "quote, both lines",     input: "> A |X\n> B|",  kind: "quote",         output: "A |X\nB|"},
                {tag: "quote, only selected",  input: "> A |X\n> B|\n> C", kind: "quote",     output: "A |X\nB|\n> C"},
            ]
        }

        function test_removeDelimitersAtSelection(data) {
            const first = data.input.indexOf("|")
            const second = data.input.indexOf("|", first + 1)
            control.text = data.input.replace(/\|/g, "")
            const selectionStart = first
            const selectionEnd = second - 1

            control.removeDelimitersAtSelection(selectionStart, selectionEnd, data.kind)

            compare(control.text, data.output.replace(/\|/g, ""))
        }

        // ── addFormatting: wrap the selection / caret in a kind's delimiters ──────

        // "|" marks the caret; "|X|" a selection. Delimiter kinds wrap the content (a caret ends up
        // between them); "quote" adds a "> " prefix to every touched line. The output markers give
        // both the resulting text and where the caret/selection should land.
        function test_addFormatting_data() {
            return [
                {tag: "bold at caret",         input: "A|B",       kind: "bold",          output: "A**|**B"},
                {tag: "italic at caret",       input: "|",         kind: "italic",        output: "*|*"},
                {tag: "strikethrough at caret", input: "|",        kind: "strikethrough", output: "~~|~~"},
                {tag: "codeSpan at caret",     input: "|",         kind: "codeSpan",      output: "`|`"},
                {tag: "codeBlock at caret",    input: "|",         kind: "codeBlock",     output: "```|```"},
                {tag: "bold wraps selection",  input: "A|BC|D",    kind: "bold",          output: "A**|BC|**D"},
                {tag: "italic wraps selection", input: "|BC|",     kind: "italic",        output: "*|BC|*"},
                {tag: "quote at caret",        input: "A|B",       kind: "quote",         output: "> A|B"},
                {tag: "quote wraps selection", input: "A|B|C",     kind: "quote",         output: "> A|B|C"},
                {tag: "quote multi-line",      input: "A|X\nB|Y",  kind: "quote",         output: "> A|X\n> B|Y"},
            ]
        }

        function test_addFormatting(data) {
            const inFirst = data.input.indexOf("|")
            const inSecond = data.input.indexOf("|", inFirst + 1)
            control.text = data.input.replace(/\|/g, "")
            if (inSecond === -1)
                control.cursorPosition = inFirst
            else
                control.select(inFirst, inSecond - 1)

            control.addFormatting(control.selectionStart, control.selectionEnd, data.kind)

            const outFirst = data.output.indexOf("|")
            const outSecond = data.output.indexOf("|", outFirst + 1)
            compare(control.text, data.output.replace(/\|/g, ""))
            compare(control.selectionStart, outFirst)
            compare(control.selectionEnd, outSecond === -1 ? outFirst : outSecond - 1)
        }

        // Adding is a single edit block: one undo restores the text and the caret position.
        function test_addFormatting_singleUndo() {
            control.text = "AB"
            control.cursorPosition = 1

            control.addFormatting(1, 1, "bold")
            compare(control.text, "A****B")

            control.undo()
            compare(control.text, "AB")
            compare(control.cursorPosition, 1)
        }

        // ── replaceFormatting: swap a kind's delimiters for another (code span → block) ──────

        // "|" marks the caret; "|X|" a selection. replaceFormatting swaps the delimiters of the
        // fromKind element around the caret for toKind's, keeping the content (which ends up
        // selected). A no-op when the fromKind formatting isn't present.
        function test_replaceFormatting_data() {
            return [
                {tag: "span to block, caret",     input: "`co|de`",  from: "codeSpan", to: "codeBlock", output: "```|code|```"},
                {tag: "span to block, selection", input: "`|code|`", from: "codeSpan", to: "codeBlock", output: "```|code|```"},
                {tag: "empty span to block",      input: "`|`",      from: "codeSpan", to: "codeBlock", output: "```|```"},
                {tag: "no-op when absent",        input: "ab|",      from: "codeSpan", to: "codeBlock", output: "ab|"},
            ]
        }

        function test_replaceFormatting(data) {
            const inFirst = data.input.indexOf("|")
            const inSecond = data.input.indexOf("|", inFirst + 1)
            control.text = data.input.replace(/\|/g, "")
            if (inSecond === -1)
                control.cursorPosition = inFirst
            else
                control.select(inFirst, inSecond - 1)

            control.replaceFormatting(control.cursorPosition, data.from, data.to)

            const outFirst = data.output.indexOf("|")
            const outSecond = data.output.indexOf("|", outFirst + 1)
            compare(control.text, data.output.replace(/\|/g, ""))
            compare(control.selectionStart, outFirst)
            compare(control.selectionEnd, outSecond === -1 ? outFirst : outSecond - 1)
        }

        // Replacing is a single edit block: one undo restores the original text.
        function test_replaceFormatting_singleUndo() {
            control.text = "`code`"
            control.cursorPosition = 3

            control.replaceFormatting(3, "codeSpan", "codeBlock")
            compare(control.text, "```code```")

            control.undo()
            compare(control.text, "`code`")
        }

        // ── removeDelimitersAt: strip the delimiter chars a given kind accounts for ──────

        // Symmetrical to delimitersAt, but parametrized by kind so stacked emphasis is unambiguous:
        // from "***|***", italic strips one "*" each side, bold strips two. Non-stacking kinds strip
        // the whole run. A no-op when the kind is not present around the caret.
        function test_removeDelimitersAt_data() {
            return [
                {tag: "bold",                     input: "**|**",               kind: "bold",          output: "|"},
                {tag: "italic",                   input: "A *|*",               kind: "italic",        output: "A |"},
                {tag: "italic from ***",          input: "***|***",             kind: "italic",        output: "**|**"},
                {tag: "bold from ***",            input: "***|***",             kind: "bold",          output: "*|*"},
                {tag: "italic no-op on ** (even)", input: "**|**",              kind: "italic",        output: "**|**"},
                {tag: "bold no-op on * (single)", input: "*|*",                 kind: "bold",          output: "*|*"},
                {tag: "strikethrough",            input: "~~|~~",               kind: "strikethrough", output: "|"},
                {tag: "strikethrough, 3 tildes",  input: "~~~|~~~",             kind: "strikethrough", output: "|"},
                {tag: "code span, 1 backtick",    input: "some `|`",            kind: "codeSpan",      output: "some |"},
                {tag: "code span, 2 backticks",   input: "``|``",               kind: "codeSpan",      output: "|"},
                {tag: "code block, 3 backticks",  input: "some ```|```",        kind: "codeBlock",     output: "some |"},
                {tag: "codeSpan no-op on ```",    input: "```|```",             kind: "codeSpan",      output: "```|```"},
                {tag: "codeBlock no-op on `",     input: "`|`",                 kind: "codeBlock",     output: "`|`"},
                {tag: "local only, ignores ctx",  input: "```code *|* code```", kind: "italic",        output: "```code | code```"},
                {tag: "single tilde (no-op)",     input: "~|~",                 kind: "strikethrough", output: "~|~"},
                {tag: "mismatched (no-op)",       input: "*|~",                 kind: "italic",        output: "*|~"},
                {tag: "not a delimiter (no-op)",  input: "ab|cd",               kind: "bold",          output: "ab|cd"},
                {tag: "at start (no-op)",         input: "|**bold**",           kind: "bold",          output: "|**bold**"},
                {tag: "wrong kind (no-op)",       input: "**|**",               kind: "codeSpan",      output: "**|**"},
            ]
        }

        function test_removeDelimitersAt(data) {
            const position = data.input.indexOf("|")
            control.text = data.input.replace("|", "")
            control.cursorPosition = position

            control.removeDelimitersAt(position, data.kind)

            compare(control.text, data.output.replace("|", ""))
            compare(control.cursorPosition, data.output.indexOf("|"))
        }

        // The strip is a single edit block: one undo restores the whole run at once.
        function test_removeDelimitersAt_singleUndo() {
            control.text = "x****y"
            control.cursorPosition = 3 // enclosed by the "**" pair on each side

            control.removeDelimitersAt(3, "bold")
            compare(control.text, "xy")

            control.undo()
            compare(control.text, "x****y")
        }

        // ── keyboard typing / navigation / selection

        readonly property var multiLineText: [
            "Typing on first row", "Typing on the second row", "Typing on the third row"]

        function typeText(str) {
            for (let i = 0; i < str.length; i++)
                keyClick(str[i])
        }

        // Types each line followed by Shift+Enter, so lines are separated by real "\n".
        function typeMultiline(lines) {
            for (let i = 0; i < lines.length; i++) {
                typeText(lines[i])
                keyClick(Qt.Key_Enter, Qt.ShiftModifier)
            }
        }

        // A fresh ChatTextArea is empty plain text (no RichText document, no HTML doctype).
        function test_empty_defaultState() {
            compare(control.length, 0)
            compare(control.text, "")
            compare(control.sendableText(), "")
        }

        // Typing markdown-neutral characters lands verbatim. (The old "every ASCII char" test no
        // longer applies: `*/@/~/: are interception triggers, exercised by the dedicated tests.)
        function test_typing_plainTextRoundTrips() {
            control.forceActiveFocus()
            typeText("Hello World 123")

            compare(control.text, "Hello World 123")
            compare(control.sendableText(), "Hello World 123")
        }

        // Arrow-key navigation across a multi-line document. Shift+Enter yields real newlines, so
        // the document is the three lines joined by "\n" plus a trailing "\n" (4 blocks).
        function test_navigation_arrowKeysMoveCaret() {
            control.forceActiveFocus()
            typeMultiline(multiLineText)

            compare(control.text, multiLineText.join("\n") + "\n")
            compare(control.lineCount, 4)

            control.cursorPosition = control.length
            keyClick(Qt.Key_Right)
            compare(control.cursorPosition, control.length, "caret is clamped at the end")

            keyClick(Qt.Key_Left)
            compare(control.cursorPosition, control.length - 1)

            // Column-preserving vertical navigation from column 5 of the third line (index 45+5).
            control.cursorPosition = 50
            keyClick(Qt.Key_Up)
            compare(control.cursorPosition, 25, "column 5 of the second line (20 + 5)")
            keyClick(Qt.Key_Up)
            compare(control.cursorPosition, 5, "column 5 of the first line")
            keyClick(Qt.Key_Down)
            compare(control.cursorPosition, 25)
            keyClick(Qt.Key_Down)
            compare(control.cursorPosition, 50)
        }

        // Shift+arrow extends the selection one character at a time (a "\n" is one character).
        function test_selection_shiftArrowSelects() {
            control.forceActiveFocus()
            typeMultiline(multiLineText)
            control.cursorPosition = control.length

            keyClick(Qt.Key_Right, Qt.ShiftModifier)
            compare(control.selectedText, "", "nothing to select past the end")

            keyClick(Qt.Key_Left, Qt.ShiftModifier)
            compare(control.selectedText, "\n", "the trailing newline")
        }

        // Select-all selects the whole "\n"-joined document.
        function test_selectAll_keyboardSelectsWholeDocument() {
            control.forceActiveFocus()
            typeMultiline(multiLineText)

            keySequence(StandardKey.SelectAll)
            compare(control.selectedText, multiLineText.join("\n") + "\n")
        }

        // Select-all / cut / paste round-trips the document through the clipboard.
        function test_cutPaste_keyboardRoundTrip() {
            control.forceActiveFocus()
            typeMultiline(multiLineText)
            const whole = multiLineText.join("\n") + "\n"

            keySequence(StandardKey.SelectAll)
            keySequence(StandardKey.Cut)
            compare(control.text, "")

            keySequence(StandardKey.Paste)
            tryCompare(control, "text", whole)
        }

        // Standard (non-intercepted) caret-navigation keys behave as in a plain editor. The keys
        // ChatTextArea deliberately overrides (Bold/Italic/InsertLineSeparator, quote/fence
        // handling) are covered by the formatting and quote tests above; text-editing keys
        // (Backspace, character limit) are covered by their own tests.
        function test_standardNavigationKeys_data() {
            // Single line "alpha beta gamma": word starts at 0/6/11, end of line at 16.
            return [
                {tag: "MoveToNextChar",     from: 0,  key: StandardKey.MoveToNextChar,     to: 1},
                {tag: "MoveToPreviousChar", from: 5,  key: StandardKey.MoveToPreviousChar, to: 4},
                {tag: "MoveToNextWord",     from: 0,  key: StandardKey.MoveToNextWord,     to: 6},
                {tag: "MoveToPreviousWord", from: 16, key: StandardKey.MoveToPreviousWord, to: 11},
                {tag: "MoveToStartOfLine",  from: 16, key: StandardKey.MoveToStartOfLine,  to: 0},
                {tag: "MoveToEndOfLine",    from: 0,  key: StandardKey.MoveToEndOfLine,    to: 16},
            ]
        }

        function test_standardNavigationKeys(data) {
            control.text = "alpha beta gamma"
            control.forceActiveFocus()
            control.cursorPosition = data.from

            keySequence(data.key)
            compare(control.cursorPosition, data.to)
        }

        // macOS only: Cmd+Backspace / Cmd+Delete remove to the start / end of the line.
        function test_macLineDeletion_data() {
            return [
                {tag: "Cmd+Backspace", text: "alpha beta\ngamma delta", from: 16,
                 key: Qt.Key_Backspace, expected: "alpha beta\n delta", to: 11},
                {tag: "Cmd+Delete", text: "alpha beta\ngamma delta", from: 5,
                 key: Qt.Key_Delete, expected: "alpha\ngamma delta", to: 5},
                {tag: "Cmd+Backspace at line start", text: "alpha\nbeta", from: 6,
                 key: Qt.Key_Backspace, expected: "alpha\nbeta", to: 6},
                {tag: "Cmd+Delete at line end", text: "alpha\nbeta", from: 5,
                 key: Qt.Key_Delete, expected: "alpha\nbeta", to: 5},
                {tag: "Cmd+Backspace in quote keeps prefix", text: "> alpha beta", from: 8,
                 key: Qt.Key_Backspace, expected: "> beta", to: 2},
            ]
        }

        function test_macLineDeletion(data) {
            if (Qt.platform.pluginName !== "cocoa")
                skip("macOS-only key bindings")

            control.text = data.text
            control.forceActiveFocus()
            control.cursorPosition = data.from

            keyClick(data.key, Qt.ControlModifier)
            compare(control.text, data.expected)
            compare(control.cursorPosition, data.to)

            if (data.expected !== data.text) {
                keySequence(StandardKey.Undo)
                compare(control.text, data.text)
            }
        }

        function test_macLineDeletion_removesSelection() {
            if (Qt.platform.pluginName !== "cocoa")
                skip("macOS-only key bindings")

            control.text = "alpha beta gamma"
            control.forceActiveFocus()
            control.select(6, 11)

            keyClick(Qt.Key_Backspace, Qt.ControlModifier)
            compare(control.text, "alpha gamma")
        }

        // ── mentions behave as a single atomic object
        //
        // In ChatTextArea a mention is one embedded object char (U+FFFC), so the "mention acts
        // like a single character under the caret" scenarios reduce to plain object-char handling.

        // "Hello " + <mention @JohnDoe> + "!" — the mention object sits at index 6.
        function makeHelloMention() {
            control.text = "Hello "
            control.insertMention(control.length, "@JohnDoe", "0x0JohnDoe")
            control.insert(control.length, "!")
            tryCompare(mentionsRepeater, "count", 1)
            control.forceActiveFocus()
        }

        // Left/Right step over the whole mention in a single press (it is one object char).
        function test_mention_cursorSkipsAsOneChar() {
            makeHelloMention()

            control.cursorPosition = 6
            keyClick(Qt.Key_Right)
            compare(control.cursorPosition, 7)

            keyClick(Qt.Key_Left)
            compare(control.cursorPosition, 6)
        }

        // Shift+arrow selects the whole mention object at once.
        function test_mention_selectedAsOneChar() {
            makeHelloMention()

            control.cursorPosition = 6
            keyClick(Qt.Key_Right, Qt.ShiftModifier)

            compare(control.selectionStart, 6)
            compare(control.selectionEnd, 7)
            compare(control.selectedText, String.fromCharCode(0xFFFC))
        }

        // A mention survives edits to the surrounding text and keeps serializing to its pub key.
        function test_mention_survivesSurroundingEdits() {
            makeHelloMention()
            compare(control.sendableText(), "Hello @0x0JohnDoe!")

            control.cursorPosition = control.length
            keyClick(Qt.Key_Backspace) // remove the trailing "!"

            tryCompare(mentionsRepeater, "count", 1)
            compare(control.sendableText(), "Hello @0x0JohnDoe")
            compare(mentionsRepeater.itemAt(0).pubKey, "0x0JohnDoe")
        }

        // Replacing a selection that spans the mention removes it (and its model entry).
        function test_mention_removedByLargeSelectionReplace() {
            makeHelloMention()

            control.select(3, 8) // "lo " + <mention> + "!"
            verify(control.selectedText.indexOf(String.fromCharCode(0xFFFC)) !== -1)

            keyClick("s")
            tryCompare(mentionsRepeater, "count", 0)
            compare(control.text, "Hels")
            compare(control.sendableText(), "Hels")
        }
    }
}
