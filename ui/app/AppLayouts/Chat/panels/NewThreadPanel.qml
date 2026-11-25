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
    property var usersModel
    property string initialText
    property string initialThreadName
    property bool initialStartNewThread: true
    property var initialMentionsMap: ({})
    property bool canPost: true
    property bool pending: false
    property string error
    property bool focusOnOpen: true
    readonly property alias chatInput: input
    readonly property bool readyForFocus: visible && !!Window.window
    onReadyForFocusChanged: if (focusOnOpen && readyForFocus) Qt.callLater(input.forceInputActiveFocus)

    signal sendRequested(string text, string threadName, bool startNewThread)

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

    StatusChatInput {
        id: input
        objectName: "newThreadChatInput"
        Layout.fillWidth: true
        Layout.margins: Theme.halfPadding
        threadsEnabled: true
        threadsEnabledV2: root.threadsEnabledV2
        startNewThread: root.initialStartNewThread
        preserveInputOnSend: true
        initialThreadName: root.initialThreadName
        newThreadNamePlaceholder: SQUtils.StringUtils.plainTextSingleLine(
                                      SQUtils.StringUtils.escapeHtml(root.parentMessageText),
                                      Constants.maxThreadNameLength)
        usersModel: root.usersModel
        // The existing-message creation API accepts a text reply.
        imageFeaturesEnabled: false
        stickersButtonVisible: false
        gifButtonVisible: false
        sendEnabled: root.canPost && !root.pending
        textInput.readOnly: root.pending

        Component.onCompleted: if (root.focusOnOpen && root.readyForFocus) Qt.callLater(forceInputActiveFocus)

        onSendMessageRequested: (startNewThread, newThreadName, alsoReplyToParentChat) => {
            const text = input.getTextWithPublicKeys()
            if (!root.pending && root.canPost && text.trim())
                root.sendRequested(text, newThreadName, startNewThread)
        }
    }
}
