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

    // Scroll bars overlay the content, as in the chat column: the native style's
    // ScrollView reserves room for them instead, which shifts the parent message.
    StatusScrollView {
        id: scrollView
        objectName: "newThreadParentScrollView"
        Layout.fillWidth: true
        Layout.fillHeight: true
        // Sized by the layout: its implicit size would follow the content, which follows its size.
        implicitHeight: 0
        padding: 0
        contentWidth: availableWidth
        contentHeight: parentContainer.height

        // Like the thread view, keep the parent message right above the input
        // and show its end until the user scrolls away.
        property bool followEnd: true
        property bool scrollingToEnd: false
        // Scrolled past the end, for it to be seen above the expanded input:
        // all the way or in between
        property bool endAboveInput: false
        property bool pastEnd: false

        flickable.bottomMargin: Math.max(0, input.height - input.restingHeight)
        flickable.flickableDirection: flickable.bottomMargin > 0 ? Flickable.VerticalFlick
                                                                 : Flickable.AutoFlickDirection

        function scrollToEnd() {
            if (!followEnd)
                return
            const end = Math.max(0, flickable.contentHeight - flickable.height)
            const endAbove = end + flickable.bottomMargin
            scrollingToEnd = true
            if (endAboveInput)
                flickable.contentY = endAbove
            else if (pastEnd)
                flickable.contentY = Math.max(end, Math.min(endAbove, flickable.contentY))
            else
                flickable.contentY = end
            scrollingToEnd = false
        }

        Connections {
            target: scrollView.flickable
            function onContentYChanged() {
                const f = scrollView.flickable
                if (scrollView.scrollingToEnd)
                    return
                const distance = f.contentY - (f.contentHeight - f.height)
                scrollView.followEnd = distance >= -1
                scrollView.pastEnd = f.bottomMargin > 0 && distance > 1
                scrollView.endAboveInput = scrollView.pastEnd && distance >= f.bottomMargin - 1
            }
            function onBottomMarginChanged() {
                if (scrollView.endAboveInput)
                    scrollView.scrollToEnd()
            }
            function onContentHeightChanged() { scrollView.scrollToEnd() }
            function onHeightChanged() { scrollView.scrollToEnd() }
        }

        Item {
            id: parentContainer

            // The gap the chat column leaves below its last message: the list's
            // bottom padding plus a message row's bottom margin, which the parent
            // message (shown like a pinned one) does not have.
            readonly property int bottomGap: Theme.halfPadding + 2

            width: scrollView.availableWidth
            height: Math.max(scrollView.availableHeight, parentLoader.height + bottomGap)

            Loader {
                id: parentLoader
                anchors.bottom: parent.bottom
                anchors.bottomMargin: parentContainer.bottomGap
                width: parent.width
                sourceComponent: root.parentMessageContent
            }
        }
    }

    StatusBaseText {
        id: errorText
        objectName: "newThreadError"

        // Taken from what the input may expand over
        readonly property real occupiedHeight: visible ? height + 2 * Theme.padding : 0

        // Stays right above the input, also when that covers the panel
        transform: Translate { y: input.restingHeight - input.height }
        z: 1

        Rectangle {
            z: -1
            anchors.fill: parent
            anchors.margins: -Theme.padding
            visible: input.expansionProgress > 0
            color: Theme.palette.background
        }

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
        // Expanded, the input covers the parent message: the panel lays out
        // only its resting height
        Layout.topMargin: input.restingHeight - input.height
        expandable: true
        maximumExpandedHeight: root.height - errorText.occupiedHeight
        maximumSuggestionsHeight: root.height - input.height - Theme.padding
        // Laid out like the chat column's input.
        Theme.padding: Theme.defaultPadding
        threadsEnabled: true
        threadsEnabledV2: root.threadsEnabledV2
        threadOnly: true
        requireThreadNameOrText: false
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
