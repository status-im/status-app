import QtQuick
import QtQuick.Controls
import QtTest
import StatusQ

import StatusQ.Core.Utils as SQUtils

import shared.status
import utils
import Storybook.Testing

Item {
    id: root
    width: 800
    height: 400
    TextDocumentTester { id: documentTester }

    Component {
        id: gifPickerComponent

        Popup {
            objectName: "testGifPicker"
            modal: false

            required property var gifSelectedCallback
            required property var closeCallback

            width: 120
            height: 60

            Button {
                objectName: "testGifPickerSelectButton"
                anchors.centerIn: parent
                text: "GIF"
                onClicked: {
                    gifSelectedCallback("https://example.com/test.gif")
                    close()
                }
            }

            onClosed: {
                if (closeCallback)
                    closeCallback()
            }
        }
    }

    Component {
        id: editModeComponent
        Item {
            id: editModeWrapper
            width: 700
            height: 400

            Connections {
                target: Global

                function onOpenEmojiPopupRequested(params, cb) {
                    const popup = emojiPopupStubComponent.createObject(editModeWrapper, params)
                    popup.open()
                    cb(popup)
                }

                function onOpenStickersPopupRequested(params, cb) {
                    const popup = stickersPopupStubComponent.createObject(editModeWrapper, params)
                    popup.open()
                    cb(popup)
                }
            }

            Component {
                id: stickersPopupStubComponent

                Popup {
                    objectName: "stickersPopupStub"
                    modal: false
                    closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutsideParent
                    width: 80
                    height: 60

                    property Item directParent
                    property real relativeY

                    signal stickerSelected(string hashId, string packId, string url)

                    onClosed: destroy()
                }
            }

            Component {
                id: emojiPopupStubComponent

                Popup {
                    id: emojiPopupStub
                    objectName: "emojiPopupStub"
                    modal: false
                    width: 80
                    height: 60

                    property Item directParent
                    property real relativeY

                    signal emojiSelected(string emoji, bool atCursor, string hexcode)

                    Button {
                        objectName: "emojiPopupSelectButton"
                        anchors.centerIn: parent
                        text: "😀"
                        onClicked: {
                            emojiPopupStub.emojiSelected("😀", true, "1f600")
                            emojiPopupStub.close()
                        }
                    }

                    onClosed: destroy()
                }
            }

            StatusChatInput {
                id: editModeInput
                objectName: "editModeInput"

                width: parent.width
                usersModel: ListModel {}
                imageFeaturesEnabled: false
                stickersButtonVisible: false
                paymentRequestButtonVisible: false

                onOpenGifPopupRequest: (params, cbOnGifSelected, cbOnClose) => {
                    const picker = gifPickerComponent.createObject(parent, {
                        gifSelectedCallback: cbOnGifSelected,
                        closeCallback: cbOnClose
                    })
                    picker.open()
                }
            }
        }
    }

    SignalSpy {
        id: signalSpy

        function setup(target, signalName) {
            clear()
            signalSpy.target = target
            signalSpy.signalName = signalName
        }
    }

    Component {
        id: contactsModelComponent
        ListModel {}
    }

    Component {
        id: imageInputComponent

        StatusChatInput {
            width: 700
            usersModel: ListModel {}
        }
    }

    TestCase {
        name: "StatusChatInput"
        when: windowShown

        property Item wrapperUnderTest: null
        property StatusChatInput controlUnderTest: null

        function init() {
            LanguageService.spellCheckEnabled = true
            LanguageService.spellCheckSkipCapitalizedWords = true
            LanguageService.toggleSpellcheckLanguage("cs_CZ", false)
            wrapperUnderTest = createTemporaryObject(editModeComponent, root)
            controlUnderTest = findChild(wrapperUnderTest, "editModeInput")
            verify(!!controlUnderTest)
            waitForRendering(controlUnderTest)
        }

        function cleanup() {
            LanguageService.spellCheckEnabled = true
            LanguageService.spellCheckSkipCapitalizedWords = true
            LanguageService.toggleSpellcheckLanguage("cs_CZ", false)
            signalSpy.target = null
            signalSpy.clear()
            if (wrapperUnderTest)
                wrapperUnderTest.destroy()
            wrapperUnderTest = null
            controlUnderTest = null
        }

        function getToolBar() {
            return findChild(controlUnderTest, "statusChatInputToolBar")
        }

        function getInputText() {
            const input = controlUnderTest.textInput
            return input.getText(0, input.length)
        }

        function openSpellingMenu(text, position) {
            const input = controlUnderTest.textInput
            input.forceActiveFocus()
            input.text = text
            input.cursorPosition = input.length
            tryVerify(() => input.spellChecker.issues.length > 0)
            verify(waitForRendering(input))
            const rect = input.positionToRectangle(position)
            documentTester.requestContextMenu(input, Qt.point(rect.x + 1, rect.y + rect.height / 2))
            const menu = findChild(controlUnderTest, "chatInputEditMenu")
            verify(menu)
            tryCompare(menu, "opened", true)
            tryCompare(input.spellChecker, "suggestionsPending", false)
            // Suggestions are inserted asynchronously after the menu opens; wait for the
            // menu's ColumnLayout to lay them out so newly added items aren't stacked at y = 0.
            tryVerify(() => {
                let prevBottom = -1
                for (let i = 0; i < menu.count; ++i) {
                    const item = menu.itemAt(i)
                    if (!item || !item.visible)
                        continue
                    if (item.width <= 0 || item.height <= 0 || item.y < prevBottom)
                        return false
                    prevBottom = item.y + item.height
                }
                return prevBottom > 0
            })
            return menu
        }

        function test_spellingMenu_replacesWordUnderPointer() {
            const input = controlUnderTest.textInput
            const menu = openSpellingMenu("hello wrld friend ", 8)
            compare(input.spellChecker.suggestionStart, 6)
            verify(menu.spellingSuggestions.indexOf("world") >= 0)
            const index = menu.spellingSuggestions.indexOf("world")
            const item = menu.itemAt(index)
            verify(item)
            mouseClick(item)
            compare(getInputText(), "hello world friend ")
            tryCompare(menu, "visible", false)
            compare(input.cursorPosition, 19)
            input.undo()
            compare(getInputText(), "hello wrld friend ")
        }

        function test_spellingMenu_lastCharacter_data() {
            return [
                {tag: "left quarter", position: 9, fraction: 0.25, expectedStart: 6},
                {tag: "right quarter", position: 9, fraction: 0.75, expectedStart: 6},
                {tag: "following space", position: 10, fraction: 0.25, expectedStart: -1},
                {tag: "following word", position: 11, fraction: 0.25, expectedStart: -1},
                {tag: "end of text", text: "hello wrld", position: 9, fraction: 0.75, expectedStart: 6},
                {tag: "past end of text", text: "hello wrld", position: 9, fraction: 1.75, expectedStart: -1}
            ]
        }

        function test_spellingMenu_lastCharacter(data) {
            const input = controlUnderTest.textInput
            input.forceActiveFocus()
            input.text = data.text || "hello wrld friend "
            input.cursorPosition = input.length
            tryVerify(() => input.spellChecker.issues.length === 1)
            verify(waitForRendering(input))
            const start = input.positionToRectangle(data.position)
            const end = input.positionToRectangle(data.position + 1)
            const point = Qt.point(start.x + data.fraction * (end.x - start.x),
                                   start.y + start.height / 2)
            documentTester.requestContextMenu(input, point)
            const menu = findChild(controlUnderTest, "chatInputEditMenu")
            verify(menu)
            tryCompare(menu, "opened", true)
            tryCompare(input.spellChecker, "suggestionsPending", false)
            compare(input.spellChecker.suggestionStart, data.expectedStart)
            if (data.expectedStart >= 0)
                verify(menu.spellingSuggestions.includes("world"))
            else
                compare(menu.spellingSuggestions.length, 0)
            menu.close()
        }

        function test_spellingMenu_noSuggestions() {
            const menu = openSpellingMenu("øøøøøøøøøøøøøøøø ", 3)
            compare(menu.spellingSuggestions.length, 0)
            const placeholder = findChild(menu, "spellingSuggestionsPlaceholder")
            verify(placeholder)
            verify(placeholder.visible)
            compare(placeholder.text, "No suggestions")
            verify(!placeholder.enabled)
            menu.close()
        }

        function test_spellingMenu_extensionClearsEntireUnderline() {
            const input = controlUnderTest.textInput
            const menu = openSpellingMenu("wiggly space to improv ", 18)
            const index = menu.spellingSuggestions.indexOf("improve")
            verify(index >= 0)
            mouseClick(menu.itemAt(index))
            compare(getInputText(), "wiggly space to improve ")
            tryCompare(menu, "visible", false)
            tryVerify(() => input.spellChecker.issues.length === 0)
            tryVerify(() => {
                for (let position = 16; position < 22; ++position) {
                    if (documentTester.formatAt(input.textDocument, position).spelling)
                        return false
                }
                return true
            })
        }

        function test_spellingSettings_updateExistingEditor() {
            const input = controlUnderTest.textInput
            input.text = "wrld "
            input.cursorPosition = input.length
            tryVerify(() => input.spellChecker.issues.length === 1)
            LanguageService.spellCheckEnabled = false
            compare(input.spellCheckEnabled, false)
            compare(input.spellChecker.issues.length, 0)
            LanguageService.spellCheckEnabled = true
            tryVerify(() => input.spellChecker.issues.length === 1)
            input.text = "Wrld "
            input.cursorPosition = input.length
            tryVerify(() => input.spellChecker.issues.length === 0)
            LanguageService.spellCheckSkipCapitalizedWords = false
            compare(input.spellCheckSkipCapitalizedWords, false)
            tryVerify(() => input.spellChecker.issues.length === 1)
            LanguageService.spellCheckSkipCapitalizedWords = true
            tryVerify(() => input.spellChecker.issues.length === 0)
            input.text = "wrld "
            input.cursorPosition = input.length
            tryVerify(() => input.spellChecker.issues.length === 1)
            localAppSettings.language = "fr"
            compare(input.spellChecker.issues.length, 1)
            localAppSettings.language = "en"
            input.text = "hello přítel "
            tryVerify(() => !input.spellChecker.checkPending)
            compare(input.spellChecker.issues.length, 1)
            LanguageService.toggleSpellcheckLanguage("cs_CZ", true)
            tryVerify(() => !input.spellChecker.checkPending)
            compare(input.spellChecker.issues.length, 0)
            LanguageService.toggleSpellcheckLanguage("cs_CZ", false)
            tryVerify(() => !input.spellChecker.checkPending)
            compare(input.spellChecker.issues.length, 1)
        }

        function openFormattingToolbar(toolBar) {
            if (!toolBar.styleButton.checked)
                mouseClick(toolBar.styleButton)
            waitForRendering(controlUnderTest)
            verify(toolBar.styleButton.checked)
        }

        function selectInputText(start, end) {
            controlUnderTest.textInput.forceActiveFocus()
            controlUnderTest.textInput.text = "hello"
            waitForRendering(controlUnderTest)
            controlUnderTest.textInput.select(start, end)
        }

        // Replaces the input's users model with a freshly populated one:
        // the suggestions ConcatModel captures roles when a source is set,
        // so rows appended to the initially empty inline model never map.
        function appendContact(displayName) {
            const contacts = contactsModelComponent.createObject(wrapperUnderTest)
            contacts.append({
                pubKey: "0x0" + displayName,
                preferredDisplayName: displayName,
                usesDefaultName: false,
                onlineStatus: 1,
                isContact: true,
                isVerified: true,
                isAdmin: false,
                isUntrustworthy: false,
                displayName: displayName,
                preferredDisplayName: displayName,
                alias: displayName + "-alias",
                localNickname: displayName + "-local-nickname",
                ensName: displayName + ".stateofus.eth",
                icon: "data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAADIAAAAyCAYAAAAeP4ixAAAAlklEQVR4nOzW0QmDQBAG4SSkl7SUQlJGCrElq9F3QdjjVhh/5nv3cFhY9vUIYQiNITSG0BhCExPynn1gWf9bx498P7/nzPcxEzGExhBdJGYihtAYQlO+tUZvqrPbqeudo5iJGEJjCE15a3VtodH3q2ImYgiNITTlTdG1nUZ5a92VITQxITFiJmIIjSE0htAYQrMHAAD//+wwFVpz+yqXAAAAAElFTkSuQmCC",
                colorId: 7
            })
            controlUnderTest.usersModel = contacts
        }

        function test_sendButton_icon_data() {
            return [
                { tag: "edit", isEdit: true, iconName: "checkmark" },
                { tag: "regular", isEdit: false, iconName: "arrow-up" },
            ]
        }

        function test_sendButton_icon(data) {
            const toolBar = getToolBar()
            const sendButton = findChild(toolBar, "statusChatInputSendButton")
            verify(!!sendButton)
            controlUnderTest.isEdit = data.isEdit
            compare(sendButton.iconName, data.iconName)
        }

        // The counter counts what is sent, as the send does: an inline link as
        // its URL, not as the one character it takes in the input.
        function test_limitCounterCountsInlineLinksAsSent() {
            const input = controlUnderTest.textInput
            const url = "https://status.app/c/G00AAGS2#zQ3shZeEJqTC1xhGUjxuS4rtHSrhJ8vUYp64v6qWkLpvdy9L9"
            input.inlineLinksEnabled = true
            input.inlineLinks = ({[url]: {title: "Status", path: [], trailingIcons: []}})
            // Short of the counter in the input, past it once sent.
            const text = "a".repeat(controlUnderTest.messageLimit - controlUnderTest.messageLimitSoft - 10)
                    + " " + url
            input.loadText(text)
            tryVerify(() => input.inlineLinksModel.rowCount() === 1)
            verify(input.length < controlUnderTest.messageLimit - controlUnderTest.messageLimitSoft)

            const sendButton = findChild(getToolBar(), "statusChatInputSendButton")
            compare(sendButton.limitText, (controlUnderTest.messageLimit - text.length).toString())
        }

        function test_rejectedAttachment_showsReasonAndIsRemoved() {
            // 2-frame GIF, 2400x2 px: wider than the 2000 px animation limit
            const tooWideGif = "data:image/gif;base64,R0lGODlhYAkCAPAAAP8AAAAAACH/C05FVFNDQVBFMi4wAwEAAAAh+QQACgAAACwAAAAAYAkCAAACS4SPqcvtD6OctNqLs968+w+G4kiW5omm6sq27gvH8kzX9o3n+s73/g8MCofEovGITCqXzKbzCY1Kp9Sq9YrNarfcrvcLDovH5PKsAAAh+QQACgAAACwAAAAAYAkCAIAAAP8AAAACS4SPqcvtD6OctNqLs968+w+G4kiW5omm6sq27gvH8kzX9o3n+s73/g8MCofEovGITCqXzKbzCY1Kp9Sq9YrNarfcrvcLDovH5PKsAAA7"
            const validator = findChild(controlUnderTest, "imagePreparationValidator")
            verify(!!validator)
            verify(validator.isValid)

            controlUnderTest.validateImagesAndShowImageArea([tooWideGif])

            tryCompare(validator, "isValid", false)
            compare(validator.errorMessage, "Animated images can be at most 350 KB and 2000 px")
            compare(controlUnderTest.fileUrlsAndSources.length, 0)
        }

        function test_editMode_toolbarButtons() {
            controlUnderTest.isEdit = true

            const toolBar = getToolBar()
            const acceptButton = findChild(controlUnderTest, "statusChatInputEditAcceptButton")
            const cancelButton = findChild(controlUnderTest, "statusChatInputEditCancelButton")
            const closeButton = findChild(controlUnderTest, "statusChatInputEditCloseButton")
            const sendButton = findChild(controlUnderTest, "statusChatInputSendButton")
            const editModeTag = findChild(controlUnderTest, "statusChatInputEditModeTag")

            verify(!!toolBar)
            verify(!!acceptButton)
            verify(!!cancelButton)
            verify(!!closeButton)
            verify(!!sendButton)
            verify(!!editModeTag)

            verify(toolBar.styleButton.visible)
            verify(toolBar.mentionButton.visible)
            verify(toolBar.emojiButton.visible)
            verify(toolBar.gifButton.visible)
            verify(!acceptButton.visible)
            verify(!cancelButton.visible)
            verify(closeButton.visible)
            verify(editModeTag.visible)

            verify(!toolBar.imageButton.visible)
            verify(!toolBar.stickersButton.visible)
            verify(!toolBar.tokenButton.visible)
            verify(!toolBar.cameraButton.visible)

            verify(!toolBar.threadButton.visible)
            verify(!toolBar.threadReplyButton.visible)

            verify(sendButton.visible)
            compare(toolBar.sendButton.iconName, "checkmark")
        }

        function test_editMode_styleButton_showsFormattingButtons() {
            const toolBar = getToolBar()
            verify(!!toolBar)
            verify(!toolBar.styleButton.checked)

            openFormattingToolbar(toolBar)

            verify(toolBar.boldButton.visible)
            verify(toolBar.italicButton.visible)
            verify(toolBar.strikeThroughButton.visible)
            verify(toolBar.quoteButton.visible)
            verify(toolBar.codeButton.visible)
        }

        function test_editMode_formattingButtons_applyFormatting_data() {
            return [
                { tag: "bold", buttonName: "boldButton" },
                { tag: "italic", buttonName: "italicButton" },
                { tag: "strikethrough", buttonName: "strikeThroughButton" },
                { tag: "code", buttonName: "codeButton" },
                { tag: "quote", buttonName: "quoteButton", useQuote: true }
            ]
        }

        function test_editMode_formattingButtons_applyFormatting(data) {
            const toolBar = getToolBar()
            verify(!!toolBar)

            openFormattingToolbar(toolBar)

            if (data.useQuote) {
                controlUnderTest.textInput.forceActiveFocus()
                controlUnderTest.textInput.text = "hello"
                waitForRendering(controlUnderTest)
                controlUnderTest.textInput.select(0, 5)
            } else {
                selectInputText(0, 5)
            }

            verify(controlUnderTest.textInput.selectedText.length > 0)

            // Programmatic click keeps text selection; mouseClick moves focus to the toolbar.
            toolBar[data.buttonName].click()
            waitForRendering(controlUnderTest)

            if (data.useQuote)
                verify(controlUnderTest.getPlainText().includes("> "))
            else
                verify(toolBar[data.buttonName].checked)
        }

        function test_editMode_mentionButton_opensSuggestions() {
            const toolBar = getToolBar()
            verify(!!toolBar)

            appendContact("JohnDoe")
            waitForRendering(controlUnderTest)

            mouseClick(toolBar.mentionButton)
            waitForRendering(controlUnderTest)

            const suggestionsBox = findChild(controlUnderTest, "suggestionsBox")
            verify(!!suggestionsBox)
            verify(suggestionsBox.visible)
            verify(controlUnderTest.getPlainText().includes("@"))
        }

        // Clicking the mention button inserts the "@" at the caret, not appended to the
        // end of the input. Regression: with the caret moved off the end (e.g. before a
        // code block) the "@" used to land at the very end of the text.
        function test_editMode_mentionButton_insertsAtCaretNotEnd() {
            const toolBar = getToolBar()
            verify(!!toolBar)

            controlUnderTest.textInput.forceActiveFocus()
            typeText("hello world")
            waitForRendering(controlUnderTest)

            controlUnderTest.textInput.cursorPosition = 5 // just after "hello"

            mouseClick(toolBar.mentionButton)
            waitForRendering(controlUnderTest)

            compare(controlUnderTest.getPlainText(), "hello@ world")
        }

        // Pressing "@" while the caret is inside a code span must not latch the mention
        // button highlighted: mentions are disabled in code, so the button must stay
        // unchecked and must not get stuck checked when the caret later moves elsewhere.
        function test_editMode_mentionButton_notCheckedInsideCode() {
            const toolBar = getToolBar()
            verify(!!toolBar)

            openFormattingToolbar(toolBar)

            controlUnderTest.textInput.forceActiveFocus()
            toolBar.codeButton.click() // empty caret → inserts a code span, caret inside it
            waitForRendering(controlUnderTest)
            verify(toolBar.codeButton.checked)

            toolBar.mentionButton.click()
            waitForRendering(controlUnderTest)
            verify(!toolBar.mentionButton.checked)

            controlUnderTest.textInput.cursorPosition = 0
            waitForRendering(controlUnderTest)
            verify(!toolBar.mentionButton.checked)
        }

        function test_editMode_emojiButton_opensPopupAndSelectsEmoji() {
            const toolBar = getToolBar()
            verify(!!toolBar)

            mouseClick(toolBar.emojiButton)
            waitForRendering(controlUnderTest)

            const emojiPopup = findChild(wrapperUnderTest, "emojiPopupStub")
            verify(!!emojiPopup)
            verify(emojiPopup.visible)
            compare(emojiPopup.directParent, toolBar.emojiButton)
            verify(toolBar.emojiButton.checked)

            mouseClick(findChild(emojiPopup, "emojiPopupSelectButton"))
            waitForRendering(controlUnderTest)

            verify(controlUnderTest.getPlainText().includes("😀 "),
                   "the composer appends a separator, so the next emoji cannot fuse with this one")
            tryVerify(() => !findChild(wrapperUnderTest, "emojiPopupStub"))
            verify(!toolBar.emojiButton.checked)
        }

        function test_stickersButton_opensPopupAndForwardsSelection() {
            controlUnderTest.stickersButtonVisible = true
            const toolBar = getToolBar()
            verify(!findChild(wrapperUnderTest, "stickersPopupStub"))

            mouseClick(toolBar.stickersButton)
            const stickersPopup = findChild(wrapperUnderTest, "stickersPopupStub")
            verify(!!stickersPopup)
            compare(stickersPopup.directParent, toolBar.stickersButton)
            verify(toolBar.stickersButton.checked)

            signalSpy.setup(controlUnderTest, "stickerSelected")
            stickersPopup.stickerSelected("hash", "pack", "url")
            compare(signalSpy.count, 1)
            compare(signalSpy.signalArguments[0][0], "hash")

            mouseClick(toolBar.stickersButton)
            tryVerify(() => !findChild(wrapperUnderTest, "stickersPopupStub"))
            verify(!toolBar.stickersButton.checked)
        }

        function test_editMode_gifSelection_doesNotSendMessage() {
            controlUnderTest.isEdit = true

            const toolBar = getToolBar()
            verify(!!toolBar)

            mouseClick(toolBar.gifButton)
            waitForRendering(controlUnderTest)

            const picker = findChild(wrapperUnderTest, "testGifPicker")
            verify(!!picker)

            signalSpy.setup(controlUnderTest, "sendMessageRequested")
            mouseClick(findChild(picker, "testGifPickerSelectButton"))
            waitForRendering(controlUnderTest)

            verify(controlUnderTest.getPlainText().includes("https://example.com/test.gif"))
            compare(signalSpy.count, 0)
        }

        function test_threads_threadButton_send_emitsSendMessageRequestedWithParams_data() {
            return [
                { tag: "empty (default) thread name", explicitThreadName: "" },
                { tag: "explicit thread name", explicitThreadName: "coolThread" },
            ]
        }

        function test_threads_threadButton_send_emitsSendMessageRequestedWithParams() {
            const explicitThreadName = data.explicitThreadName
            controlUnderTest.threadsEnabled = true
            controlUnderTest.isThread = false
            controlUnderTest.chatName = "general"

            const toolBar = getToolBar()
            verify(!!toolBar)
            waitForRendering(toolBar)

            verify(toolBar.threadButton.visible)
            verify(!toolBar.threadReplyButton.visible)
            mouseClick(toolBar.threadButton)
            tryCompare(toolBar.threadButton, "checked", true)

            const threadNameInput = findChild(controlUnderTest, "threadNameInput")
            verify(!!threadNameInput)
            if (explicitThreadName) {
                mouseClick(threadNameInput)
                verify(threadNameInput.activeFocus)
                typeText(explicitThreadName)
                keyClick(Qt.Key_Tab) // move focus back to the main textInput
            }

            tryCompare(controlUnderTest.textInput, "activeFocus", true)
            const msg = "a new thread starts here"
            typeText(msg)
            waitForRendering(controlUnderTest)

            signalSpy.setup(controlUnderTest, "sendMessageRequested")

            const sendButton = findChild(controlUnderTest, "statusChatInputSendButton")
            verify(!!sendButton)
            mouseClick(sendButton)

            compare(signalSpy.count, 1)
            compare(signalSpy.signalArguments[0][0], true) // startNewThread
            compare(signalSpy.signalArguments[0][1], explicitThreadName ? explicitThreadName : msg) // newThreadName (either explicit or deduced from the chat msg)
            compare(signalSpy.signalArguments[0][2], false) // alsoReplyToParentChat
        }

        function test_threadPlaceholderEscapesNames_data() {
            return [
                { tag: "thread only", alsoReply: false },
                { tag: "also reply to channel", alsoReply: true }
            ]
        }

        function test_threadPlaceholderEscapesNames(data) {
            controlUnderTest.threadsEnabled = true
            controlUnderTest.isThread = true
            controlUnderTest.threadName = "<b>Bold</b> & <img src='thread.png'>"
            controlUnderTest.chatName = "<i>general</i> & channel"
            getToolBar().threadReplyButton.checked = data.alsoReply

            const expected = "Reply in Ξ " + controlUnderTest.threadName
                           + (data.alsoReply ? ", also send to #" + controlUnderTest.chatName : "")
            compare(SQUtils.StringUtils.plainText(controlUnderTest.chatInputPlaceholder), expected)
            const placeholder = findChild(controlUnderTest.textInput, "statusTextAreaPlaceholder")
            verify(!!placeholder)
            compare(placeholder.text, controlUnderTest.chatInputPlaceholder)
            compare(placeholder.textFormat, Text.StyledText)
        }

        function test_longThreadPlaceholderElides_data() {
            return [
                { tag: "narrow thread", inputWidth: 240, alsoReply: false },
                { tag: "wide thread", inputWidth: 400, alsoReply: false },
                { tag: "narrow thread and channel", inputWidth: 240, alsoReply: true },
                { tag: "wide thread and channel", inputWidth: 400, alsoReply: true }
            ]
        }

        function test_longThreadPlaceholderElides(data) {
            wrapperUnderTest.width = data.inputWidth
            controlUnderTest.threadsEnabled = true
            controlUnderTest.isThread = true
            controlUnderTest.threadName = "f9N6HbnqU8gcIRl15x8P9ZTnbqgH123456789012345678901234".slice(0, 50)
            controlUnderTest.chatName = "general"
            getToolBar().threadReplyButton.checked = data.alsoReply

            const input = controlUnderTest.textInput
            const placeholder = findChild(input, "statusTextAreaPlaceholder")
            verify(!!placeholder)
            tryCompare(placeholder, "lineCount", 1)
            tryCompare(placeholder, "truncated", true)
            verify(placeholder.contentHeight <= placeholder.height + 1)
            compare(input.wrapMode, TextEdit.Wrap)

            controlUnderTest.setText("first line\nsecond line")
            tryCompare(placeholder, "visible", false)
            tryVerify(() => input.lineCount >= 2)
        }

        function test_threads_threadReplyButton_send_emitsSendMessageRequestedWithParams() {
            const threadName = "coolThread"
            const chatName = "general"
            controlUnderTest.threadsEnabled = true
            controlUnderTest.threadsEnabledV2 = true
            controlUnderTest.isThread = true
            controlUnderTest.threadName = threadName
            controlUnderTest.chatName = chatName

            const toolBar = getToolBar()
            verify(!!toolBar)

            const threadReplyToChannelInfo = findChild(controlUnderTest, "threadReplyToChannelInfo")
            verify(!!threadReplyToChannelInfo)
            compare(threadReplyToChannelInfo.visible, false)

            // Placeholder be like: Reply in Ξ coolThread
            tryVerify(() => controlUnderTest.chatInputPlaceholder.includes(threadName) && !controlUnderTest.chatInputPlaceholder.includes(chatName))

            signalSpy.setup(controlUnderTest, "sendMessageRequested")

            verify(!toolBar.threadButton.visible)
            verify(toolBar.threadReplyButton.visible)
            mouseClick(toolBar.threadReplyButton)
            compare(toolBar.threadReplyButton.checked, true)

            // Placeholder be like: Reply in Ξ coolThread, also send to #general
            tryVerify(() => controlUnderTest.chatInputPlaceholder.includes(threadName) && controlUnderTest.chatInputPlaceholder.includes(chatName))

            controlUnderTest.textInput.forceActiveFocus()
            typeText("this is a reply in a thread")
            waitForRendering(controlUnderTest)
            compare(threadReplyToChannelInfo.visible, true)

            const sendButton = findChild(controlUnderTest, "statusChatInputSendButton")
            verify(!!sendButton)
            mouseClick(sendButton)

            compare(signalSpy.count, 1)
            compare(signalSpy.signalArguments[0][0], false) // startNewThread
            compare(signalSpy.signalArguments[0][1], "") // newThreadName
            compare(signalSpy.signalArguments[0][2], true) // alsoReplyToParentChat
        }

        function test_editMode_sendButton_emitsSendMessageRequested() {
            const sendButton = findChild(controlUnderTest, "statusChatInputSendButton")
            verify(!!sendButton)

            signalSpy.setup(controlUnderTest, "sendMessageRequested")

            controlUnderTest.textInput.text = "hello"
            waitForRendering(controlUnderTest)
            mouseClick(sendButton)

            compare(signalSpy.count, 1)
        }

        /*
         Perf guard: profiling showed the mention SuggestionsFilterAdaptor
         sorting the full community members model on every chat switch (669ms
         on a low-end device) although suggestions only matter once the user
         enters a mention. The members model must stay unwired until the first
         mention entry; a loading skeleton covers the wiring window.
        */
        function suggestionList() {
            const list = findChild(controlUnderTest, "suggestionBoxList")
            verify(!!list)
            return list
        }

        function memberSuggestionIndex(displayName) {
            return SQUtils.ModelUtils.indexOf(suggestionList().model,
                                              "pubKey", "0x0" + displayName)
        }

        function everyoneSuggestionIndex() {
            return SQUtils.ModelUtils.indexOf(suggestionList().model, "pubKey", "0x00001")
        }

        function test_mentionSuggestions_everyoneChangesWithChat() {
            controlUnderTest.usersModelIncludeAtEveryone = false
            appendContact("Alice")
            controlUnderTest.textInput.forceActiveFocus()
            typeText("@")
            tryVerify(() => memberSuggestionIndex("Alice") >= 0)
            compare(everyoneSuggestionIndex(), -1)

            controlUnderTest.usersModelIncludeAtEveryone = true
            appendContact("Bob")
            tryVerify(() => memberSuggestionIndex("Bob") >= 0)
            tryCompare(suggestionList(), "count", 2)
            compare(everyoneSuggestionIndex(), 0)

            controlUnderTest.usersModelIncludeAtEveryone = false
            appendContact("Carol")
            tryVerify(() => memberSuggestionIndex("Carol") >= 0)
            tryCompare(suggestionList(), "count", 1)
            compare(everyoneSuggestionIndex(), -1)

            controlUnderTest.usersModelIncludeAtEveryone = true
            tryCompare(suggestionList(), "count", 2)
            compare(everyoneSuggestionIndex(), 0)
        }

        function test_mentionSuggestions_commitEveryone_data() {
            return [
                { tag: "tab-unfiltered", text: "@", method: "tab" },
                { tag: "enter-filtered", text: "@eve", method: "enter" },
                { tag: "mouse-filtered", text: "@eve", method: "mouse" }
            ]
        }

        function test_mentionSuggestions_commitEveryone(data) {
            controlUnderTest.y = 200
            appendContact("Alice")
            controlUnderTest.usersModelIncludeAtEveryone = true
            controlUnderTest.textInput.forceActiveFocus()
            typeText(data.text)
            tryVerify(() => everyoneSuggestionIndex() === 0)
            const box = findChild(controlUnderTest, "suggestionsBox")
            tryCompare(box, "loading", false)
            tryCompare(box, "opacity", 1)
            const list = suggestionList()
            tryCompare(list, "currentIndex", 0)
            signalSpy.setup(controlUnderTest, "sendMessageRequested")

            if (data.method === "mouse") {
                tryVerify(() => !!list.itemAtIndex(0))
                mouseClick(list.itemAtIndex(0))
            } else {
                keyClick(data.method === "tab" ? Qt.Key_Tab : Qt.Key_Return)
            }

            tryCompare(controlUnderTest.textInput, "enteringSuggestion", false)
            compare(controlUnderTest.getPlainText(), "@0x00001 ")
            compare(signalSpy.count, 0)
        }

        function test_mentionsDisabled_noButtonNoSuggestionsEnterSends() {
            appendContact("Alice")
            controlUnderTest.mentionsEnabled = false
            verify(!getToolBar().mentionButton.visible)

            controlUnderTest.textInput.forceActiveFocus()
            typeText("@Al")
            compare(controlUnderTest.textInput.enteringSuggestion, false)
            verify(!findChild(controlUnderTest, "suggestionsBox").visible)

            signalSpy.setup(controlUnderTest, "sendMessageRequested")
            keyClick(Qt.Key_Return)
            compare(signalSpy.count, 1)
        }

        function test_mentionSuggestions_membersNotMaterializedBeforeEntry() {
            appendContact("JohnDoe")
            waitForRendering(controlUnderTest)

            compare(memberSuggestionIndex("JohnDoe"), -1,
                    "members must not be materialized before the first mention entry")
        }

        function test_mentionSuggestions_skeletonShownUntilModelWired() {
            appendContact("JohnDoe")
            waitForRendering(controlUnderTest)

            // hold the wiring so the pre-wire state is observable
            controlUnderTest.suggestionsModelWireDelay = 3600000

            mouseClick(getToolBar().mentionButton)

            const suggestionsBox = findChild(controlUnderTest, "suggestionsBox")
            verify(!!suggestionsBox)
            tryVerify(() => suggestionsBox.visible)

            const skeleton = findChild(suggestionsBox, "suggestionsLoadingSkeleton")
            verify(!!skeleton)
            verify(skeleton.visible)
            verify(skeleton.height > 0)
            compare(memberSuggestionIndex("JohnDoe"), -1,
                    "members must not be materialized while the skeleton shows")
        }

        function test_mentionSuggestions_populateOnFirstEntry() {
            appendContact("JohnDoe")
            waitForRendering(controlUnderTest)

            mouseClick(getToolBar().mentionButton)

            // members appear once the model is wired (after the skeleton
            // window), and the skeleton goes away
            tryVerify(() => memberSuggestionIndex("JohnDoe") >= 0)
            const skeleton = findChild(controlUnderTest, "suggestionsLoadingSkeleton")
            verify(!skeleton || !skeleton.visible)
        }

        // The input instance is shared across chats: a chat switch swaps
        // usersModel on it. A mention entered in one chat must not leave the
        // wiring latched, or every later switch re-sorts the new members
        // model (the 698ms regression seen in the warmstart6 trace).
        function test_mentionSuggestions_modelSwapResetsWiring() {
            appendContact("JohnDoe")
            waitForRendering(controlUnderTest)

            mouseClick(getToolBar().mentionButton)
            tryVerify(() => memberSuggestionIndex("JohnDoe") >= 0)

            // leave the mention context (as a chat switch does), then swap
            // the model — the next chat's members must stay unmaterialized
            controlUnderTest.textInput.clear()
            waitForRendering(controlUnderTest)
            appendContact("KateRoe")
            waitForRendering(controlUnderTest)

            compare(memberSuggestionIndex("KateRoe"), -1,
                    "swapping usersModel must unwire mention suggestions")

            // a fresh mention entry wires the new model on demand
            mouseClick(getToolBar().mentionButton)
            tryVerify(() => memberSuggestionIndex("KateRoe") >= 0)
        }

        // A model swap while the user is mid-mention (late member delivery,
        // permission re-evaluation) gets no enteringSuggestion edge, so the
        // wiring must re-arm itself or suggestions stay stuck on the skeleton.
        function test_mentionSuggestions_modelSwapMidMentionRearms() {
            appendContact("JohnDoe")
            waitForRendering(controlUnderTest)

            mouseClick(getToolBar().mentionButton)
            tryVerify(() => memberSuggestionIndex("JohnDoe") >= 0)

            // still in mention-entry mode; swap the model under it
            appendContact("KateRoe")
            tryVerify(() => memberSuggestionIndex("KateRoe") >= 0,
                      5000, "the swapped-in model must wire without leaving mention mode")
        }

        function test_editCancel_emitsSignal() {
            controlUnderTest.isEdit = true
            waitForRendering(controlUnderTest)

            const cancelButton = findChild(controlUnderTest, "statusChatInputEditCloseButton")
            verify(!!cancelButton)

            signalSpy.setup(controlUnderTest, "editCancelRequested")
            mouseClick(cancelButton)

            compare(signalSpy.count, 1)
        }

        function typeText(str) {
            for (let i = 0; i < str.length; i++)
                keyClick(str[i])
        }

        // ── typed mention flow

        // Typing "@" opens the suggestion box, filtered live by ChatTextArea's mentionsFilter.
        // Committing the highlighted suggestion (Tab) replaces the typed "@filter" with a mention
        // pill that serializes to the contact's pub key.
        function test_typedMention_opensSuggestionsAndCommits() {
            appendContact("JohnDoe")
            waitForRendering(controlUnderTest)

            controlUnderTest.textInput.forceActiveFocus()
            typeText("Hello @Jo")
            waitForRendering(controlUnderTest)

            const box = findChild(controlUnderTest, "suggestionsBox")
            verify(!!box)
            verify(box.visible)
            compare(controlUnderTest.textInput.mentionsFilter, "Jo")
            verify(controlUnderTest.getPlainText().includes("@Jo"))

            // the members model wires into the suggestions shortly after the
            // first mention entry (loading skeleton meanwhile) — a commit
            // only applies to a visible suggestion
            tryVerify(() => memberSuggestionIndex("JohnDoe") >= 0)

            keyClick(Qt.Key_Tab) // commit the highlighted suggestion
            waitForRendering(controlUnderTest)

            verify(!box.visible)
            tryVerify(() => controlUnderTest.getPlainText() === "Hello @0x0JohnDoe ")
        }

        function test_mentionSuggestions_arrowKeysAfterClickingInput() {
            controlUnderTest.y = 200
            controlUnderTest.usersModelIncludeAtEveryone = true
            appendContact("Alice")

            const input = controlUnderTest.textInput
            const draft = "above\n@\nbelow"
            const mentionEnd = draft.indexOf("@") + 1
            input.text = draft
            input.cursorPosition = mentionEnd
            input.forceActiveFocus()

            const list = suggestionList()
            tryCompare(list, "count", 2)
            tryCompare(list, "currentIndex", 0)
            waitForRendering(controlUnderTest)

            const caret = input.positionToRectangle(mentionEnd)
            mouseClick(input, caret.x + 2, caret.y + caret.height / 2)
            verify(input.activeFocus)
            compare(input.cursorPosition, mentionEnd)

            keyClick(Qt.Key_Down)
            compare(list.currentIndex, 1)
            compare(input.cursorPosition, mentionEnd)
            keyClick(Qt.Key_Up)
            compare(list.currentIndex, 0)
            compare(input.cursorPosition, mentionEnd)

            const box = findChild(controlUnderTest, "suggestionsBox")
            keyClick(Qt.Key_Escape)
            verify(!box.visible)
            keyClick(Qt.Key_Down)
            verify(input.cursorPosition > mentionEnd)
            keyClick(Qt.Key_Up)
            compare(input.cursorPosition, mentionEnd)
            verify(box.visible)
            keyClick(Qt.Key_Down)
            compare(list.currentIndex, 1)
            compare(input.cursorPosition, mentionEnd)

            keyClick(Qt.Key_Up, Qt.ShiftModifier)
            compare(list.currentIndex, 1)
            keyClick(Qt.Key_Down, Qt.ShiftModifier)
            compare(list.currentIndex, 1)
        }

        function test_emojiSuggestions_arrowKeysAfterClickingInput() {
            controlUnderTest.y = 200
            const input = controlUnderTest.textInput
            input.text = ":grin"
            input.cursorPosition = input.text.length
            input.forceActiveFocus()
            waitForRendering(controlUnderTest)

            const popup = findChild(controlUnderTest, "emojiSuggestionsPopup")
            verify(!!popup)
            tryCompare(popup, "visible", true)
            tryVerify(() => popup.listView.count > 1)
            compare(popup.listView.currentIndex, 0)

            const caret = input.positionToRectangle(input.cursorPosition)
            mouseClick(input, caret.x + 2, caret.y + caret.height / 2)
            verify(input.activeFocus)
            verify(popup.visible, "the click must keep the emoji list open")
            const caretAfterClick = input.cursorPosition

            keyClick(Qt.Key_Down)
            compare(popup.listView.currentIndex, 1)
            compare(input.cursorPosition, caretAfterClick)
            keyClick(Qt.Key_Up)
            compare(popup.listView.currentIndex, 0)
            compare(input.cursorPosition, caretAfterClick)
        }

        // Typing "@" + a name that matches no user (nor "everyone") must not open a
        // visible-but-empty suggestion box. Otherwise Enter/Send would commit a
        // non-existent row and insert an "@undefined" pill instead of sending;
        // here it must send the text as-is.
        function test_typedMention_noMatchSendsTextAsIs() {
            appendContact("JohnDoe")
            waitForRendering(controlUnderTest)

            controlUnderTest.textInput.forceActiveFocus()
            typeText("Hello @zzz")
            waitForRendering(controlUnderTest)

            // once the members model wires in, "zzz" matches nothing: the box
            // (a loading skeleton meanwhile) must hide, never sit visible-but-empty
            verify(controlUnderTest.textInput.enteringSuggestion)
            const box = findChild(controlUnderTest, "suggestionsBox")
            verify(!!box)
            tryVerify(() => !box.visible, 5000, "no suggestion box for a non-matching name")

            signalSpy.setup(controlUnderTest, "sendMessageRequested")
            keyClick(Qt.Key_Return) // send (NoModifier maps to send on desktop/offscreen)
            waitForRendering(controlUnderTest)

            verify(!controlUnderTest.getPlainText().includes("@undefined"))
            compare(controlUnderTest.getPlainText(), "Hello @zzz")
            compare(signalSpy.count, 1)
        }

        // Enter inside the wiring window must still send: the box shows only a
        // loading skeleton then — nothing committable — and must not swallow it.
        function test_typedMention_enterDuringLoadingStillSends() {
            appendContact("JohnDoe")
            waitForRendering(controlUnderTest)

            // hold the wiring so the loading window stays open
            controlUnderTest.suggestionsModelWireDelay = 3600000

            controlUnderTest.textInput.forceActiveFocus()
            typeText("Hello @Jo")
            waitForRendering(controlUnderTest)

            const box = findChild(controlUnderTest, "suggestionsBox")
            verify(!!box)
            tryVerify(() => box.visible && box.loading)

            signalSpy.setup(controlUnderTest, "sendMessageRequested")
            keyClick(Qt.Key_Return)
            waitForRendering(controlUnderTest)

            compare(signalSpy.count, 1)
            verify(!controlUnderTest.getPlainText().includes("@undefined"))
        }

        // ── typed emoji-shortcode flow
        //
        // Typing ":" + a shortcode makes ChatTextArea report enteringEmoji/emojiFilter, which
        // drives the emoji suggestion popup. Committing (Tab) replaces the shortcode with the emoji.
        function test_typedEmojiShortcode_insertsEmoji() {
            controlUnderTest.textInput.forceActiveFocus()
            typeText(":grin")
            waitForRendering(controlUnderTest)

            verify(controlUnderTest.textInput.enteringEmoji)
            compare(controlUnderTest.textInput.emojiFilter, "grin")

            keyClick(Qt.Key_Tab) // commit the highlighted emoji suggestion
            tryVerify(() => !controlUnderTest.textInput.enteringEmoji)

            const plain = controlUnderTest.getPlainText()
            verify(!plain.includes(":grin"), "the shortcode was replaced")
            verify(plain.length > 0)
            // Committed to a real emoji: the first code unit is a high surrogate (U+D800..U+DBFF).
            const first = plain.charCodeAt(0)
            verify(first >= 0xD800 && first <= 0xDBFF, "starts with an emoji: " + JSON.stringify(plain))
        }

        // A ":" shortcode with no matching emoji must not open an empty suggestion
        // popup. Otherwise Enter is captured as "accept emoji" and deletes the typed text; instead
        // it should send the text as-is.
        function test_typedEmojiShortcode_noMatchSendsTextAsIs() {
            signalSpy.setup(controlUnderTest, "sendMessageRequested")

            controlUnderTest.textInput.forceActiveFocus()
            typeText(":zzzznotanemoji")
            waitForRendering(controlUnderTest)

            // enteringEmoji is true (>= 2 chars after ":"), but there are no matches.
            verify(controlUnderTest.textInput.enteringEmoji)

            keyClick(Qt.Key_Return) // send (NoModifier maps to send on desktop/offscreen)
            waitForRendering(controlUnderTest)

            // The text is preserved (not replaced by an empty-emoji insert) and a send was requested.
            compare(controlUnderTest.getPlainText(), ":zzzznotanemoji")
            compare(signalSpy.count, 1)
        }

        // ── ASCII emoticon conversion
        //
        // A trailing emoticon is converted on send, even though no space completed it.
        function test_asciiEmoticon_convertedOnSend() {
            signalSpy.setup(controlUnderTest, "sendMessageRequested")

            controlUnderTest.textInput.forceActiveFocus()
            typeText("hello :)")
            waitForRendering(controlUnderTest)

            keyClick(Qt.Key_Return) // send (NoModifier maps to send on desktop/offscreen)
            waitForRendering(controlUnderTest)

            compare(controlUnderTest.getPlainText(), "hello \u{1F642}")
            compare(signalSpy.count, 1)
        }

        // Typing a space after an emoticon converts it in place.
        function test_asciiEmoticon_convertedOnSpace() {
            controlUnderTest.textInput.forceActiveFocus()
            typeText("hello :) ")
            waitForRendering(controlUnderTest)

            compare(controlUnderTest.getPlainText(), "hello \u{1F642} ")
        }

        function test_selectStickerForTest_emits_stickerSelected() {
            signalSpy.setup(controlUnderTest, "stickerSelected")

            controlUnderTest.selectStickerForTest("hash-abc", "pack-1", "https://example.com/sticker.png")

            compare(signalSpy.count, 1)
            compare(signalSpy.signalArguments[0][0], "hash-abc")
            compare(signalSpy.signalArguments[0][1], "pack-1")
            compare(signalSpy.signalArguments[0][2], "https://example.com/sticker.png")
        }

        // ── Attachment cap
        //
        // The input deduplicates by string, so "./" segments turn the same
        // few fixture files into as many distinct entries as needed.
        function distinctImagePaths(count) {
            const names = ["backup-popup", "qr-scan-success", "status-gradient-dot", "status-logo-circle",
                           "status-logo-dev-circle", "status-logo-icon", "status-logo"]
            const dir = Qt.resolvedUrl("../../../ui/StatusQ/src/assets/png/").toString().slice("file://".length)
            return Array.from({ length: count }, (_, i) =>
                dir + "./".repeat(Math.floor(i / names.length)) + names[i % names.length] + ".png")
        }

        function test_imageCap_keepsThirtyAndShowsTheLimit() {
            const input = createTemporaryObject(imageInputComponent, root)
            waitForRendering(input)

            input.validateImagesAndShowImageArea(distinctImagePaths(31))
            tryCompare(input.fileUrlsAndSources, "length", 30)
            verify(findChild(input, "imageQtyValidator").visible)
        }

        function test_clickingAndDraggingTextInput_stillWorks() {
            const textInput = controlUnderTest.textInput
            textInput.text = "hello world"
            waitForRendering(textInput)
            const startRect = textInput.positionToRectangle(0)
            const endRect = textInput.positionToRectangle(5)

            // Clicking directly on text while unfocused focuses AND positions the cursor
            root.forceActiveFocus()
            verify(!textInput.activeFocus)
            mouseClick(textInput, endRect.x, endRect.y + endRect.height / 2)
            verify(textInput.activeFocus)
            compare(textInput.cursorPosition, 5)

            // Dragging inside messageInputField still selects text normally
            mousePress(textInput, startRect.x, startRect.y + startRect.height / 2, Qt.LeftButton)
            mouseMove(textInput, endRect.x, endRect.y + endRect.height / 2, 10, Qt.LeftButton)
            mouseRelease(textInput, endRect.x, endRect.y + endRect.height / 2, Qt.LeftButton)
            compare(textInput.selectedText, "hello")
        }

        function test_clickingInputScrollViewMargins_focusesMessageInputField() {
            const textInput = controlUnderTest.textInput
            const flickable = textInput.parent.parent // Flickable inside inputScrollView
            verify(!!flickable)

            // Verify there is a top margin above messageInputField
            const textTopInFlickable = textInput.mapToItem(flickable, 0, 0).y
            verify(textTopInFlickable > 2)

            // Mouse click in top margin above messageInputField
            root.forceActiveFocus()
            verify(!textInput.activeFocus)
            mouseClick(flickable, flickable.width / 2, textTopInFlickable / 2)
            verify(textInput.activeFocus)

            // Touch tap in top margin above messageInputField (mobile)
            root.forceActiveFocus()
            verify(!textInput.activeFocus)
            const touch = touchEvent(flickable)
            touch.press(0, flickable, flickable.width / 2, textTopInFlickable / 2)
            touch.commit()
            touch.release(0, flickable, flickable.width / 2, textTopInFlickable / 2)
            touch.commit()
            verify(textInput.activeFocus)
        }

        function test_clickingInputAreaWithThreadName_respectsThreadNameFocus() {
            controlUnderTest.threadsEnabled = true
            const toolBar = getToolBar()
            verify(toolBar.threadButton.visible)

            mouseClick(toolBar.threadButton)
            const threadNameLoader = findChild(controlUnderTest, "threadNameInput")
            tryVerify(() => threadNameLoader && threadNameLoader.item && threadNameLoader.visible)
            waitForRendering(controlUnderTest)

            // Clicking threadNameInput focuses it, not messageInputField
            const threadNameField = threadNameLoader.item
            mouseClick(threadNameField, threadNameField.width / 2, threadNameField.height / 2)
            verify(threadNameField.activeFocus)
            verify(!controlUnderTest.textInput.activeFocus)

            // Clicking inside inputScrollView moves focus to messageInputField
            const textInput = controlUnderTest.textInput
            const flickable = textInput.parent.parent
            mouseClick(flickable, flickable.width / 2, flickable.height - 2)
            verify(textInput.activeFocus)
        }

        function test_threadNameSpacing() {
            controlUnderTest.threadsEnabled = true
            mouseClick(getToolBar().threadButton)
            const threadNameLoader = findChild(controlUnderTest, "threadNameInput")
            tryVerify(() => threadNameLoader && threadNameLoader.item && threadNameLoader.visible)
            waitForRendering(controlUnderTest)

            const nameField = threadNameLoader.item
            const divider = findChild(nameField, "threadNameDivider")
            verify(!!divider)
            const icon = findChild(nameField, "threadNameIcon")
            verify(!!icon)

            const dividerTop = divider.mapToItem(controlUnderTest, 0, 0).y
            const nameBottom = nameField.mapToItem(controlUnderTest, 0, nameField.height - nameField.bottomPadding).y
            const messageTop = controlUnderTest.textInput.mapToItem(controlUnderTest, 0, 0).y
            compare(dividerTop - nameBottom, 13)
            compare(messageTop - (dividerTop + divider.height), 13)

            compare(nameField.leftPadding - (icon.x + icon.width), 5)
            const nameCenter = nameField.topPadding + (nameField.height - nameField.topPadding - nameField.bottomPadding) / 2
            fuzzyCompare(icon.y + icon.height / 2, nameCenter, 0.5)
        }

        function test_returnInThreadNameSendsTheMessage() {
            controlUnderTest.threadsEnabled = true
            controlUnderTest.isThread = false
            controlUnderTest.textInput.text = "hello from the thread name"
            const toolBar = getToolBar()
            verify(!!toolBar)
            mouseClick(toolBar.threadButton)
            tryCompare(toolBar.threadButton, "checked", true)

            const threadNameLoader = findChild(controlUnderTest, "threadNameInput")
            tryVerify(() => threadNameLoader && threadNameLoader.item && threadNameLoader.visible)
            waitForRendering(controlUnderTest)
            const threadNameField = threadNameLoader.item
            threadNameField.forceActiveFocus()
            verify(threadNameField.activeFocus)

            signalSpy.setup(controlUnderTest, "sendMessageRequested")
            keyClick(Qt.Key_Return)
            compare(signalSpy.count, 1)
            compare(signalSpy.signalArguments[0][0], true)
        }

        function test_escapeWhileEditingCancelsTheEdit() {
            controlUnderTest.isEdit = true
            controlUnderTest.textInput.text = "edited"
            controlUnderTest.textInput.forceActiveFocus()
            verify(controlUnderTest.textInput.activeFocus)

            signalSpy.setup(controlUnderTest, "editCancelRequested")
            keyClick(Qt.Key_Escape)
            compare(signalSpy.count, 1)
        }
    }
}
