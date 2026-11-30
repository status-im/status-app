import QtQuick
import QtQuick.Controls

import StatusQ
import StatusQ.Controls
import StatusQ.Core.Theme
import StatusQ.Core.Utils
import StatusQ.Internal

// Self-contained chat text input: a text area driving live, simplified-markdown
// syntax highlighting, with quote-block vertical bars and mention pills rendered on
// top, plus chat-specific key handling (triple-backtick fence completion and an
// undo/redo loop that absorbs format-only edit steps).
StatusTextArea {
    id: root

    // Toggles the quote-block vertical bar overlay.
    property bool quoteBarVisible: true

    property alias formatUnclosedCodeFence: highlighter.formatUnclosedCodeFence
    property alias fullLineHeightEmojis: highlighter.fullLineHeightEmojis
    property alias codeBackground: highlighter.codeBackground
    property alias delimiterColor: highlighter.delimiterColor
    property alias linkColor: highlighter.linkColor
    property alias quoteTextColor: highlighter.quoteTextColor
    property alias spellCheckUnderlineColor: highlighter.spellCheckUnderlineColor
    property bool spellCheckEnabled: true
    property var spellCheckLanguages: [LanguageService.defaultSpellcheckLanguageCode]
    property string spellCheckDictsDir
    property bool spellCheckSkipCapitalizedWords: true
    readonly property alias spellChecker: highlighter.spellChecker

    function replaceSpellingSuggestion(replacement) {
        if (root.readOnly)
            return
        const newLength = root.length - spellChecker.suggestionWord.length + replacement.length
        if (newLength > root.characterLimit) {
            root.attemptToExceedHardLimit()
            return
        }
        const backwards = root.cursorPosition === root.selectionStart
        const selection = highlighter.replaceSpellingSuggestion(
                            replacement, root.selectionStart, root.selectionEnd)
        if (selection.selectionStart === selection.selectionEnd) {
            root.cursorPosition = selection.selectionStart
            d.ensureCursorRectanglePosition()
        } else {
            root.select(backwards ? selection.selectionEnd : selection.selectionStart,
                        backwards ? selection.selectionStart : selection.selectionEnd)
        }
    }

    // Background color needed for proper rendering of quote block's vertical line.
    property color backgroundColor: Theme.palette.background

    // Hard cap on the document length (in characters; a mention pill counts as 1).
    // Regular typing and paste that would exceed it are blocked before insertion.
    // Any overflow that slips past them is trimmed by the onTextChanged
    // backstop below. Every rejected attempt emits attemptToExceedHardLimit.
    property int characterLimit: 2000

    // Emitted whenever an insertion is prevented (or trimmed) because it would
    // exceed characterLimit.
    signal attemptToExceedHardLimit()

    // Emitted when a paste is attempted while the clipboard holds an image (desktop only).
    // ChatTextArea does not handle images itself — it signals the intent and the host decides
    // what to do (e.g. read ClipboardUtils.imageBase64 and add it to the input's image area).
    signal pasteImageRequested()

    // When false, "@" is plain text: no mention is ever entered, and neither paste nor
    // loadText() turns anything into a mention pill.
    property bool mentionsEnabled: true

    readonly property alias linksModel: highlighter.linksModel
    readonly property alias mentionsModel: highlighter.mentionsModel

    // True when the caret is in the middle of typing a mention: an "@" at line/text start
    // or right after whitespace, followed only by non-whitespace up to the caret, and not
    // inside a code span/block.
    readonly property bool enteringSuggestion: d.mentionContext.entering

    // The partial name typed after that "@" (up to the caret); "" when not entering a
    // suggestion.
    readonly property string mentionsFilter: d.mentionContext.filter

    // True when the caret is in the middle of typing an emoji shortcode: a ":" at line/text
    // start or right after whitespace, followed by at least two token chars ([a-zA-Z0-9_]) up
    // to the caret, and not inside a code span/block.
    readonly property bool enteringEmoji: d.emojiContext.entering

    // The partial shortcode typed after that ":" (up to the caret); "" when not entering one.
    readonly property string emojiFilter: d.emojiContext.filter

    // When true, an ASCII emoticon (":)", ";P", "<3"…) typed as a whole word is replaced by the
    // corresponding emoji once the word is completed with a space or a newline. The host can also
    // force it (e.g. right before sending) via convertAsciiEmoji().
    property bool asciiEmojiConversion: false

    // Replaces the ASCII emoticon ending at the caret, if any, with its emoji. No-op when
    // asciiEmojiConversion is off, when there is a selection, or when the word isn't an emoticon.
    function convertAsciiEmoji() {
        const match = d.asciiEmojiBeforeCaret()
        if (!match)
            return
        highlighter.replaceText(match.start, root.cursorPosition, match.emoji)
    }

    function insertMention(pos, name, pubKey) {
        highlighter.insertMention(pos, name, pubKey)
    }
    // Returns the content as plain text with mention pills as their "@"+pubKey wire form.
    // (Named to avoid shadowing TextArea's built-in getText(start, end).)
    function textWithMentions() {
        return highlighter.textWithMentions()
    }
    // Loads `text`, converting textual mentions ("@0x…", "@0x00001") into pills. `names` maps
    // pubKey → display name.
    function loadText(text, names) {
        highlighter.setTextWithMentions(text, names || ({}))
    }
    function parseQuoteBlocks(text) {
        return highlighter.parseQuoteBlocks(text)
    }
    function emphasisAt(pos) {
        return highlighter.emphasisAt(pos)
    }
    function nodeAt(pos) {
        return highlighter.nodeAt(pos)
    }
    function removeFormatting(pos, kind) {
        highlighter.removeFormatting(pos, kind)
        d.ensureCursorRectanglePosition()
    }
    function replaceFormatting(pos, fromKind, toKind) {
        const r = highlighter.replaceFormatting(pos, fromKind, toKind)
        if (r.selectionStart === r.selectionEnd)
            cursorPosition = r.selectionStart
        else
            select(r.selectionStart, r.selectionEnd)
    }
    function delimitersAt(pos) {
        return highlighter.delimitersAt(pos)
    }
    function delimitersAtSelection(start, end) {
        return highlighter.delimitersAtSelection(start, end)
    }
    function removeDelimitersAtSelection(start, end, kind) {
        highlighter.removeDelimitersAtSelection(start, end, kind)
        d.ensureCursorRectanglePosition()
    }
    function addFormatting(start, end, kind) {
        const r = highlighter.addFormatting(start, end, kind)
        if (r.selectionStart === r.selectionEnd)
            cursorPosition = r.selectionStart
        else
            select(r.selectionStart, r.selectionEnd)
    }
    function removeDelimitersAt(pos, kind) {
        highlighter.removeDelimitersAt(pos, kind)
        d.ensureCursorRectanglePosition()
    }
    function inUnclosedCodeFence(pos) {
        return highlighter.inUnclosedCodeFence(pos)
    }

    // Custom copy/cut/paste preserving mention pills via a private clipboard MIME.
    // Exposed so the external context menu and the Ctrl+C/X/V shortcuts
    // share the exact same logic.

    // Copy the current selection. No-op when there is no selection.
    function copySelection() {
        if (root.selectionStart === root.selectionEnd)
            return
        highlighter.copySelectionToClipboard(root.selectionStart, root.selectionEnd)
    }

    // Copy the selection then delete it as one joinable, mention-aware edit
    // (deleteRange, not remove). No-op when there is no selection.
    function cutSelection() {
        if (root.selectionStart === root.selectionEnd)
            return
        highlighter.copySelectionToClipboard(root.selectionStart, root.selectionEnd)
        TextDocumentUtils.deleteRange(root.textDocument,
                                      root.selectionStart, root.selectionEnd)
    }

    // Paste clipboard text at the caret/selection, restoring pills and enforcing
    // the hard character limit. Rejects the whole paste (inserts nothing) when it
    // would exceed the limit.
    function pasteText() {
        // Image paste is desktop-only and handled by the host: signal the intent and stop
        // (no text is pasted). Reading the clipboard image is left to the host.
        if (!Utils.isMobile && ClipboardUtils.hasImage) {
            root.pasteImageRequested()
            return
        }
        // With a plain-text selection active, pasting a bare URL turns the selection into the
        // link's label ("[selection](url)") instead of replacing it. Only clean single-line text
        // qualifies — pills, emoji or newlines fall back to a normal replace (isPlainTextRange).
        const selLen = root.selectionEnd - root.selectionStart
        const url = ClipboardUtils.text.trim()
        const wrapAsLink = selLen > 0
                && highlighter.isSingleUrl(url)
                && highlighter.isPlainTextRange(root.selectionStart, root.selectionEnd)

        // The clipboard's plain text length is the character count; for an internal
        // mention paste this slightly over-counts (names vs 1-char pills), erring
        // toward stricter blocking. When wrapping, the selection is kept as the label, so the
        // added length is the wrapping syntax ("[", "](", ")") plus the url — not url − selection.
        const newLength = wrapAsLink ? root.length + 4 + url.length
                                     : root.length - selLen + ClipboardUtils.text.length
        if (newLength > root.characterLimit) {
            root.attemptToExceedHardLimit()
            return
        }

        if (wrapAsLink) {
            const start = root.selectionStart
            highlighter.wrapSelectionInLink(start, root.selectionEnd, url)
            root.cursorPosition = start + selLen + url.length + 4 // just after the closing ")"
            d.ensureCursorRectanglePosition()
            return
        }

        highlighter.pasteFromClipboard(root.selectionStart, root.selectionEnd,
                                       root.cursorPosition)
        d.ensureCursorRectanglePosition()
    }

    wrapMode: TextEdit.Wrap
    background: null

    // Emoji sizing is baked into per-character formats by the highlighter (from the document's
    // default font). QSyntaxHighlighter only reruns on content changes, so a font change alone
    // would leave the emoji sizes stale until the next edit — force a rehighlight here. By the
    // time fontChanged fires, TextArea has already propagated the new font to the document.
    onFontChanged: highlighter.rehighlight()

    // Keep the caret out of the "> " quote prefix so it feels atomic. Self-terminating:
    // re-firing with an already-snapped position is a no-op.
    onCursorPositionChanged: {
        if (root.selectionStart === root.selectionEnd) {
            const snapped = highlighter.snapToQuoteContent(root.cursorPosition)
            if (snapped !== root.cursorPosition)
                root.cursorPosition = snapped
        }
    }

    onTextChanged: {
        // Belt-and-suspenders backstop to the pre-emptive guards in Keys.onPressed. A few inputs
        // can't be blocked before insertion: IME/preedit commits (they arrive via inputMethodEvent,
        // not key events) and editor-driven inserts (e.g. the "> " quote continuation). If the
        // document still ends up over the limit, trim the overflow from the tail and signal.
        // Regular typing/paste never reach here — they are blocked before insertion above — so no
        // insert-then-remove flicker for the common paths. Trimming the tail brings the length back
        // to characterLimit in one step, so the re-entrant onTextChanged is a no-op.
        if (root.length > root.characterLimit) {
            root.remove(root.characterLimit, root.length)
            root.attemptToExceedHardLimit()
        }
    }

    ChatInputHighlighter {
        id: highlighter

        quickTextDocument: root.textDocument
        mentionsEnabled: root.mentionsEnabled
        textColor: root.color
        delimiterColor: root.Theme.palette.baseColor1
        linkColor: root.Theme.palette.primaryColor1
        quoteTextColor: root.Theme.palette.baseColor1
        spellChecker {
            enabled: root.spellCheckEnabled
            languages: root.spellCheckLanguages
            preferredLanguage: Qt.uiLanguage || "en"
            spellCheckDictsDir: root.spellCheckDictsDir
            skipCapitalizedWords: root.spellCheckSkipCapitalizedWords
            cursorPosition: root.cursorPosition
            composing: root.preeditText.length > 0
        }
        spellCheckUnderlineColor: root.Theme.palette.dangerColor1
    }

    // Mobile quote-block continuation. The OSK new-line button commits "\n" via
    // inputMethodEvent, bypassing Keys.onPressed entirely. We intercept here —
    // before the TextArea inserts anything — and apply the same logic as the
    // desktop Shift+Enter handler: continue with "\n> " or exit on double-empty.
    InputMethodEventFilter {
        target: root
        onInputMethodEventReceived: (imeEvent) => {
            if (imeEvent.commitString === " " || imeEvent.commitString === "\n")
                root.convertAsciiEmoji()
            if (imeEvent.commitString === "\n" && d.continueQuoteBlock()) {
                imeEvent.accept()
                return
            }
            // A multi-character commit carrying a newline is a clipboard paste delivered through
            // the IME — e.g. Android's virtual-keyboard context-menu "Paste", which reaches neither
            // Keys.onPressed nor the in-app menu. Inside a quote block the TextArea would insert it
            // verbatim and break out of the quote, so route it through the same quote-aware paste
            // path (pasteText → pasteFromClipboard) and consume the event to suppress the raw
            // insertion. The committed text equals the clipboard for an OSK paste, so pasteText's
            // ClipboardUtils-based logic (char limit, mention restore, "> " prefixing) applies.
            if (imeEvent.commitString.length > 1 && imeEvent.commitString.includes("\n")
                    && highlighter.isInQuoteBlock(root.cursorPosition)) {
                root.pasteText()
                imeEvent.accept()
                return
            }
            // An OSK "Paste" of a single URL over a selection arrives as a plain (newline-free)
            // commit, so it misses the branch above. Route it through the same pasteText() path so
            // the selection-aware link wrapping applies, and consume the raw insertion. Gated on a
            // live selection (rare during OSK typing) so ordinary typing is unaffected.
            if (imeEvent.commitString.length > 1
                    && root.selectionStart !== root.selectionEnd
                    && highlighter.isSingleUrl(imeEvent.commitString)) {
                root.pasteText()
                imeEvent.accept()
            }
        }
    }

    QtObject {
        id: d

        // Quote-block continuation shared by the desktop key handler (Enter/Shift+Enter) and the
        // mobile IME handler (OSK new-line). When the caret is inside a quote block, start a new
        // "> " line — or, on two consecutive empty quote lines, drop them to exit the quote.
        // Returns true when it handled the caret (so the caller should consume its event), false
        // when the caret isn't in a quote block.
        function continueQuoteBlock() {
            if (!highlighter.isInQuoteBlock(root.cursorPosition))
                return false
            const prevPos = highlighter.endOfPreviousBlock(root.cursorPosition)
            if (prevPos !== root.cursorPosition
                    && highlighter.isEmptyQuoteBlock(root.cursorPosition)
                    && highlighter.isEmptyQuoteBlock(prevPos)) {
                // Two consecutive empty quote lines — drop them to exit the quote.
                // prevPos sits at offset 2 of the previous empty line, so prevPos - 2
                // is that line's start.
                root.remove(prevPos - 2, root.cursorPosition)
            } else {
                root.insert(root.cursorPosition, "\n> ")
            }
            return true
        }

        // {entering, filter} for the mention being typed at the caret. Recomputed on text
        // or caret changes; isInsideCode reuses the highlighter's cached AST.
        readonly property var mentionContext: {
            root.text
            root.cursorPosition
            root.preeditText
            root.mentionsEnabled
            return d.computeMentionContext()
        }

        // Splices the IME preedit (composition) text into the committed text at the caret so
        // filtering sees what the user visually typed. Returns { text, caret, cursor } where
        // `cursor` is the committed caret (preedit sits there) — used to map effective-text
        // indices back to the committed document for highlighter.isInsideCode. preeditText is
        // "" when no IME composition is active, leaving text/caret equal to the committed ones.
        function composeWithPreedit() {
            const committed = root.text
            const cursor = root.cursorPosition
            const preedit = root.preeditText
            return {
                text: committed.substring(0, cursor) + preedit + committed.substring(cursor),
                caret: cursor + preedit.length,
                cursor: cursor
            }
        }

        function computeMentionContext() {
            const { text, caret, cursor } = d.composeWithPreedit()
            const none = { entering: false, filter: "" }
            if (!root.mentionsEnabled)
                return none

            // Walk back from the caret: only non-whitespace may precede it, and we must
            // reach an "@". Whitespace before any "@" means no mention in progress.
            let at = -1
            for (let i = caret; i > 0; --i) {
                const ch = text.charAt(i - 1)
                if (ch === "@") { at = i - 1; break }
                if (/\s/.test(ch)) return none
            }
            if (at < 0)
                return none

            // The "@" must start a token: at text/line start, or right after whitespace.
            if (at > 0 && !/\s/.test(text.charAt(at - 1)))
                return none

            // Mentions are not allowed inside code spans/blocks. isInsideCode indexes the
            // committed document; the preedit block sits at `cursor`, so map any index
            // inside/after it back to the committed caret.
            if (highlighter.isInsideCode(at <= cursor ? at : cursor))
                return none

            return { entering: true, filter: text.substring(at + 1, caret) }
        }

        // {entering, filter} for the emoji shortcode being typed at the caret. Recomputed on
        // text or caret changes; isInsideCode reuses the highlighter's cached AST.
        readonly property var emojiContext: {
            root.text
            root.cursorPosition
            root.preeditText
            return d.computeEmojiContext()
        }

        function computeEmojiContext() {
            const { text, caret, cursor } = d.composeWithPreedit()
            const none = { entering: false, filter: "" }

            // Walk back from the caret: only shortcode chars ([a-zA-Z0-9_]) may precede it, and
            // we must reach a ":". Any other char before a ":" means no emoji in progress.
            let colon = -1
            for (let i = caret; i > 0; --i) {
                const ch = text.charAt(i - 1)
                if (ch === ":") { colon = i - 1; break }
                if (!/[a-zA-Z0-9_]/.test(ch)) return none
            }
            if (colon < 0)
                return none

            // The ":" must start a token: at text/line start, or right after whitespace.
            if (colon > 0 && !/\s/.test(text.charAt(colon - 1)))
                return none

            // Emoji shortcodes are not allowed inside code spans/blocks. isInsideCode indexes
            // the committed document; the preedit block sits at `cursor`, so map any index
            // inside/after it back to the committed caret.
            if (highlighter.isInsideCode(colon <= cursor ? colon : cursor))
                return none

            const filter = text.substring(colon + 1, caret)

            // Trigger only after at least two shortcode chars have been typed.
            if (filter.length < 2)
                return none

            return { entering: true, filter: filter }
        }

        // { start, emoji } for the ASCII emoticon ending at the caret, or null. The emoticon must
        // be a whole word (text/line start or right after whitespace) and outside code.
        function asciiEmojiBeforeCaret() {
            if (!root.asciiEmojiConversion
                    || root.selectionStart !== root.selectionEnd
                    || root.preeditText.length > 0)
                return null

            const caret = root.cursorPosition
            const from = Math.max(0, caret - Emoji.maxAsciiEmojiLength())
            const chunk = root.getText(from, caret)

            // Longest match first, so ">:)" wins over ":)".
            for (let start = 0; start < chunk.length; ++start) {
                if (start > 0 && !/\s/.test(chunk.charAt(start - 1)))
                    continue
                if (start === 0 && from > 0 && !/\s/.test(root.getText(from - 1, from)))
                    continue

                const emoji = Emoji.getAsciiEmoji(chunk.substring(start))
                if (!emoji)
                    continue

                const pos = from + start
                return highlighter.isInsideCode(pos) ? null : { start: pos, emoji: emoji }
            }
            return null
        }

        // Triggers repainting the caret at the right place after an out-of-band
        // document edit (paste, or removing formatting). The highlighter mutates
        // the document and re-applies char formats as part of the same change —
        // notably bold, which makes glyphs of different width (like wider for bold).
        // The editor computes the cursor rectangle against the layout as it was
        // BEFORE that re-formatting, so the caret is painted at the wrong x —
        // where the same index would sit in normal-weight text — even though
        // `cursorPosition` (the index) is already correct. Simply calling select
        // passing current selection updates the visual caret position.
        function ensureCursorRectanglePosition() {
            root.select(root.selectionStart, root.selectionEnd)
        }
    }

    TextMetrics {
        id: gtMetrics
        font: root.font
        text: ">"
    }

    // Quote-block vertical bar; positions come from the markdown parser.
    Repeater {
        model: {
            if (!root.quoteBarVisible)
                return null

            root.formatUnclosedCodeFence // re-eval on toggle
            return highlighter.parseQuoteBlocks(root.text)
        }

        delegate: ChatTextAreaQuoteBar {
            required property var modelData
            objectName: "chatTextAreaQuoteBar"

            readonly property int lastLinePosition:
                Math.max(startPosition, endPosition - 1)

            // The quote group's document range (a ChatInputHighlighter.parseQuoteBlocks
            // entry's start/end).
            readonly property int startPosition: modelData.start
            readonly property int endPosition: modelData.end

            readonly property rect startRect: {
                root.leftPadding; root.topPadding // recompute on layout change
                root.contentHeight; root.width

                // clamp: positions may briefly outrun a just-shrunk document
                return root.positionToRectangle(Math.min(startPosition, root.length))
            }
            readonly property rect lastRect: {
                root.leftPadding; root.topPadding // recompute on layout change
                root.contentHeight; root.width
                return root.positionToRectangle(Math.min(lastLinePosition, root.length))
            }

            x: startRect.x
            y: startRect.y

            // Width of the bar's cell (the "> " prefix advance width).
            width: gtMetrics.advanceWidth
            height: lastRect.y + lastRect.height - startRect.y

            backgroundColor: root.backgroundColor
            barColor: root.Theme.palette.baseColor1
        }
    }

    // Mention pills, rendered on top of the embedded objects.
    Repeater {
        model: highlighter.mentionsModel

        delegate: ChatTextAreaMentionPill {
            objectName: "chatTextAreaMentionPill"
            readonly property int position: model.position

            selected: root.selectionStart <= position && position < root.selectionEnd

            readonly property rect _r: {
                root.leftPadding; root.topPadding // recompute on layout change
                root.contentHeight; root.width; highlighter.layoutRevision
                return root.positionToRectangle(Math.min(position, root.length))
            }
            // Measured on the mention's own line: the next position can be
            // on the next line when the text wraps right after the mention.
            readonly property real mentionWidth: {
                root.contentHeight; root.width; highlighter.layoutRevision
                return highlighter.objectWidthAt(position)
            }

            x: _r.x
            y: _r.y

            // Math.min so a mention occupying the whole line doesn't overflow
            width: Math.min(mentionWidth, root.width - x)
            height: _r.height

            name: model.name
            pubKey: model.pubKey

            font.family: root.font.family
            font.pixelSize: root.font.pixelSize
        }
    }

    Keys.onPressed: (event) => {
        // Hard character limit: block any keystroke that would grow the document past the limit,
        // before the native insertion happens (no reactive removal). A "printable" key carries
        // text and no command modifier; navigation/deletion keys and shortcuts (Copy/Cut/Paste/
        // Undo/Redo, handled below) are not inserts. Typing that replaces a selection is allowed
        // when the net length still fits.
        const inserts = event.text.length > 0
                && !(event.modifiers & (Qt.ControlModifier | Qt.MetaModifier | Qt.AltModifier))
                && event.key !== Qt.Key_Backspace
                && event.key !== Qt.Key_Delete
                && event.key !== Qt.Key_Escape
        if (inserts) {
            const selLen = root.selectionEnd - root.selectionStart
            if (root.length - selLen + 1 > root.characterLimit) {
                event.accepted = true
                root.attemptToExceedHardLimit()
                return
            }
        }

        // Convert the ASCII emoticon completed by this key before its own insertion happens, so
        // the caret still sits right at the end of the word. The key then types as usual.
        if (event.key === Qt.Key_Space || event.key === Qt.Key_Return
                || event.key === Qt.Key_Enter)
            root.convertAsciiEmoji()

        // Intercept the 3rd backtick typed right after "``" and perform
        // the "``" -> "```" replacement ourselves, as a single joinable
        // edit block (see TextDocumentUtils.handleTripleBacktick).
        if (event.key === Qt.Key_QuoteLeft
                && root.selectionStart === root.selectionEnd
                && root.cursorPosition >= 2
                && root.getText(root.cursorPosition - 2,
                                root.cursorPosition) === "``") {
            event.accepted = true
            TextDocumentUtils.handleTripleBacktick(root.textDocument,
                                                   root.cursorPosition)
            return
        }

        // Custom copy/paste so mentions survive round-trips inside the editor (via a private
        // clipboard MIME) and collapse to their name text when pasted into other apps.
        if (event.matches(StandardKey.Copy)
                && root.selectionStart !== root.selectionEnd) {
            event.accepted = true
            root.copySelection()
            return
        }
        if (event.matches(StandardKey.Cut)
                && root.selectionStart !== root.selectionEnd) {
            event.accepted = true
            root.cutSelection()
            return
        }
        if (event.matches(StandardKey.Paste)) {
            event.accepted = true
            root.pasteText()
            return
        }

        // Quote-block continuation and atomic "> " editing. These mirror the
        // ChatInputMentions UX: Enter/Shift+Enter inside a quote start a new "> " line (two
        // on an empty quote line exit), a single Backspace at the start of quote content removes
        // the whole "> " prefix, Delete at a line end before a quote joins the lines, and Left at
        // content-start jumps to the previous line.
        const noShift = !(event.modifiers & Qt.ShiftModifier)
        const noSelection = root.selectionStart === root.selectionEnd

        if ((event.key === Qt.Key_Return || event.key === Qt.Key_Enter)
                && d.continueQuoteBlock()) {
            event.accepted = true
            return
        }

        // Outside a quote, Shift+Enter must also behave like Enter: insert a real newline (a new
        // block) instead of QQuickTextEdit's default soft line separator (U+2028), which stays
        // inside the current block and breaks the one-line-per-block model the parser and the
        // quote-bar overlay rely on. (insert() turns "\n" into a block separator.)
        if ((event.key === Qt.Key_Return || event.key === Qt.Key_Enter)
                && (event.modifiers & Qt.ShiftModifier)) {
            event.accepted = true
            if (!noSelection)
                root.remove(root.selectionStart, root.selectionEnd)
            root.insert(root.cursorPosition, "\n")
            return
        }

        // macOS: Cmd+Backspace / Cmd+Delete remove from the caret to the start / end of the
        // visual line (or the selection). Qt binds neither there. At the line edge nothing
        // is removed and the key falls through. Keyed on the platform plugin because that
        // is what selects the key bindings.
        if (Qt.platform.pluginName === "cocoa" && (event.key === Qt.Key_Backspace || event.key === Qt.Key_Delete)
                && (event.modifiers & Qt.ControlModifier)
                && !(event.modifiers & Qt.AltModifier)) {
            let from = root.selectionStart
            let to = root.selectionEnd
            if (noSelection) {
                const lineY = root.cursorRectangle.y + root.cursorRectangle.height / 2
                if (event.key === Qt.Key_Backspace) {
                    from = highlighter.snapToQuoteContent(root.positionAt(0, lineY))
                    to = root.cursorPosition
                } else {
                    from = root.cursorPosition
                    to = root.positionAt(root.width, lineY)
                }
            }
            if (from < to) {
                event.accepted = true
                TextDocumentUtils.deleteRange(root.textDocument, from, to)
                return
            }
        }

        if (event.key === Qt.Key_Backspace && noSelection
                && highlighter.isQuoteContentStart(root.cursorPosition)) {
            event.accepted = true
            root.remove(root.cursorPosition - 2, root.cursorPosition)
            return
        }

        if (event.key === Qt.Key_Delete && noSelection
                && highlighter.isLineEndBeforeQuoteBlock(root.cursorPosition)) {
            // Empty line: remove only the paragraph separator (the caret snap lands
            // it after "> "). Non-empty line: also drop the "> " so content joins.
            const count = highlighter.isBlockEmpty(root.cursorPosition) ? 1 : 3
            event.accepted = true
            root.remove(root.cursorPosition, root.cursorPosition + count)
            return
        }

        if (event.key === Qt.Key_Left && noShift
                && highlighter.isQuoteContentStart(root.cursorPosition)) {
            event.accepted = true
            root.cursorPosition = highlighter.endOfPreviousBlock(root.cursorPosition)
            return
        }

        // Backspace deletes by code point (QTextCursor::deletePreviousChar), so a ZWJ
        // emoji sequence would come apart one component at a time and leave a dangling
        // joiner. Delete needs no such help: it moves by cursor position, which Qt puts
        // on grapheme boundaries. Only emoji are expanded: an Indic syllable or a letter
        // with combining accents keeps losing its last code point, as in a plain TextEdit.
        // Only kicks in when the emoji is longer than one character, so plain text keeps
        // falling through to native handling (and with it Qt's undo coalescing).
        if (event.key === Qt.Key_Backspace && noSelection
                && !(event.modifiers & (Qt.ControlModifier | Qt.AltModifier))
                && root.cursorPosition > 0) {
            const clusterStart = TextDocumentUtils.previousEmojiClusterStart(
                                   root.textDocument, root.cursorPosition)
            if (root.cursorPosition - clusterStart > 1) {
                event.accepted = true
                root.remove(clusterStart, root.cursorPosition)
                return
            }
        }

        // A deletion can move a mention into code (and trigger a demotion) only when it
        // removes a backtick or a mention. In that case perform it ourselves as a raw,
        // joinable edit so the reactive demotion folds into the same undo command (same
        // idea as handleTripleBacktick). Plain Backspace/Delete only; word-delete
        // (Ctrl/Alt) and unrelated deletions fall through to native handling.
        if ((event.key === Qt.Key_Backspace || event.key === Qt.Key_Delete)
                && !(event.modifiers & (Qt.ControlModifier | Qt.AltModifier))) {
            let from = -1, to = -1
            if (root.selectionStart !== root.selectionEnd) {
                from = root.selectionStart
                to = root.selectionEnd
            } else if (event.key === Qt.Key_Backspace && root.cursorPosition > 0) {
                from = root.cursorPosition - 1
                to = root.cursorPosition
            } else if (event.key === Qt.Key_Delete && root.cursorPosition < root.length) {
                from = root.cursorPosition
                to = root.cursorPosition + 1
            }

            if (from >= 0) {
                const removed = root.getText(from, to)
                const objectChar = String.fromCharCode(0xFFFC)
                if (removed.indexOf("`") >= 0 || removed.indexOf(objectChar) >= 0) {
                    event.accepted = true
                    TextDocumentUtils.deleteRange(root.textDocument, from, to)
                    return
                }
            }
        }

        // It's necessary to handle undo/redo in a loop in order to
        // handle formatting changes of text blocks, detected as changes
        // not changing the actual text (like indentation of quote blocks).
        if (event.matches(StandardKey.Undo)) {
            let text = ""
            event.accepted = true

            do {
                if (!root.canUndo)
                    return

                text = root.text
                root.undo()
            } while (text === root.text)

        } else if (event.matches(StandardKey.Redo)) {
            let text = ""
            event.accepted = true

            do {
                if (!root.canRedo)
                    return

                text = root.text
                root.redo()

            } while (text === root.text)
        }
    }
}
