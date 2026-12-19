pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

import StatusQ
import StatusQ.Core
import StatusQ.Core.Theme
import StatusQ.Popups
import StatusQ.Popups.Dialog
import StatusQ.Core.Utils as StatusQUtils
import StatusQ.Controls as StatusQ

import AppLayouts.Chat.adaptors
import AppLayouts.Chat.panels
import mainui
import utils

import shared.controls.chat
import shared.panels
import shared.stores

import QtModelsToolkit

Control {
    id: root
    objectName: "statusChatInput"

    signal stickerSelected(string hashId, string packId, string url)
    signal sendMessageRequested(bool startNewThread, string newThreadName, bool alsoReplyToParentChat)
    signal editRequested()
    signal linkPreviewReloaded(string link)
    signal enableLinkPreview()
    signal enableLinkPreviewForThisMessage()
    signal disableLinkPreview()
    signal dismissLinkPreviewSettings()
    signal dismissLinkPreview(int index)
    signal openPaymentRequestModal(var callback)
    signal removePaymentRequestPreview(int index)
    signal openGifPopupRequest(var params, var cbOnGifSelected, var cbOnClose)
    signal imageClicked(var image)
    signal linkClicked(string link)
    signal editCancelRequested()

    // When false, "@" is plain text: no suggestions, no mention button, no pills.
    property bool mentionsEnabled: true
    property var usersModel
    property bool usersModelIncludeAtEveryone: true

    // Delay between the first mention entry and wiring usersModel into the
    // suggestions adaptor. Sorting a large members model blocks the GUI
    // thread; the delay lets the suggestion box paint its loading skeleton
    // first.
    property int suggestionsModelWireDelay: 100

    property bool closeGifPopupAfterSelection: true
    property bool areTestNetworksEnabled
    property bool paymentRequestFeatureEnabled: false

    property bool isReply: false
    // The text segments of the replied-to message, for the owner to resolve
    // their Status links into replyInlineLinks.
    readonly property alias replySegments: replyPanel.messageSegments
    // URL -> resolved link: the reply preview shows them as inline links.
    property alias replyInlineLinks: replyPanel.inlineLinks

    property bool isImage: false
    property bool isEdit: false
    property bool imageFeaturesEnabled: !isEdit
    property bool stickersButtonVisible: !isEdit
    property bool gifButtonVisible: true
    property bool paymentRequestButtonVisible: !isEdit && !areTestNetworksEnabled && paymentRequestFeatureEnabled
    property int editInputMaxLines: 9

    readonly property int messageLimit: 2000 // actual message limit, we don't allow sending more than that
    readonly property int messageLimitSoft: 200 // we start showing a char counter when this no. of chars left in the message
    readonly property int messageLimitHard: 20000 // still cut-off attempts to paste beyond this limit, for app usability reasons

    property string chatInputPlaceholder: defaultChatInputPlaceholder
    readonly property string defaultChatInputPlaceholder: {
        if (threadsEnabled && isThread && !isEdit) {
            const escapedThreadName = StatusQUtils.StringUtils.escapeHtml(threadName)
            if (toolBar.threadReplyButton.checked)
                return qsTr("Reply in %1, also send to %2").arg(d.inlineThreadIcon + escapedThreadName + "<font color='%1'>".arg(Theme.palette.primaryColor1))
                                                           .arg('#' + StatusQUtils.StringUtils.escapeHtml(chatName) + "</font>")
            return qsTr("Reply in %1").arg(d.inlineThreadIcon + escapedThreadName)
        }
        return qsTr("Type something")
    }

    /* When true the text area grows to fill the height given to the input
       instead of capping at 200px — for hosts that hand the input all the
       space between header and screen bottom (e.g. the share preview). The
       in-chat usage keeps the default (false) and with it the 200px cap. */
    property bool fillAvailableHeight: false

    /* When true the input has a handle on top that expands it to
       `maximumExpandedHeight` or minimizes it to a single line of text,
       whatever the text is. Until the handle is used the input is as tall as
       its text, up to `maximumInputHeight`, which replaces the fixed caps of
       the text area (200px, `editInputMaxLines`).

       The host reserves `restingHeight` for it and anchors it to the bottom of
       that space: what the handle adds above the text's height covers what is
       above the input, which `expansionProgress` dims. */
    property bool expandable: false
    readonly property bool expanded: d.sizeMode === StatusChatInput.SizeMode.Expanded
    readonly property bool minimized: d.sizeMode === StatusChatInput.SizeMode.Minimized

    enum SizeMode {
        Minimized,
        FitText,
        Expanded
    }

    /* The height limit of the whole `expandable` input while it grows with its
       text, with the reply, the previews and the toolbar: half of the window's
       part not covered by the on-screen keyboard, so that the chat behind can
       still be read. Only when the text area would get too small the input
       grows beyond it. */
    property real maximumInputHeight: {
        const windowHeight = root.Window.height
        const coveredHeight = root.Overlay.overlay?.SafeArea.margins.bottom ?? 0
        return Math.max(0, windowHeight - coveredHeight) / 2
    }

    /* How tall the handle expands the input: the space between the input's
       bottom and the top of what it may cover, e.g. the chat's header. Never
       less than `maximumInputHeight`. */
    property real maximumExpandedHeight: root.maximumInputHeight

    // The height the host lays out for the input: the input as tall as its text
    // or less. Above it the expanded input covers the host's content.
    readonly property real restingHeight: root.expandable
                                          ? Math.round(Math.min(d.currentHeight, d.fitTextHeight))
                                          : root.height
    // 0 - as tall as the text or less, 1 - expanded; in between while dragged
    // or animated
    readonly property real expansionProgress: root.expandable ? Math.max(0, d.expansion) : 0

    // How tall the mention and emoji suggestions, shown above the input, may be
    property real maximumSuggestionsHeight: 400

    property alias textInput: messageInputField
    property alias spellCheckEnabled: messageInputField.spellCheckEnabled
    property alias spellCheckLanguages: messageInputField.spellCheckLanguages
    property alias spellCheckDictsDir: messageInputField.spellCheckDictsDir
    property alias spellCheckSkipCapitalizedWords: messageInputField.spellCheckSkipCapitalizedWords

    SpellCheckStore {
        id: spellCheckSettings
    }

    // Background color of the surface the input sits on. Propagated to the text area so the
    // quote-block bar's cell blends with it.
    property alias backgroundColor: messageInputField.backgroundColor

    property var fileUrlsAndSources: []

    // Attachments are prepared (resized/compressed) in the background as soon as they're
    // attached, so that sending doesn't have to (see AttachmentPreparer).
    onFileUrlsAndSourcesChanged: {
        for (const fileUrlOrSource of (root.fileUrlsAndSources || [])) {
            const source = fileUrlOrSource.toString()
            AttachmentPreparer.prepare(source, source.startsWith(Constants.dataImagePrefix)
                                       ? source : UrlUtils.convertUrlToLocalPath(source))
        }
    }

    Connections {
        target: AttachmentPreparer

        function onRejected(source, reason) {
            const urls = (root.fileUrlsAndSources || []).map(x => x.toString())
            if (!urls.includes(source))
                return
            root.showImageArea(urls.filter(url => url !== source))
            imagePreparationValidator.reject(reason)
        }
    }

    property var linkPreviewModel: null
    property var paymentRequestModel: null

    property var formatBalance: null

    property var urlsList: []

    property bool askToEnableLinkPreview: false

    property string chatName    // chat or channel name (if `isThread`, this is the name of the parent chat)

    property bool threadsEnabled // feature flag
    property bool threadsEnabledV2 // feature flag (post 2.40)
    property bool isThread       // is this chat an existing thread inside a different `chatName`?
    property string threadName   // (an existing) thread name
    property alias startNewThread: toolBar.threadButton.checked
    // Every message starts a new thread: the thread toggle is hidden and stays on.
    property bool threadOnly: false
    // A new thread needs a name or message text to be sent.
    property bool requireThreadNameOrText: true
    readonly property alias newThreadName: d.newThreadName
    property string newThreadNamePlaceholder
    property string initialThreadName
    // Draft thread hosts keep the composer intact until async creation succeeds.
    property bool preserveInputOnSend: false

    property bool sendEnabled: true
    // Attachment cap; 0 = no limit (the host splits the send)
    property int maxImages: Constants.maxUploadFiles

    onEnabledChanged: {
        if (enabled)
            return

        clear()
        hideExtendedArea()
        collapse()
    }

    function setText(text) {
        textInput.clear()
        textInput.append(text)
    }

    function clear() {
        textInput.clear()
    }

    // Back to the height of the text, at once. For the host to call when the
    // input gets another content, e.g. after sending or on a chat switch.
    function collapse() {
        d.animateExpansion = false
        d.sizeMode = StatusChatInput.SizeMode.FitText
        d.dragging = false
        d.animateExpansion = true
    }

    onIsEditChanged: root.collapse()
    onExpandableChanged: root.collapse()

    QtObject {
        id: d

        // ---- Expanding and minimizing ----

        property int sizeMode: StatusChatInput.SizeMode.FitText
        property bool dragging: false
        property bool animateExpansion: true
        property real dragStartHeight: 0
        property real dragHeight: 0

        // -1 - minimized, 0 - as tall as the text, 1 - expanded; in between
        // while dragging or animating. Not a height, so all three can move
        // meanwhile, e.g. with the keyboard.
        property real expansion: {
            if (d.dragging)
                return d.expansionAt(d.dragHeight)
            switch (d.sizeMode) {
            case StatusChatInput.SizeMode.Minimized: return -1
            case StatusChatInput.SizeMode.Expanded: return 1
            default: return 0
            }
        }
        Behavior on expansion {
            enabled: d.animateExpansion && !d.dragging
            NumberAnimation {
                duration: ThemeUtils.AnimationDuration.Default
                easing.type: Easing.OutCubic
            }
        }

        // Pixels per second upwards or downwards that make a release a swipe
        readonly property real swipeVelocity: 400

        // With the text area as tall as its text
        readonly property real fullHeight: root.implicitContentHeight + root.topPadding + root.bottomPadding
        readonly property real fullTextHeight: inputScrollView.Layout.preferredHeight
        readonly property real minimumTextHeight: Math.min(d.fullTextHeight,
                                                           inputScrollView.oneLineHeight)
        readonly property real otherRowsHeight: d.fullHeight - d.fullTextHeight

        readonly property real minimumHeight: d.otherRowsHeight + d.minimumTextHeight
        readonly property real heightLimit: Math.max(root.maximumInputHeight,
                                                     d.otherRowsHeight + Math.min(d.fullTextHeight,
                                                                                  inputScrollView.twoLinesHeight))
        readonly property real fitTextHeight: Math.min(d.fullHeight, d.heightLimit)
        readonly property real expandedHeight: Math.max(root.maximumExpandedHeight, d.heightLimit)

        readonly property real expandRange: d.expandedHeight - d.fitTextHeight
        readonly property real minimizeRange: d.fitTextHeight - d.minimumHeight
        readonly property real currentHeight: d.fitTextHeight
                                              + d.expansion * (d.expansion > 0 ? d.expandRange
                                                                               : d.minimizeRange)

        // Less than a line is not worth expanding
        readonly property bool canExpand: d.expandRange >= inputScrollView.lineHeight
        // Depends on the text only, not on the limit: a keyboard that leaves
        // little space for a while must not change the mode.
        readonly property bool canMinimize: d.fullTextHeight > d.minimumTextHeight
        // Once the text fits in a line, the input grows with it again
        onCanMinimizeChanged: {
            if (!d.canMinimize && d.sizeMode === StatusChatInput.SizeMode.Minimized)
                d.sizeMode = StatusChatInput.SizeMode.FitText
        }

        readonly property bool atMaximum: root.expanded || (!root.minimized && !d.canExpand)

        function expansionAt(height) {
            const distance = height - d.fitTextHeight
            const range = distance > 0 ? d.expandRange : d.minimizeRange
            return range > 0 ? Math.max(-1, Math.min(1, distance / range)) : 0
        }

        function toggleExpanded() {
            if (d.atMaximum)
                d.sizeMode = d.canMinimize ? StatusChatInput.SizeMode.Minimized
                                           : StatusChatInput.SizeMode.FitText
            else
                d.sizeMode = d.canExpand ? StatusChatInput.SizeMode.Expanded
                                         : StatusChatInput.SizeMode.FitText
        }

        function startDrag() {
            d.dragStartHeight = d.currentHeight
            d.dragHeight = d.currentHeight
            d.dragging = true
        }

        function drag(offset) {
            if (d.dragging)
                d.dragHeight = d.dragStartHeight + offset
        }

        // A swipe goes to the next height in its direction, a slow release to
        // the closest one. `velocity` is positive upwards.
        function finishDrag(velocity) {
            if (!d.dragging)
                return

            // From the lowest
            const stops = []
            if (d.canMinimize)
                stops.push({ mode: StatusChatInput.SizeMode.Minimized, height: d.minimumHeight })
            stops.push({ mode: StatusChatInput.SizeMode.FitText, height: d.fitTextHeight })
            if (d.canExpand)
                stops.push({ mode: StatusChatInput.SizeMode.Expanded, height: d.expandedHeight })

            const height = d.dragHeight
            let stop
            if (velocity >= d.swipeVelocity)
                stop = stops.find(s => s.height > height) ?? stops[stops.length - 1]
            else if (velocity <= -d.swipeVelocity)
                stop = stops.slice().reverse().find(s => s.height < height) ?? stops[0]
            else
                stop = stops.reduce((closest, s) => Math.abs(s.height - height)
                                     < Math.abs(closest.height - height) ? s : closest)

            d.sizeMode = stop.mode
            d.dragging = false
        }

        // The length the message is sent with, as the send checks it against
        // messageLimit: mentions and inline links go out as their public keys
        // and URLs. Expanded only while the input holds any.
        readonly property int sentLength: {
            const field = messageInputField
            field.text
            return field.mentionsModel.ModelCount.count + field.inlineLinksModel.ModelCount.count > 0
                    ? field.sendableText().length : field.length
        }

        // Whether to send message using Ctrl+Return or just Enter; based on
        // OSK (virtual keyboard presence)
        // Qt.inputMethod.visible is not reliable in some cases, as a workaround android and ios keyboards
        // are checked directly as well.
        readonly property int kbdModifierToSendMessage:
            (SystemUtils.androidKeyboardVisible || SystemUtils.iosKeyboardVisible || Qt.inputMethod.visible)
                ? Qt.ControlModifier : Qt.NoModifier

        property var emojiPopup: null
        property var stickersPopup: null

        // Latched on the first mention entry; the members model stays out of
        // the suggestions adaptor until then so chat switches never pay for
        // sorting it.
        property bool suggestionsModelWired: false

        // ── formatting state driving the toolbar bold/italic/strike/quote/code buttons ──
        // The formatting at the caret (from the parsed AST and from the raw delimiters around it)
        // and across the current selection. The toolbar buttons reflect these and toggle them.
        readonly property var caretNode: messageInputField.nodeAt(messageInputField.cursorPosition)
        readonly property var caretDelim: messageInputField.delimitersAt(messageInputField.cursorPosition)
        readonly property bool hasSelection: messageInputField.selectionStart !== messageInputField.selectionEnd
        readonly property var selDelim: messageInputField.delimitersAtSelection(
                                            messageInputField.selectionStart, messageInputField.selectionEnd)

        // NB: Greek uppercase Xi letter instead of an inline SVG which we can't recolor
        readonly property string inlineThreadIcon: 'Ξ '
        readonly property string newThreadName: toolBar.threadButton.checked ? (threadNameInput.item?.text.trim() || root.newThreadNamePlaceholder || StatusQUtils.StringUtils.plainTextSingleLine(messageInputField.text, Constants.maxThreadNameLength)) : ""
        readonly property bool threadNameMissing: root.requireThreadNameOrText && toolBar.threadButton.checked
                                                  && newThreadName.trim() === ""

        // Code state driving the tri-state code button (none → span → block → none). At the caret it
        // comes from the AST node or the raw delimiter run; across a selection from selDelim.
        readonly property bool hasCodeSpan: hasSelection
                ? selDelim.codeSpan
                : (caretNode.codeSpan || caretDelim.codeSpan)
        readonly property bool hasCodeBlock: hasSelection
                ? selDelim.codeBlock
                : (caretNode.codeBlock || caretDelim.codeBlock)

        // Adds `kind` formatting around the selection (or caret).
        function addFormatting(kind) {
            messageInputField.addFormatting(messageInputField.selectionStart,
                                            messageInputField.selectionEnd, kind)
            messageInputField.forceActiveFocus()
        }

        // Swaps the `fromKind` formatting around the caret for `toKind` (e.g. code span → code block).
        function replaceFormatting(fromKind, toKind) {
            messageInputField.replaceFormatting(messageInputField.cursorPosition, fromKind, toKind)
            messageInputField.forceActiveFocus()
        }

        // Removes the active formatting: across the selection, or — with just a caret — from the AST
        // node (removeFormatting) or the local delimiter run (removeDelimitersAt). `caretKind` is the
        // specific kind to strip at the caret; nodeAt takes precedence over delimitersAt.
        function removeActiveFormatting(selectionKind, byNode, byDelimiters, caretKind) {
            if (hasSelection)
                messageInputField.removeDelimitersAtSelection(messageInputField.selectionStart,
                                                              messageInputField.selectionEnd, selectionKind)
            else if (byNode)
                messageInputField.removeFormatting(messageInputField.cursorPosition, caretKind)
            else if (byDelimiters)
                messageInputField.removeDelimitersAt(messageInputField.cursorPosition, caretKind)
            messageInputField.forceActiveFocus()
        }

        // Replaces the ":filter" shortcode being typed with the selected emoji char + a space.
        // `emoji` is the catalogue's character: rebuilding it from the hexcode would drop
        // U+FE0F and insert an unqualified sequence.
        function insertEmoji(emoji) {
            const cursor = messageInputField.cursorPosition
            const at = cursor - messageInputField.emojiFilter.length - 1 // the ":"
            messageInputField.remove(at, cursor)
            messageInputField.insert(at, emoji + " ")
        }

        function openEmojiPopup() {
            Global.openEmojiPopup({ directParent: toolBar.emojiButton }, popup => {
                popup.relativeY = Qt.binding(() => -popup.height - root.Theme.halfPadding)
                d.emojiPopup = popup
            })
        }

        function openStickersPopup() {
            Global.openStickersPopup({ directParent: toolBar.stickersButton }, popup => {
                popup.relativeY = Qt.binding(() => -popup.height - root.Theme.halfPadding)
                d.stickersPopup = popup
            })
        }

        function getSelectedTextWithFormationChars(messageInputField) {
            const formationChars = ["*", "`", "~", "_"]
            let i = 1
            let text = ""
            while (true) {
                if (messageInputField.selectionStart - i < 0 && messageInputField.selectionEnd + i > messageInputField.length) {
                    break
                }

                text = messageInputField.getText(messageInputField.selectionStart - i, messageInputField.selectionEnd + i)

                if (!formationChars.includes(text.charAt(0)) ||
                        !formationChars.includes(text.charAt(text.length - 1))) {
                    break
                }
                i++
            }
            return text
        }

        function surroundedBy(text: string, surroundings: string) : bool {
            if (text === "")
                return false

            const firstIndex = text.indexOf(surroundings)
            if (firstIndex === -1) {
                return false
            }

            return (text.lastIndexOf(surroundings) > firstIndex)
        }

        function isUploadFilePressed(event) {
            return root.imageFeaturesEnabled && (event.key === Qt.Key_U) &&
                    (event.modifiers & Qt.ControlModifier) && !imageDialog.visible
        }
    }

    Connections {
        target: d.emojiPopup

        function onEmojiSelected(text: string, atCursor: bool, hexcode: string) {
            // commit any potential preedit text first
            InputMethod.commit()

            const pos = atCursor ? messageInputField.cursorPosition : messageInputField.length
            // `text` is the catalogue's character; rebuilding it from the hexcode would drop
            // U+FE0F and insert an unqualified sequence. The trailing space keeps it from
            // fusing with whatever emoji follows it in the document.
            // A keycap emoji starts with a digit.
            const separator = messageInputField.needsSpaceAfterMention(pos, text) ? " " : ""
            messageInputField.insert(pos, separator + text + " ")
            messageInputField.forceActiveFocus()
        }
        function onClosed() {
            d.emojiPopup = null
        }
    }

    Connections {
        target: d.stickersPopup

        function onStickerSelected(hashId: string, packId: string, url: string ) {
            root.stickerSelected(hashId, packId, url)
            if (!root.preserveInputOnSend)
                root.hideExtendedArea()
            messageInputField.forceActiveFocus();
        }
        function onClosed() {
            d.stickersPopup = null
        }
    }

    // Preliminary handling key events of text area. When not accepted events
    // events are forwarded to the text area itself
    Item {
        id: keyEventsFilter

        Keys.onEscapePressed: event => {
            if (suggestionsBox.visible)
                suggestionsBox.shouldHide = true
            else if (root.isReply)
                root.isReply = false
            else if (root.isEdit)
                root.editCancelRequested()
            else
                event.accepted = false
        }

        Keys.onUpPressed: event => {
            if (messageInputField.length === 0)
                root.editRequested()

            event.accepted = false
        }

        Keys.onPressed: event => {
            if (event.modifiers === d.kbdModifierToSendMessage &&
                    (event.key === Qt.Key_Enter || event.key === Qt.Key_Return)) {
                tryFinalizeMessage()
                event.accepted = true
                return
            }

            if (event.key === Qt.Key_Tab) {
                if (checkTextInsert()) {
                    event.accepted = true
                } else if (threadNameInput.visible) {
                    event.accepted = true
                    threadNameInput.item?.forceActiveFocus()
                }
            }

            // ⌘⇧U
            if (d.isUploadFilePressed(event)) {
                event.accepted = true
                imageDialog.open()
                return
            }

            if (event.key !== Qt.Key_Up && event.key !== Qt.Key_Down)
                return

            const popup = emojiSuggestions.visible ? emojiSuggestions : suggestionsBox
            if (!popup.visible)
                return

            // Keep modified arrows available for editing the draft during a mention.
            if (popup === suggestionsBox && (event.modifiers & ~Qt.KeypadModifier))
                return

            event.accepted = true
            if (popup === suggestionsBox && suggestionsBox.loading)
                return

            if (event.key === Qt.Key_Down)
                popup.listView.incrementCurrentIndex()
            else
                popup.listView.decrementCurrentIndex()
        }
    }

    function checkTextInsert() {
        if (emojiSuggestions.visible && emojiSuggestions.emoji !== "") {
            d.insertEmoji(emojiSuggestions.emoji)
            return true
        }
        if (suggestionsBox.visible && !suggestionsBox.loading) {
            suggestionsBox.selectCurrentItem()
            return true
        }

        return false
    }

    /**
        This method does final clean-up and emits sendMessageRequested if message
        is well-formed.
        - if there is active mention suggestion, accepts the suggestion, no send request
        - if message exceeds length limit, triggers tooltip, no send request
        - converts textual emoji representations (like ":)") to actual emojis
        - emits send request
        - hides extended area
      */
    function tryFinalizeMessage() {
        if (!root.sendEnabled || d.threadNameMissing)
            return
        // Convert a trailing ASCII emoticon ("hello :)") that was never completed with a space.
        try {
            messageInputField.convertAsciiEmoji()
        } catch (error) {
            console.warn("Failed to convert ASCII emoji before sending:", error)
        }

        // Count against the wire text (mentions expanded to @0xpubkey), not the pill-placeholder text.
        const messageLength = messageInputField.sendableText().length
        const wasEdit = root.isEdit

        if (checkTextInsert())
            return

        if (messageLength > messageLimit) {
            // pop-up a warning message when trying to send a message over the limit
            lengthLimitTooltip.open()
            return
        }

        root.sendMessageRequested(toolBar.threadButton.checked, d.newThreadName, toolBar.threadReplyButton.checked)
        if (!wasEdit && !root.preserveInputOnSend)
            root.hideExtendedArea()
    }

    // exposed because tests use it
    function getPlainText() {
        return messageInputField.sendableText()
    }

    function getFormattedText(start, end) {
        // TODO(later): rich/formatted-text extraction. ChatTextArea is plain-text markdown, so
        // return the wire text (mentions as @0xpubkey) for now.
        return messageInputField.sendableText()
    }

    function getTextWithPublicKeys() {
        return messageInputField.sendableText()
    }

    function resetImageArea() {
        isImage = false;
        root.fileUrlsAndSources = []
        for (let i=0; i<validators.children.length; i++) {
            const validator = validators.children[i]
            validator.images = []
        }
    }

    function resetReplyArea() {
        isReply = false
    }

    function resetThreadArea() {
        toolBar.threadButton.checked = root.threadOnly
        toolBar.threadReplyButton.checked = false
        threadNameInput.item?.clear()
    }

    function hideExtendedArea() {
        resetImageArea()
        resetReplyArea()
        resetThreadArea()
    }

    function validateImages(imagePaths = []) {
        // needed because root.fileUrlsAndSources is not a normal js array
        const existing = (root.fileUrlsAndSources || []).map(x => x.toString())
        let validImages = Utils.deduplicate(existing.concat(imagePaths))
        for (let i=0; i<validators.children.length; i++) {
            const validator = validators.children[i]
            validator.images = validImages
            validImages = validImages.filter(validImage => validator.validImages.includes(validImage))
        }
        return validImages
    }

    function showImageArea(imagePathsOrData) {
        isImage = imagePathsOrData.length > 0
        root.fileUrlsAndSources = imagePathsOrData
    }

    // Use this to validate and show the images. The concatenation of previous selected images is done automatically
    // Returns true if the images were valid and added
    function validateImagesAndShowImageArea(imagePaths) {
        const validImages = validateImages(imagePaths)
        showImageArea(validImages)
        return isImage
    }

    // `message` is the text as sent, markdown with "@0x…" mentions, which
    // `mentionNames` (pubKey -> display name) names.
    function showReplyArea(userName, senderIcon, senderColor, message, mentionNames, contentType, image, album, albumCount, sticker, paymentRequests) {
        isReply = true

        replyPanel.nameText = userName
        replyPanel.avatarImage = senderIcon
        replyPanel.avatarColor = senderColor
        replyPanel.mentionsMap = mentionNames ?? {}
        replyPanel.messageText = contentType === Constants.messageContentType.stickerType
                ? "" : message

        const imageCount = albumCount || (image ? 1 : 0)
        const paymentRequestCount = paymentRequests ? paymentRequests.ModelCount.count : 0

        const parts = []

        if (sticker)
            parts.push(qsTr("Sticker"))

        if (paymentRequestCount > 1) {
            parts.push(qsTr("Multiple payment requests"))
        } else if (paymentRequestCount === 1) {
            const request = StatusQUtils.ModelUtils.get(paymentRequests, 0)
            const formattedAmount = root.formatBalance ? root.formatBalance(request.amount, request.tokenKey)
                                                       : request.amount
            parts.push(qsTr("Payment request %1 %2").arg(formattedAmount).arg(request.symbol))
        }

        if (imageCount)
            parts.push(qsTr("%n Image(s)", "", imageCount))

        replyPanel.extraContentText = parts.join(", ")

        messageInputField.forceActiveFocus();
    }

    function forceInputActiveFocus() {
        messageInputField.forceActiveFocus();
    }

    DropAreaPanel {
        enabled: root.imageFeaturesEnabled && root.visible && root.enabled
        parent: root.Overlay.overlay
        anchors.fill: parent
        onDroppedOnValidScreen: (drop) => {
            let dropUrls = drop.urls
            if (!drop.hasUrls) {
                console.warn("Trying to drop, list of URLs is empty tho; formats:", drop.formats)
                if (drop.formats.includes("text/x-moz-url"))  { // Chrome uses a non-standard MIME type
                    dropUrls = drop.getDataAsString("text/x-moz-url")
                }
            }

            if (validateImagesAndShowImageArea(dropUrls))
                drop.acceptProposedAction()
            else
                console.warn("Invalid drop with URLs:", dropUrls)
        }
    }

    // This is used by Squish tests to not have to access the file dialog
    function selectImageString(filePath) {
        validateImagesAndShowImageArea([filePath])
        messageInputField.forceActiveFocus();
    }

    // Used by Squish tests to send a sticker without opening the stickers popup / market
    function selectStickerForTest(hashId, packId, url) {
        root.stickerSelected(hashId, packId, url)
    }

    // Used by Squish tests to send a GIF URL without opening the GIF popup
    function selectGifUrlForTest(url) {
        messageInputField.text += "\n" + url
        if (root.isEdit) {
            messageInputField.forceActiveFocus()
            return
        }
        root.sendMessageRequested(toolBar.threadButton.checked, d.newThreadName, toolBar.threadReplyButton.checked)
        root.isReply = false
        messageInputField.forceActiveFocus()
    }

    StatusFileDialog {
        id: imageDialog

        title: qsTr("Please choose an image")
        currentFolder: picturesShortcut
        selectMultiple: true
        usePhotoLibrary: true
        nameFilters: [
            qsTr("Image files (%1)").arg(UrlUtils.validChatImageNameFilters)
        ]
        onAccepted: {
            validateImagesAndShowImageArea(selectedFiles)
            messageInputField.forceActiveFocus()
        }
    }

    StatusEmojiSuggestionPopup {
        id: emojiSuggestions

        width: root.width
        maximumHeight: Math.min(400, root.maximumSuggestionsHeight)

        onClicked: index => {
            InputMethod.commit()

            if (index === undefined) {
                index = emojiSuggestions.listView.currentIndex
            }

            d.insertEmoji(emojiSuggestions.modelList[index].emoji)
        }
    }

    // Mention suggestions: filtered from the chat users model by ChatTextArea's live mentionsFilter
    // ("everyone" is added by the adaptor).
    SuggestionsFilterAdaptor {
        id: mentionsAdaptor
        sourceModel: d.suggestionsModelWired ? root.usersModel : null
        filter: messageInputField.mentionsFilter
        usersModelIncludeAtEveryone: root.usersModelIncludeAtEveryone
    }

    Timer {
        id: suggestionsWireTimer
        interval: root.suggestionsModelWireDelay
        onTriggered: d.suggestionsModelWired = true
    }

    // The input is shared across chats; a chat switch swaps usersModel and
    // must drop the latch or the new members model gets sorted right away.
    // A swap mid-mention (late model delivery, permission re-evaluation) must
    // re-arm the wiring itself: enteringSuggestion won't change again.
    onUsersModelChanged: {
        suggestionsWireTimer.stop()
        d.suggestionsModelWired = false
        if (messageInputField.enteringSuggestion)
            suggestionsWireTimer.restart()
    }

    Connections {
        target: messageInputField
        enabled: !d.suggestionsModelWired

        function onEnteringSuggestionChanged() {
            if (messageInputField.enteringSuggestion)
                suggestionsWireTimer.start()
            else
                suggestionsWireTimer.stop()
        }
    }

    SuggestionBoxPanel {
        id: suggestionsBox
        objectName: "suggestionsBox"

        model: mentionsAdaptor.model
        loading: !d.suggestionsModelWired

        y: -height - root.Theme.smallPadding
        width: root.width
        height: Math.min(400, root.maximumSuggestionsHeight, implicitHeight)
        z: parent.z + 100

        // Visible while loading (skeleton) or with actual matches, never
        // visible-but-empty — that would hijack Enter/Send (checkTextInsert) into
        // committing a non-existent row, inserting an "@undefined" pill instead of
        // sending the text. During loading selectItem() bails on the empty model.
        visible: !shouldHide && messageInputField.enteringSuggestion
                 && (loading || mentionsAdaptor.model.ModelCount.count > 0)

        property bool shouldHide: false

        function selectItem(index: int) {
            InputMethod.commit()

            if (index < 0)
                return

            const item = StatusQUtils.ModelUtils.get(mentionsAdaptor.model, index)
            if (!item || item.pubKey === undefined)
                return

            messageInputField.forceActiveFocus()

            // Replace the "@filter" being typed with a mention pill + a trailing space.
            const cursor = messageInputField.cursorPosition
            const at = cursor - messageInputField.mentionsFilter.length - 1 // the "@"
            messageInputField.remove(at, cursor)
            messageInputField.insertMention(at, "@" + item.preferredDisplayName, item.pubKey)
            messageInputField.insert(messageInputField.cursorPosition, " ")
        }

        function selectCurrentItem() {
            selectItem(listView.currentIndex)
        }

        listView.onCountChanged: {
            Qt.callLater(function () {
                // the input may be destroyed before the deferred call runs
                if (suggestionsBox)
                    suggestionsBox.listView.currentIndex = 0
            })
        }

        onClicked: index => selectItem(index)

        onVisibleChanged: {
            // If the previous selection was made using the mouse, the currentIndex was changed to -1
            // We change it back to 0 so that it can be used to select using the keyboard
            if (visible && listView.currentIndex === -1)
                listView.currentIndex = 0
        }

        Connections {
            target: messageInputField

            function onCursorPositionChanged() {
                suggestionsBox.shouldHide = false
            }
        }
    }

    background: Item {
        // Dims what the expanded input covers, up to where it may reach
        Rectangle {
            objectName: "statusChatInputScrim"
            y: root.height - d.expandedHeight
            width: parent.width
            height: Math.max(0, d.expandedHeight - root.height)
            visible: root.expandable && opacity > 0 && height > 0
            opacity: root.expansionProgress
            color: Theme.palette.backdropColor
        }

        // Opaque when expanded, as the input covers what is above
        Rectangle {
            anchors.fill: parent
            visible: root.isEdit || root.expandable
            color: Theme.palette.background
            radius: root.isEdit ? Theme.radius : 0
            topLeftRadius: Theme.radius
            topRightRadius: Theme.radius
        }

        // Neither do the pointer and the wheel go through to what the input
        // covers, e.g. the messages would scroll with the handle's drag. The
        // handle's gestures take over from it.
        MouseArea {
            anchors.fill: parent
            enabled: root.expandable
            acceptedButtons: Qt.AllButtons
            onWheel: wheel => wheel.accepted = true
        }

        // Only the top edge and its rounded corners show: the sides and the
        // bottom are pushed out of the input. The top stays inside it, so the
        // view above, clipped at the input's top, never reaches past the line.
        Rectangle {
            anchors.fill: parent
            anchors.leftMargin: -border.width * 2
            anchors.rightMargin: -border.width * 2
            anchors.bottomMargin: -border.width * 2
            // The handle needs the edge it belongs to
            visible: !root.isEdit || root.expandable
            border.color: Theme.palette.separator
            border.width: 1
            color: StatusColors.transparent
            topLeftRadius: Theme.radius
            topRightRadius: Theme.radius
        }
    }

    // Less than the content asks for when the text doesn't fit: the text area,
    // the only one filling the height, takes what the other rows leave.
    implicitHeight: {
        if (!root.expandable)
            return Math.max(root.implicitBackgroundHeight + root.topInset + root.bottomInset,
                            d.fullHeight)
        return Math.round(d.currentHeight)
    }

    contentItem: ColumnLayout {
        ColumnLayout {
            Layout.fillWidth: true
            Layout.fillHeight: root.fillAvailableHeight || root.expandable
            spacing: 0

            StatusChatInputHandle {
                id: expandHandle
                objectName: "statusChatInputHandle"

                Layout.fillWidth: true
                visible: root.expandable
                enabled: !messageInputField.readOnly
                expanded: d.atMaximum

                onToggleRequested: d.toggleExpanded()
                onDragStarted: d.startDrag()
                onDragged: offset => d.drag(offset)
                onDragFinished: velocity => d.finishDrag(velocity)
                onDragCanceled: d.dragging = false
            }

            StatusChatInputReplyPanel {
                id: replyPanel

                Layout.fillWidth: true

                padding: Theme.padding
                topPadding: root.expandable ? 0 : Theme.padding
                bottomPadding: 0

                visible: root.isReply

                onCloseClicked: root.isReply = false
            }

            StatusQ.StatusToolTip {
                id: lengthLimitTooltip
                text: messageInputField.length >= root.messageLimitHard ? qsTr("Please reduce the message length")
                      : qsTr("Maximum message character count is %1").arg(root.messageLimit)
                orientation: StatusQ.StatusToolTip.Orientation.Top
                timeout: 3000 // show for 3 seconds
            }

            ColumnLayout {
                id: validators
                z: 1

                Layout.fillHeight: false

                StatusChatImageExtensionValidator {
                    id: imageExtValidator
                    Layout.alignment: Qt.AlignHCenter
                }
                StatusChatImageSizeValidator {
                    id: imageSizeValidator
                    Layout.alignment: Qt.AlignHCenter
                }
                StatusChatImagePreparationValidator {
                    id: imagePreparationValidator
                    objectName: "imagePreparationValidator"
                    Layout.alignment: Qt.AlignHCenter
                }
                StatusChatImageQtyValidator {
                    id: imageQtyValidator
                    objectName: "imageQtyValidator"
                    Layout.alignment: Qt.AlignHCenter
                    maxImages: root.maxImages
                }

                Timer {
                    interval: 3000
                    repeat: true
                    running: !imageQtyValidator.isValid || !imageSizeValidator.isValid || !imageExtValidator.isValid
                    onTriggered: validateImages(root.fileUrlsAndSources)
                }
            }

            ColumnLayout {
                id: inputLayout

                Layout.fillHeight: root.fillAvailableHeight || root.expandable

                RowLayout {
                    id: editModeTag
                    objectName: "statusChatInputEditModeTag"

                    Layout.fillWidth: true
                    Layout.fillHeight: false
                    Layout.leftMargin: Theme.padding
                    Layout.rightMargin: Theme.padding
                    Layout.topMargin: root.expandable ? 0 : Theme.halfPadding

                    spacing: Theme.halfPadding
                    visible: root.isEdit

                    StatusIcon {
                        Layout.preferredWidth: 16
                        Layout.preferredHeight: 16
                        icon: "edit_pencil"
                        color: Theme.palette.directColor5
                    }

                    StatusBaseText {
                        text: qsTr("Edit")
                        color: Theme.palette.textColor
                        font.pixelSize: Theme.tertiaryTextFontSize
                    }

                    Item {
                        Layout.fillWidth: true
                    }

                    StatusQ.StatusFlatRoundButton {
                        objectName: "statusChatInputEditCloseButton"
                        Layout.preferredWidth: 24
                        Layout.preferredHeight: 24
                        icon.name: "close"
                        icon.width: 18
                        icon.height: 18
                        type: StatusQ.StatusFlatRoundButton.Type.Primary
                        onClicked: root.editCancelRequested()
                    }
                }

                ChatInputLinksPreviewArea {
                    id: linkPreviewArea

                    Layout.fillWidth: true
                    visible: hasContent
                    horizontalPadding: 12
                    topPadding: 12
                    imagePreviewArray: root.fileUrlsAndSources
                    linkPreviewModel: root.linkPreviewModel
                    paymentRequestModel: root.paymentRequestModel
                    formatBalance: root.formatBalance
                    showLinkPreviewSettings: root.askToEnableLinkPreview
                    onImageRemoved: (index) => {
                        // Spread into a new array so assigning back triggers the property change notification
                        let urls = [...root.fileUrlsAndSources]
                        if (index < urls.length) {
                            // its prepared file isn't needed anymore
                            AttachmentPreparer.forget(urls[index].toString())
                            urls.splice(index, 1)
                        }
                        root.fileUrlsAndSources = urls
                        validateImages(root.fileUrlsAndSources)
                    }
                    onImageClicked: (image) => root.imageClicked(image)
                    onLinkReload: (link) => root.linkPreviewReloaded(link)
                    onLinkClicked: (link) => root.linkClicked(link)
                    onEnableLinkPreview: () => root.enableLinkPreview()
                    onEnableLinkPreviewForThisMessage: () => root.enableLinkPreviewForThisMessage()
                    onDisableLinkPreview: () => root.disableLinkPreview()
                    onDismissLinkPreviewSettings: () => root.dismissLinkPreviewSettings()
                    onDismissLinkPreview: (index) => root.dismissLinkPreview(index)
                    onRemovePaymentRequestPreview: (index) => root.removePaymentRequestPreview(index)
                }

                Loader {
                    id: threadNameInput
                    Layout.fillWidth: true
                    objectName: "threadNameInput"
                    active: (toolBar.threadButton.visible || root.threadOnly) && toolBar.threadButton.checked
                    visible: active

                    sourceComponent: StatusQ.StatusTextField {
                        readonly property int spacing: Theme.smallPadding
                        leftPadding: messageInputField.leftPadding + threadNameIcon.width + spacing
                        rightPadding: messageInputField.rightPadding + threadNameClearButton.width + spacing

                        background: null
                        font.pixelSize: Theme.secondaryTextFontSize

                        // 50 (Constants.maxThreadNameLength) characters of the text message or default placeholder
                        placeholderText: root.newThreadNamePlaceholder || (messageInputField.length > 0 ? StatusQUtils.StringUtils.plainTextSingleLine(messageInputField.text, Constants.maxThreadNameLength)
                                                                      : qsTr("Add a thread name (optional)"))
                        maximumLength: 100
                        text: root.initialThreadName
                        readOnly: messageInputField.readOnly

                        onAccepted: if (toolBar.sendButton.enabled) root.tryFinalizeMessage()

                        StatusIcon {
                            id: threadNameIcon
                            icon: "thread"
                            width: 16
                            height: 16
                            color: Theme.palette.baseColor1
                            anchors.left: parent.left
                            anchors.leftMargin: messageInputField.leftPadding
                            anchors.verticalCenter: parent.verticalCenter
                        }

                        StatusQ.StatusClearButton {
                            id: threadNameClearButton
                            enabled: !messageInputField.readOnly
                            width: 16
                            height: 16
                            visible: parent.length > 0
                            anchors.right: parent.right
                            anchors.rightMargin: messageInputField.rightPadding
                            anchors.verticalCenter: parent.verticalCenter
                            onClicked: parent.clear()
                        }

                        Rectangle {
                            anchors.bottom: parent.bottom
                            anchors.left: parent.left
                            anchors.leftMargin: messageInputField.leftPadding
                            anchors.rightMargin: messageInputField.rightPadding
                            anchors.right: parent.right
                            height: 1
                            color: Theme.palette.separator
                        }
                    }
                }

                StatusScrollView {
                    id: inputScrollView

                    readonly property real editMaxHeight:
                        Math.ceil(messageInputField.font.pixelSize * 1.4 * root.editInputMaxLines
                                  + messageInputField.topPadding
                                  + messageInputField.bottomPadding)

                    readonly property real lineHeight: messageInputField.cursorRectangle.height
                    readonly property real oneLineHeight: Math.ceil(lineHeight
                                                                    + flickable.topMargin
                                                                    + flickable.bottomMargin)
                    readonly property real twoLinesHeight: Math.ceil(oneLineHeight + lineHeight)

                    // Nothing but the handle above the text: it takes a part
                    // of the text's margin instead of pushing the text down.
                    readonly property bool belowHandle: root.expandable && !root.isEdit
                                                        && !root.isReply && !linkPreviewArea.visible

                    // A caret that was visible stays visible when the area
                    // shrinks. The height of the flickable, as the scroll
                    // position is computed for it and it is updated last.
                    Connections {
                        id: caretKeeper

                        property real previousHeight: 0

                        target: inputScrollView.flickable
                        enabled: root.expandable

                        function onHeightChanged() {
                            const flickable = inputScrollView.flickable
                            const caret = messageInputField.cursorRectangle
                            const wasVisible = caret.y + caret.height > flickable.contentY
                                             && caret.y < flickable.contentY + caretKeeper.previousHeight
                            caretKeeper.previousHeight = flickable.height
                            if (wasVisible)
                                messageInputField.ensureCaretVisible()
                        }
                    }

                    Layout.preferredHeight: messageInputField.implicitHeight
                                            + flickable.topMargin
                                            + flickable.bottomMargin
                    Layout.fillWidth: true
                    Layout.fillHeight: root.fillAvailableHeight || root.expandable
                    Layout.minimumHeight: root.expandable ? d.minimumTextHeight : 0
                    Layout.maximumHeight: {
                        if (root.expandable)
                            return Number.POSITIVE_INFINITY
                        if (root.isEdit)
                            return editMaxHeight
                        if (root.fillAvailableHeight)
                            return Number.POSITIVE_INFINITY
                        return 200
                    }

                    ScrollBar.horizontal.policy: ScrollBar.AlwaysOff
                    ScrollBar.vertical.implicitWidth: Theme.halfPadding

                    padding: 0
                    contentWidth: availableWidth

                    flickable.topMargin: threadNameInput.visible ? 0
                                                                 : messageInputField.effectiveTextMargin
                                                                   - (belowHandle ? expandHandle.height : 0)
                    flickable.bottomMargin: messageInputField.effectiveTextMargin - Theme.padding

                    ChatTextArea {
                        id: messageInputField
                        objectName: "messageInputField"

                        mentionsEnabled: root.mentionsEnabled
                        Keys.forwardTo: [keyEventsFilter]

                        readonly property int basePadding: Theme.padding + 12
                        readonly property int effectiveTextMargin: root.isEdit ? Theme.padding : basePadding
                        readonly property int extraHorizontalPadding: 12 // for the nav bar handle / scrollbar

                        characterLimit: root.messageLimitHard
                        asciiEmojiConversion: true
                        spellCheckEnabled: spellCheckSettings.enabled
                        spellCheckDictsDir: spellCheckSettings.spellCheckDictsDir
                        spellCheckLanguages: spellCheckSettings.activeLanguages
                        spellCheckSkipCapitalizedWords: spellCheckSettings.skipCapitalizedWords

                        // Paddings are used only for left/right sides because
                        // when used nn top/bottom they cause artificial cut-off
                        // lines when scrolling. Also textMargin cannot be used
                        // for that because it breaks cursor position/geometry
                        // and undo stack in some cases.
                        padding: 0
                        leftPadding: Theme.halfPadding + extraHorizontalPadding
                        rightPadding: Theme.halfPadding + extraHorizontalPadding
                        topPadding: 0
                        bottomPadding: 0

                        onCursorPositionChanged: ensureCaretVisible()

                        function ensureCaretVisible() {
                            const topMargin = inputScrollView.flickable.topMargin
                            const bottomMargin = inputScrollView.flickable.bottomMargin

                            const cursorRect = cursorRectangle

                            const extendedY = cursorRect.y - topMargin
                            const extendedHeight = cursorRect.height +
                                                 topMargin + bottomMargin

                            const extendecCursorRect = Qt.rect(
                                                         cursorRect.x,
                                                         extendedY,
                                                         cursorRect.width,
                                                         extendedHeight)
                            inputScrollView.ensureVisible(extendecCursorRect)
                        }

                        placeholderText: root.chatInputPlaceholder
                        placeholderTextFormat: Text.StyledText
                        placeholderWrapMode: Text.NoWrap

                        // Emoji shortcode suggestions: ChatTextArea exposes enteringEmoji/emojiFilter
                        // (>= 2 chars); feed the emoji suggestion popup off it.
                        onEmojiFilterChanged: {
                            // Only open when there are actual matches; otherwise the popup would be
                            // visible-but-empty and hijack Enter (checkTextInsert) into deleting the
                            // typed ":shortcode" instead of sending it.
                            const emojis = enteringEmoji ? StatusQUtils.Emoji.getSuggestions(emojiFilter) : []
                            if (emojis.length > 0)
                                emojiSuggestions.openPopup(emojis, emojiFilter)
                            else
                                emojiSuggestions.close()
                        }

                        // Pasting an image (Ctrl+V or the context menu) adds it to the image
                        // area instead of inserting text, when image features are enabled.
                        onPasteImageRequested: {
                            if (root.imageFeaturesEnabled)
                                root.validateImagesAndShowImageArea([ClipboardUtils.imageBase64])
                        }

                        Shortcut {
                            enabled: messageInputField.activeFocus
                            sequences: ["Ctrl+Meta+Space", "Ctrl+E"]
                            onActivated: toolBar.emojiButton.click()
                        }

                        // Formatting shortcuts: click the toolbar button so the action stays
                        // identical (IME commit + the same add/remove toggle) with no duplicated logic.
                        Shortcut {
                            enabled: messageInputField.activeFocus
                            sequence: StandardKey.Bold
                            onActivated: toolBar.boldButton.click()
                        }
                        Shortcut {
                            enabled: messageInputField.activeFocus
                            sequence: StandardKey.Italic
                            onActivated: toolBar.italicButton.click()
                        }
                        Shortcut {
                            enabled: messageInputField.activeFocus
                            sequences: ["Ctrl+Shift+S"]
                            onActivated: toolBar.strikeThroughButton.click()
                        }

                        StatusChatInputSelectionMarker {
                            anchors.fill: parent
                            clip: true

                            selectionStartRect: {
                                messageInputField.text
                                messageInputField.font
                                messageInputField.positionToRectangle(
                                            messageInputField.selectionStart)
                            }
                            selectionEndRect: {
                                messageInputField.text
                                messageInputField.font
                                messageInputField.positionToRectangle(
                                            messageInputField.selectionEnd)
                            }
                        }

                        // Lazily instantiate context menu
                        onActiveFocusChanged: {
                            if (activeFocus && !StatusQUtils.Utils.isMobile)
                                contextMenuLoader.active = true
                        }
                    }
                }

                StatusBaseText {
                    objectName: "threadReplyToChannelInfo"
                    Layout.fillWidth: true
                    Layout.leftMargin: messageInputField.leftPadding
                    text: "#  " + qsTr("Also send to %1").arg('#' + root.chatName)
                    color: Theme.palette.primaryColor1
                    font.pixelSize: Theme.tertiaryTextFontSize
                    visible: root.threadsEnabled && root.isThread && !root.isEdit && toolBar.threadReplyButton.checked && messageInputField.length !== 0
                    elide: Text.ElideRight
                }
            }
        }

        StatusChatInputToolBar {
            id: toolBar
            enabled: !messageInputField.readOnly
            objectName: "statusChatInputToolBar"

            padding: Theme.smallPadding

            Theme.padding: Theme.defaultPadding
            Theme.fontSizeOffset: ThemeUtils.fontSizeOffsetM

            styleButtonVisible: true
            editActionsVisible: false

            // On iOS, backspace temporarily creates a selection (selectionStart != selectionEnd)
            // around the character being removed. The binding is configured as delayed to avoid
            // briefly setting showFormatting=true and therefore unnecessarily triggering the
            // animation within the toolbar.
            Binding on showFormatting {
                delayed: true
                value: messageInputField.selectionStart !== messageInputField.selectionEnd
            }

            cameraButton.visible: false

            sendButtonVisible: true
            imageButton.visible: root.imageFeaturesEnabled
            imageButton.checked: imageDialog.visible
            imageButton.onClicked: {
                imageDialog.open()
            }

            sendButton.enabled: root.sendEnabled && !d.threadNameMissing
                               && (messageInputField.length > 0 || messageInputField.preeditText
                                   || root.fileUrlsAndSources.length > 0
                                   || (!!root.paymentRequestModel && root.paymentRequestModel.ModelCount.count > 0))

            sendButton.limitText: d.sentLength >= root.messageLimit - root.messageLimitSoft
                                  ? (root.messageLimit - d.sentLength).toString()
                                  : ""
            sendButton.iconName: root.isEdit ? "checkmark" : "arrow-up"
            sendButton.tooltipText: root.isEdit ? qsTr("Confirm") : root.isReply ? qsTr("Reply") : qsTr("Send")

            sendButton.onClicked: {
                InputMethod.commit()
                root.tryFinalizeMessage()
            }

            tokenButton.visible: root.paymentRequestButtonVisible
            tokenButton.onClicked: {
                root.openPaymentRequestModal(popup => {
                    if (!popup) {
                        tokenButton.checked = false
                        return
                    }
                    popup.closed.connect(() => {
                        tokenButton.checked = false
                    })
                })
            }

            Layout.fillWidth: true

            function onFormattingCommon() {
                InputMethod.commit()
                InputMethod.show()
            }

            // Formatting toolbar (bold/italic/strike/quote/code). Each button reflects the formatting
            // at the caret / across the selection (via `d`) and toggles it on click. The ChatIcon is
            // checkable by default, which would break the `checked` binding on click, so it is turned
            // off and `checked` is driven from the query instead.
            boldButton.checkable: false
            boldButton.checked: d.hasSelection ? d.selDelim.bold
                                               : (d.caretNode.bold || d.caretDelim.bold)
            boldButton.onClicked: {
                onFormattingCommon()

                if (boldButton.checked)
                    d.removeActiveFormatting("bold", d.caretNode.bold, d.caretDelim.bold, "bold")
                else
                    d.addFormatting("bold")
            }

            italicButton.checkable: false
            italicButton.checked: d.hasSelection ? d.selDelim.italic
                                                 : (d.caretNode.italic || d.caretDelim.italic)
            italicButton.onClicked: {
                onFormattingCommon()

                if (italicButton.checked)
                    d.removeActiveFormatting("italic", d.caretNode.italic, d.caretDelim.italic, "italic")
                else
                    d.addFormatting("italic")
            }

            strikeThroughButton.checkable: false
            strikeThroughButton.checked: d.hasSelection ? d.selDelim.strikethrough
                                                        : (d.caretNode.strikethrough || d.caretDelim.strikethrough)
            strikeThroughButton.onClicked: {
                onFormattingCommon()

                if (strikeThroughButton.checked)
                    d.removeActiveFormatting("strikethrough", d.caretNode.strikethrough,
                                             d.caretDelim.strikethrough, "strikethrough")
                else
                    d.addFormatting("strikethrough")
            }

            quoteButton.checkable: false
            quoteButton.checked: d.hasSelection ? d.selDelim.quote : d.caretNode.quote
            quoteButton.onClicked: {
                onFormattingCommon()

                if (quoteButton.checked)
                    d.removeActiveFormatting("quote", d.caretNode.quote, false, "quote")
                else
                    d.addFormatting("quote")
            }

            // Tri-state code button: an empty caret/selection inserts a code span; a code span is
            // upgraded to a code block; a code block is removed.
            codeButton.checkable: false
            codeButton.checked: d.hasCodeSpan || d.hasCodeBlock
            codeButton.onClicked: {
                onFormattingCommon()

                if (d.hasCodeBlock)
                    d.removeActiveFormatting("codeBlock", d.caretNode.codeBlock,
                                             d.caretDelim.codeBlock, "codeBlock")
                else if (d.hasCodeSpan)
                    d.replaceFormatting("codeSpan", "codeBlock")
                else
                    d.addFormatting("codeSpan")
            }

            stickersButton.checked: !!d.stickersPopup
            stickersButton.visible: root.stickersButtonVisible
            stickersButton.onClicked: {
                if (d.stickersPopup)
                    d.stickersPopup.close()
                else
                    d.openStickersPopup()
            }

            gifButton.checked: false
            gifButton.visible: root.gifButtonVisible
            gifButton.onClicked: {
                gifButton.checked = true

                const properties = {
                    popupParent: toolBar.gifButton,
                    closeAfterSelection: root.closeGifPopupAfterSelection,
                    relativeX: 0
                }

                const onGifSelectedCb = url => {
                    messageInputField.text += "\n" + url
                    if (root.isEdit) {
                        messageInputField.forceActiveFocus()
                        return
                    }

                    root.sendMessageRequested(toolBar.threadButton.checked, d.newThreadName, toolBar.threadReplyButton.checked)
                    root.isReply = false
                    messageInputField.forceActiveFocus()
                }

                const onCloseCb = () => {
                    gifButton.checked = false
                }

                root.openGifPopupRequest(properties, onGifSelectedCb, onCloseCb)
            }

            emojiButton.checked: !!d.emojiPopup
            emojiButton.onClicked: {
                if (d.emojiPopup)
                    d.emojiPopup.close()
                else
                    d.openEmojiPopup()
            }

            mentionButton.visible: root.mentionsEnabled
            mentionButton.checkable: false
            mentionButton.checked: !suggestionsBox.shouldHide && messageInputField.enteringSuggestion

            mentionButton.onClicked: {
                if (!StatusQUtils.Utils.isMobile)
                    messageInputField.forceActiveFocus()

                if (mentionButton.checked) {
                    // A mention is in progress and its suggestions are shown → dismiss them.
                    suggestionsBox.shouldHide = true
                } else {
                    suggestionsBox.shouldHide = false

                    if (!messageInputField.enteringSuggestion)
                        messageInputField.insert(messageInputField.cursorPosition, "@")
                }
            }

            threadButton {
                visible: root.threadsEnabled && !root.isThread && !root.isEdit && !root.threadOnly
                onVisibleChanged: if (!root.threadsEnabled || root.isThread || root.isEdit) toolBar.threadButton.checked = false
                onToggled: toolBar.threadButton.checked && messageInputField.length > 0 ? threadNameInput.item?.forceActiveFocus() : messageInputField.forceActiveFocus()
            }

            threadReplyButton {
                visible: root.threadsEnabledV2 && root.isThread && !root.isEdit
                onVisibleChanged: if (!root.threadsEnabledV2 || !root.isThread || root.isEdit) toolBar.threadReplyButton.checked = false
                tooltipText: qsTr("Also send to %1").arg('#' + root.chatName)
            }
        }
    }

    MouseArea {
        parent: inputScrollView.flickable
        anchors.fill: parent
        enabled: !messageInputField.activeFocus
        cursorShape: undefined
        onPressed: event => {
            event.accepted = false
            messageInputField.forceActiveFocus()
        }
    }

    Loader {
        id: contextMenuLoader
        active: false

        // Edit context menu (Cut/Copy/Paste/Select All), driving the
        // same public methods the Ctrl+C/X/V shortcuts use so the
        // two stay consistent.
        sourceComponent: StatusTextEditMenu {
            objectName: "chatInputEditMenu"
            spellingTarget: !messageInputField.readOnly && messageInputField.spellChecker.suggestionStart >= 0
            spellingPending: messageInputField.spellChecker.suggestionsPending
            spellingSuggestions: spellingTarget ? messageInputField.spellChecker.suggestions : []
            onSpellingSuggestionRequested: replacement => messageInputField.replaceSpellingSuggestion(replacement)
            canCut: !messageInputField.readOnly && !messageInputField.noSelection
            canCopy: !messageInputField.noSelection
            // Never probe the clipboard on iOS: any read triggers the
            // "Allow Paste?" prompt. Keep Paste enabled and let the actual
            // paste be the only, user-initiated, read.
            canPaste: !messageInputField.readOnly
                      && (StatusQUtils.Utils.isIOS || ClipboardUtils.hasText
                          || (root.imageFeaturesEnabled && ClipboardUtils.hasImage))
            canSelectAll: messageInputField.length > 0

            onCutRequested: messageInputField.cutSelection()
            onCopyRequested: messageInputField.copySelection()
            onPasteRequested: messageInputField.pasteText()
            onSelectAllRequested: messageInputField.selectAll()

            onClosed: messageInputField.spellChecker.clearSuggestions()
        }
    }

    ContextMenuEventFilter {
        target: !StatusQUtils.Utils.isMobile ? messageInputField : null
        onRequested: (position, keyboard) => {
            contextMenuLoader.active = true
            if (contextMenuLoader.status !== Loader.Ready)
                return
            const rect = messageInputField.cursorRectangle
            const point = keyboard ? Qt.point(rect.x, rect.y + rect.height) : position
            let character = keyboard ? messageInputField.cursorPosition
                                     : messageInputField.positionAt(point.x, point.y)
            if (character > 0 && Object.keys(messageInputField.spellChecker.issueAt(character)).length === 0) {
                if (keyboard) {
                    character--
                } else {
                    // positionAt returns the nearest caret, not the character under the pointer.
                    const before = messageInputField.positionToRectangle(character - 1)
                    const after = messageInputField.positionToRectangle(character)
                    if (before.y === after.y
                            && point.y >= before.y && point.y < before.y + before.height
                            && point.x >= Math.min(before.x, after.x)
                            && point.x < Math.max(before.x, after.x))
                        character--
                }
            }
            if (!messageInputField.readOnly)
                messageInputField.spellChecker.requestSuggestions(character)
            contextMenuLoader.item.popup(messageInputField, point)
        }
    }
}
