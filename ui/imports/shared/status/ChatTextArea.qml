import QtQuick
import QtQuick.Controls

import StatusQ
import StatusQ.Components
import StatusQ.Controls
import StatusQ.Core.Theme
import StatusQ.Core.Utils
import StatusQ.Internal

import utils as AppUtils

// Self-contained chat text input: a text area driving live, simplified-markdown
// syntax highlighting, with quote-block vertical bars, mention pills and inline
// links rendered on top, plus chat-specific key handling (triple-backtick fence completion and an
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

    // Hard cap on the document length (in characters; a mention pill or inline link counts as 1).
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
    // loadText() turns anything into a mention pill. Inline links are unaffected.
    property bool mentionsEnabled: true

    readonly property alias linksModel: highlighter.linksModel
    readonly property alias mentionsModel: highlighter.mentionsModel
    readonly property alias inlineLinksModel: highlighter.inlineLinksModel

    // Resolved Status links, URL -> link as InlineLinkUtils.definition() takes it
    // (InlineLinkResolver.links). A bare link among them becomes an inline link that looks
    // like it does in a sent message: a pasted or loaded link at once, a typed one
    // once the caret leaves it. An inline link turned back into its URL, by undo or a
    // double-click, stays text. An inline link stays when its link drops out of the map, with the
    // label it had. The inline link is sent as its URL.
    property var inlineLinks: ({})
    // Inline links are shown: a Status link pasted on its own gets a space on
    // either side.
    property bool inlineLinksEnabled: false

    // An inline link was clicked. A double-click edits it instead (expandInlineLink()).
    signal inlineLinkClicked(string url)

    // The URL of the inline link at `pos`, or "" when there is none.
    function inlineLinkAt(pos) {
        return highlighter.inlineLinkAt(pos)
    }

    // Turns the inline link at `pos` back into its URL and selects it, for editing.
    // Returns false if the chip cannot be expanded.
    function expandInlineLink(pos) {
        if (root.readOnly)
            return false
        const url = highlighter.inlineLinkAt(pos)
        const end = highlighter.expandInlineLink(pos, root.characterLimit)
        if (end === -2)
            root.attemptToExceedHardLimit()
        if (end < 0)
            return false
        d.declinedLinks[url] = true
        root.select(pos, end)
        return true
    }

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

    // True when `text` inserted at `pos` would be glued to the mention before it. A mention directly
    // followed by a letter or a digit is sent as the raw key, so a space has to go in between.
    function needsSpaceAfterMention(pos, text) {
        return highlighter.needsSpaceAfterMention(pos, text)
    }

    function insertMention(pos, name, pubKey) {
        highlighter.insertMention(pos, name, pubKey)
    }
    // Returns the content as the plain text it is sent as: mention pills as "@"+pubKey,
    // inline links as their URLs and paragraph separators as '\n'.
    // (Named to avoid shadowing TextArea's built-in getText(start, end).)
    function sendableText() {
        return highlighter.sendableText()
    }
    // Loads `text`, converting textual mentions ("@0x…", "@0x00001") into pills. `names` maps
    // pubKey → display name.
    function loadText(text, names) {
        // A new text (another chat's draft, a message to edit): the links
        // declined or pasted in the previous one say nothing about it.
        d.declinedLinks = {}
        d.loadedLinks = {}
        // Only the labels resolved now carry over.
        d.keptDefinitions = Object.assign({}, d.resolvedDefinitions)
        d.lastPaste = null
        if (AppUtils.Utils.mayContainStatusLink(text)) {
            for (const link of highlighter.parseLinks(text))
                d.loadedLinks[link.text] = true
        }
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

    // Custom copy/cut/paste preserving mention pills and inline links via a private clipboard MIME.
    // Exposed so the external context menu and the Ctrl+C/X/V shortcuts
    // share the exact same logic.

    // Copy the current selection. No-op when there is no selection.
    function copySelection() {
        if (root.selectionStart === root.selectionEnd)
            return
        highlighter.copySelectionToClipboard(root.selectionStart, root.selectionEnd)
    }

    // Copy the selection then delete it as one joinable, object-aware edit
    // (deleteRange, not remove). No-op when there is no selection.
    function cutSelection() {
        if (root.selectionStart === root.selectionEnd)
            return
        highlighter.copySelectionToClipboard(root.selectionStart, root.selectionEnd)
        d.deleteRange(root.selectionStart, root.selectionEnd)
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

        if (wrapAsLink) {
            // The selection stays as the label with four markdown delimiters.
            if (root.length + 4 + url.length > root.characterLimit) {
                root.attemptToExceedHardLimit()
                return
            }
            const start = root.selectionStart
            highlighter.wrapSelectionInLink(start, root.selectionEnd, url)
            root.cursorPosition = start + selLen + url.length + 4 // just after the closing ")"
            d.ensureCursorRectanglePosition()
            return
        }

        const start = selLen ? root.selectionStart : root.cursorPosition
        const end = selLen ? root.selectionEnd : start
        const enabled = root.inlineLinksEnabled
        const insertedLength = highlighter.pasteFromClipboard(start, end, root.characterLimit,
                                     enabled && AppUtils.Utils.isStatusDeepLink(url), enabled)
        if (insertedLength < 0) {
            root.attemptToExceedHardLimit()
            return
        }
        if (enabled && insertedLength > 0)
            d.lastPaste = {start, end: start + insertedLength, text: root.text}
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
        // A typed link becomes an inline link once the caret leaves it.
        d.scheduleLinkConversion()
    }

    onInlineLinksChanged: {
        d.updateDefinitions()
        d.scheduleLinkConversion()
    }

    onInlineLinksEnabledChanged: d.scheduleLinkConversion()

    onTextChanged: {
        // Syntax highlighting can emit textChanged without changing the text.
        if (d.lastPaste && d.lastPaste.text !== root.text)
            d.lastPaste = null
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

        onLinksRefreshed: d.onLinksRefreshed()
    }

    // The inline link style of sent messages.
    MessageTextAppearance {
        id: inlineLinkAppearance
        theme: root.Theme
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
            // ClipboardUtils-based logic (char limit, mention and inline link restore, "> "
            // prefixing) applies.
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
                return
            }

            // The event replaces the selection or, without one, a range given relative to the caret.
            const hasSelection = root.selectionStart !== root.selectionEnd
            const from = hasSelection ? root.selectionStart
                                      : root.cursorPosition + imeEvent.replacementStart
            if (imeEvent.commitString.length > 0) {
                d.separateFromMention(from, imeEvent.commitString)
            } else if (!hasSelection && imeEvent.replacementLength > 0
                       && d.deleteKeepingMentionApart(from, from + imeEvent.replacementLength)) {
                // An OSK (e.g. on Android) can deliver its backspace like this.
                imeEvent.accept()
            }
        }
    }

    QtObject {
        id: d

        // Where the overlay of the embedded object (mention or inline link) at
        // `position` goes. Its width is measured on the object's own line: the
        // next position can be on the next line when the text wraps right after
        // the object. Kept within the text area, so an object filling a whole
        // line doesn't overflow. Reads what the layout depends on, so a binding
        // that calls it follows layout changes.
        function objectOverlayRect(position) {
            root.leftPadding; root.topPadding; root.contentHeight; root.width
            highlighter.layoutRevision
            const r = root.positionToRectangle(Math.min(position, root.length))
            const width = Math.max(0, Math.min(highlighter.objectWidthAt(position), root.width - r.x))
            return Qt.rect(r.x, r.y, width, r.height)
        }

        function isSelected(position) {
            return root.selectionStart <= position && position < root.selectionEnd
        }

        // Inserts a space at `pos` when `text`, about to be inserted there, would otherwise be
        // glued to the mention before it.
        function separateFromMention(pos, text) {
            if (!root.readOnly && highlighter.needsSpaceAfterMention(pos, text))
                root.insert(pos, " ")
        }

        // Removes [from, to) when that would glue the text after it to a mention, but leaves a
        // space between them: a lone space stays. The caret ends up right after the mention, so
        // the next Backspace removes the mention. Returns false, doing nothing, for any other range.
        function deleteKeepingMentionApart(from, to) {
            if (root.readOnly || !highlighter.removalGluesToMention(from, to))
                return false
            if (root.getText(from, to) !== " ")
                highlighter.replaceText(from, to, " ")
            root.cursorPosition = from
            return true
        }

        function deleteRange(from, to) {
            if (!d.deleteKeepingMentionApart(from, to))
                TextDocumentUtils.deleteRange(root.textDocument, from, to)
        }

        // {from, to} of the text a deletion key is about to remove, or null for any other key.
        function deletionRange(event) {
            const caret = root.cursorPosition
            const startOfWord = event.matches(StandardKey.DeleteStartOfWord)
            const endOfWord = event.matches(StandardKey.DeleteEndOfWord)
            const plain = !(event.modifiers & (Qt.ControlModifier | Qt.AltModifier | Qt.MetaModifier))
            const backspace = plain && event.key === Qt.Key_Backspace
            const del = plain && event.key === Qt.Key_Delete
            if (!startOfWord && !endOfWord && !backspace && !del)
                return null

            if (root.selectionStart !== root.selectionEnd)
                return { from: root.selectionStart, to: root.selectionEnd }
            if (startOfWord || backspace) {
                // Removes only the "> " prefix, see Keys.onPressed.
                if (caret === 0 || highlighter.isQuoteContentStart(caret))
                    return null
                if (startOfWord)
                    return { from: highlighter.deletionTarget(caret, StandardKey.DeleteStartOfWord), to: caret }
                const clusterStart = TextDocumentUtils.previousEmojiClusterStart(root.textDocument, caret)
                if (clusterStart < caret)
                    return { from: clusterStart, to: caret }
                const isPair = /[\uD800-\uDBFF][\uDC00-\uDFFF]/.test(root.getText(caret - 2, caret))
                return { from: caret - (isPair ? 2 : 1), to: caret }
            }
            if (highlighter.isLineEndBeforeQuoteBlock(caret))
                return { from: caret, to: caret + (highlighter.isBlockEmpty(caret) ? 1 : 3) }
            return { from: caret, to: highlighter.deletionTarget(
                        caret, endOfWord ? StandardKey.DeleteEndOfWord : StandardKey.Delete) }
        }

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

        // ── inline links ──
        // URL -> inline link label, as InlineLinkUtils.definition() builds it,
        // for the links resolved now: only these convert.
        property var resolvedDefinitions: ({})
        readonly property bool hasResolvedDefinitions: Object.keys(d.resolvedDefinitions).length > 0
        // Every label resolved since the text was loaded, so an inline link
        // keeps its label when its link is no longer resolved: once it's
        // deleted (the resolver drops its URL), then brought back by undo or
        // paste. loadText() drops the others, so labels don't carry across drafts.
        property var keptDefinitions: ({})
        property var declinedLinks: ({})
        property var loadedLinks: ({})
        // Document range inserted by the last paste, cleared on the next text edit.
        property var lastPaste: null
        // False once the input tears down: a queued convertLinks() can still run
        // then, but no QML function here can be looked up any more.
        property bool alive: true
        Component.onDestruction: d.alive = false

        // Takes root.inlineLinks into resolvedDefinitions and keptDefinitions.
        // An unchanged label keeps its object, and an unchanged set its map,
        // so a resolver update doesn't rebuild and re-measure every inline link.
        function updateDefinitions() {
            const resolved = {}
            let changed = false
            let kept = null
            for (const url of Object.keys(root.inlineLinks ?? {})) {
                const definition = InlineLinkUtils.definition(root.inlineLinks[url])
                if (!definition)
                    continue
                const previous = d.keptDefinitions[url]
                const same = !!previous && JSON.stringify(previous) === JSON.stringify(definition)
                resolved[url] = same ? previous : definition
                if (!same) {
                    kept = kept ?? Object.assign({}, d.keptDefinitions)
                    kept[url] = definition
                }
                changed = changed || d.resolvedDefinitions[url] !== resolved[url]
            }
            changed = changed || Object.keys(resolved).length !== Object.keys(d.resolvedDefinitions).length
            if (kept)
                d.keptDefinitions = kept
            if (changed)
                d.resolvedDefinitions = resolved
        }

        function scheduleLinkConversion() {
            if (root.inlineLinksEnabled && d.hasResolvedDefinitions)
                Qt.callLater(d.convertLinks)
        }

        function onLinksRefreshed() {
            if (root.length === 0) {
                d.declinedLinks = {}
                d.loadedLinks = {}
            }
            d.scheduleLinkConversion()
        }

        function isInPaste(link, paste) {
            return paste && link.start >= paste.start && link.start + link.length <= paste.end
        }

        // URL -> number of its inline links in the input.
        function inlineLinkCounts() {
            const counts = {}
            for (const url of ModelUtils.modelToFlatArray(highlighter.inlineLinksModel, "url"))
                counts[url] = (counts[url] || 0) + 1
            return counts
        }

        // Undoes the last edit that changed the text. It's necessary to undo in
        // a loop in order to skip formatting changes of text blocks, detected as
        // changes not changing the actual text (like indentation of quote blocks).
        // An inline link the undo turned back into its URL is declined, so it
        // stays text.
        function undo() {
            const before = d.inlineLinkCounts()
            let text = ""
            do {
                if (!root.canUndo)
                    break
                text = root.text
                root.undo()
            } while (text === root.text)

            const after = d.inlineLinkCounts()
            const lost = Object.keys(before).filter(url => (after[url] || 0) < before[url])
            if (!lost.length)
                return
            const bare = highlighter.currentLinks().filter(link => d.isBare(link)).map(link => link.text)
            for (const url of lost) {
                if (bare.includes(url))
                    d.declinedLinks[url] = true
            }
        }

        function isBare(link) {
            return root.getText(link.start, link.start + link.length) === link.text
        }

        // A bare link becomes an inline link when it is resolved and wasn't
        // declined, the caret is outside it (or it was pasted or loaded), and
        // no selection overlaps it.
        function shouldConvert(link) {
            if (!d.resolvedDefinitions[link.text] || d.declinedLinks[link.text])
                return false
            const end = link.start + link.length
            const caretInLink = root.cursorPosition >= link.start && root.cursorPosition <= end
            const selectionOverlaps = root.selectionStart !== root.selectionEnd
                    && root.selectionStart < end && root.selectionEnd > link.start
            return (d.loadedLinks[link.text] || d.isInPaste(link, d.lastPaste) || !caretInLink) && !selectionOverlaps
        }

        function convertLinks() {
            if (!d.alive || !root.inlineLinksEnabled || root.readOnly || root.preeditText.length > 0)
                return
            const links = highlighter.currentLinks().filter(d.shouldConvert)
            if (!links.length)
                return

            // The links of a paste that nothing has changed the text after yet
            // become part of that paste, so undo takes the whole paste back.
            // Any other links convert on the next pass, as a step of their own.
            const paste = d.lastPaste
            const pasted = links.filter(link => d.isInPaste(link, paste))
            if (pasted.length) {
                const before = root.length
                highlighter.insertInlineLinks(pasted, root.cursorPosition, true)
                d.lastPaste = {start: paste.start, end: paste.end + root.length - before, text: root.text}
                return
            }

            // One edit, so one undo step brings all of them back.
            highlighter.insertInlineLinks(links, root.cursorPosition)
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

            selected: d.isSelected(position)

            readonly property rect overlayRect: d.objectOverlayRect(position)
            x: overlayRect.x
            y: overlayRect.y
            width: overlayRect.width
            height: overlayRect.height

            name: model.name
            pubKey: model.pubKey

            font.family: root.font.family
            font.pixelSize: root.font.pixelSize
        }
    }

    // Inline links, rendered on top of the embedded objects.
    Repeater {
        model: highlighter.inlineLinksModel

        delegate: ChatTextAreaInlineLinkPill {
            objectName: "chatTextAreaInlineLinkPill"
            readonly property int position: model.position

            url: model.url
            definition: d.keptDefinitions[url] ?? null
            appearance: inlineLinkAppearance
            selected: d.isSelected(position)

            readonly property rect overlayRect: d.objectOverlayRect(position)
            x: overlayRect.x
            y: overlayRect.y
            width: overlayRect.width
            height: overlayRect.height

            font.family: root.font.family
            font.pixelSize: root.font.pixelSize

            // The object reserves the width the whole label needs.
            onFullWidthChanged: highlighter.setInlineLinkWidth(url, fullWidth)
            Component.onCompleted: highlighter.setInlineLinkWidth(url, fullWidth)
            onClicked: root.inlineLinkClicked(url)
            // Expanding removes this pill, so not from inside its own tap.
            onDoubleClicked: {
                const pos = position
                Qt.callLater(() => root.expandInlineLink(pos))
            }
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

        // Put a space between a mention and a letter or a digit typed right after it. Not limited
        // to `inserts`: Alt (macOS) and AltGr (Ctrl+Alt on Windows) type letters too.
        if ((!(event.modifiers & Qt.ControlModifier) || (event.modifiers & Qt.AltModifier))
                && highlighter.needsSpaceAfterMention(root.selectionStart, event.text)) {
            if (root.length - (root.selectionEnd - root.selectionStart) + 2 > root.characterLimit) {
                event.accepted = true
                root.attemptToExceedHardLimit()
                return
            }
            d.separateFromMention(root.selectionStart, event.text)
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

        // A deletion never glues the text after it to a mention.
        const deletion = d.deletionRange(event)
        if (deletion && d.deleteKeepingMentionApart(deletion.from, deletion.to)) {
            event.accepted = true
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
                d.deleteRange(from, to)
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

        // Undo/redo skip formatting-only steps; see d.undo().
        if (event.matches(StandardKey.Undo)) {
            event.accepted = true
            d.undo()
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
