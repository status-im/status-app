import QtQuick

import StatusQ
import StatusQ.Core.Backpressure

import shared.status
import utils

import AppLayouts.Chat.stores as ChatStores

// Shows the Status links in a chat input as inline links: resolves them
// through a MessageStore and opens one when it is clicked. The links of a
// draft or an edit loaded into the input are taken in by refresh(), the
// ones typed or pasted after a short pause. The links of the message being
// replied to show as inline links in the reply preview too.
QtObject {
    id: root

    property StatusChatInput chatInput
    // Any chat's store will do: a link resolves the same whatever chat it
    // is in. Without one, a message or thread link lacks its thread's name
    // and whether it can be read.
    property ChatStores.MessageStore messageStore
    property var contactsModel: null

    // The Status links in the input.
    property list<string> urls

    onChatInputChanged: refresh()

    // Takes in the input's links at once.
    function refresh() {
        const text = root.chatInput?.getTextWithPublicKeys() ?? ""
        root.urls = Utils.mayContainStatusLink(text)
                ? Utils.bareStatusUrls(MarkdownUtils.toChatTextSegments(text, {})) : []
    }

    readonly property var _refreshLater: Backpressure.debounce(root, 250, root.refresh)

    // Built only while the input holds a link.
    readonly property Loader resolver: Loader {
        objectName: "chatInputLinkResolver"

        readonly property var links: item?.links ?? ({})

        active: root.urls.length > 0

        sourceComponent: MessageStoreLinkResolver {
            urls: root.urls
            messageStore: root.messageStore
            contactsModel: root.contactsModel
            previewModel: root.chatInput?.linkPreviewModel ?? null
        }
    }

    // The reply preview's links, resolved apart from the input's: they don't
    // decide which of its link previews show. Built only while it holds any.
    readonly property Loader replyResolver: Loader {
        objectName: "chatInputReplyLinkResolver"

        readonly property list<string> urls: !!root.chatInput && root.chatInput.isReply
                                             ? Utils.bareStatusUrls(root.chatInput.replySegments) : []
        readonly property var links: item?.links ?? ({})

        active: urls.length > 0

        sourceComponent: MessageStoreLinkResolver {
            urls: root.replyResolver.urls
            messageStore: root.messageStore
            contactsModel: root.contactsModel
        }
    }

    readonly property Binding _replyLinks: Binding {
        target: root.chatInput
        property: "replyInlineLinks"
        value: root.replyResolver.links
    }

    readonly property Binding _enabled: Binding {
        target: root.chatInput?.textInput ?? null
        property: "inlineLinksEnabled"
        value: true
    }

    readonly property Binding _links: Binding {
        target: root.chatInput?.textInput ?? null
        property: "inlineLinks"
        value: root.resolver.links
    }

    readonly property Connections _input: Connections {
        target: root.chatInput?.textInput ?? null

        function onTextChanged() {
            root._refreshLater()
        }

        function onInlineLinkClicked(url) {
            if (!(root.resolver.item?.activateLink(url, root.chatInput) ?? false))
                Global.requestOpenLink(url)
        }
    }
}
