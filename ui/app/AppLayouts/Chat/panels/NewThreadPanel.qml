import QtQuick
import QtQuick.Window
import QtQuick.Controls
import QtQuick.Layouts

import StatusQ.Core
import StatusQ.Core.Theme
import StatusQ.Core.Utils as SQUtils

import shared.status
import utils

ColumnLayout {
    id: root
    spacing: 0

    // The owner supplies the parent content and async state; this panel edits the draft.
    required property Component parentMessageContent
    required property string parentMessageText
    property bool threadsEnabledV2
    property bool paymentRequestFeatureEnabled
    property bool areTestNetworksEnabled
    property var formatBalance: null
    property var usersModel
    property string initialText
    property string initialThreadName
    property var initialMentionsMap: ({})
    property bool canPost: true
    property bool pending: false
    property string error
    property bool focusOnOpen: true
    readonly property alias chatInput: input
    // The name the thread gets if the draft is sent now.
    readonly property alias threadName: input.newThreadName
    readonly property bool readyForFocus: visible && !!Window.window
    onReadyForFocusChanged: if (focusOnOpen && readyForFocus) Qt.callLater(input.forceInputActiveFocus)

    // attachments: {fileUrlsAndSources: [...], paymentRequests: [{receiver, amount, tokenKey, symbol, logoUri}]}
    signal sendRequested(string text, string threadName, var attachments)
    // The modal calls onPaymentRequested(address, amount, tokenKey, symbol, logoUri).
    signal openPaymentRequestModal(var onPaymentRequested, var callback)
    signal stickerSendRequested(string hashId, string packId, string url, string threadName)
    signal openGifPopupRequest(var params, var cbOnGifSelected, var cbOnClose)

    Component.onCompleted: {
        if (root.initialText)
            input.textInput.loadText(root.initialText, root.initialMentionsMap)
    }

    ScrollView {
        id: scrollView
        objectName: "newThreadParentScrollView"
        Layout.fillWidth: true
        Layout.fillHeight: true
        clip: true
        contentWidth: availableWidth
        contentHeight: parentContainer.height

        // Like the thread view, keep the parent message right above the input
        // and show its end until the user scrolls away.
        readonly property Flickable flickable: contentItem
        property bool followEnd: true
        property bool scrollingToEnd: false

        function scrollToEnd() {
            if (!followEnd)
                return
            scrollingToEnd = true
            flickable.contentY = Math.max(0, flickable.contentHeight - flickable.height)
            scrollingToEnd = false
        }

        Connections {
            target: scrollView.flickable
            function onContentYChanged() {
                const f = scrollView.flickable
                if (!scrollView.scrollingToEnd)
                    scrollView.followEnd = f.contentY >= f.contentHeight - f.height - 1
            }
            function onContentHeightChanged() { scrollView.scrollToEnd() }
            function onHeightChanged() { scrollView.scrollToEnd() }
        }

        Item {
            id: parentContainer
            width: scrollView.availableWidth
            height: Math.max(scrollView.availableHeight, parentLoader.height)

            Loader {
                id: parentLoader
                anchors.bottom: parent.bottom
                width: parent.width
                sourceComponent: root.parentMessageContent
            }
        }
    }

    StatusBaseText {
        objectName: "newThreadError"
        Layout.fillWidth: true
        Layout.margins: Theme.padding
        visible: !!root.error
        text: root.error
        textFormat: Text.PlainText
        color: Theme.palette.dangerColor1
        wrapMode: Text.Wrap
    }

    // The draft's payment requests, until the thread exists to hold them.
    ListModel {
        id: draftPaymentRequests
        objectName: "newThreadPaymentRequests"
    }

    StatusChatInput {
        id: input
        objectName: "newThreadChatInput"
        Layout.fillWidth: true
        // Laid out like the chat column's input.
        Theme.padding: Theme.defaultPadding
        threadsEnabled: true
        threadsEnabledV2: root.threadsEnabledV2
        threadOnly: true
        startNewThread: true
        preserveInputOnSend: true
        initialThreadName: root.initialThreadName
        newThreadNamePlaceholder: SQUtils.StringUtils.plainTextSingleLine(
                                      SQUtils.StringUtils.escapeHtml(root.parentMessageText),
                                      Constants.maxThreadNameLength)
        usersModel: root.usersModel
        paymentRequestFeatureEnabled: root.paymentRequestFeatureEnabled
        areTestNetworksEnabled: root.areTestNetworksEnabled
        formatBalance: root.formatBalance
        paymentRequestModel: draftPaymentRequests
        sendEnabled: root.canPost && !root.pending
        textInput.readOnly: root.pending

        Component.onCompleted: if (root.focusOnOpen && root.readyForFocus) Qt.callLater(forceInputActiveFocus)

        onSendMessageRequested: (startNewThread, newThreadName, alsoReplyToParentChat) => {
            const text = input.getTextWithPublicKeys()
            const fileUrlsAndSources = [...input.fileUrlsAndSources]
            const paymentRequests = SQUtils.ModelUtils.modelToArray(draftPaymentRequests,
                                        ["receiver", "amount", "tokenKey", "symbol", "logoUri"])
            if (root.pending || !root.canPost
                    || (!text.trim() && fileUrlsAndSources.length === 0 && paymentRequests.length === 0))
                return
            root.sendRequested(text, newThreadName, {fileUrlsAndSources, paymentRequests})
        }
        onOpenPaymentRequestModal: callback => root.openPaymentRequestModal(
            (receiver, amount, tokenKey, symbol, logoUri) =>
                draftPaymentRequests.append({receiver, amount, tokenKey, symbol, logoUri}),
            callback)
        onRemovePaymentRequestPreview: index => draftPaymentRequests.remove(index)
        onStickerSelected: (hashId, packId, url) => {
            if (!root.pending && root.canPost)
                root.stickerSendRequested(hashId, packId, url, input.newThreadName)
        }
        onOpenGifPopupRequest: (params, cbOnGifSelected, cbOnClose) =>
                               root.openGifPopupRequest(params, cbOnGifSelected, cbOnClose)
    }
}
