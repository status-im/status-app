import QtQuick

import AppLayouts.Chat.stores as ChatStores

// An InlineLinkResolver that looks its links up in a MessageStore, as a
// message and the chat input do. The store's functions are called only while
// it has them: a refresh queued while a chat is torn down finds them gone.
InlineLinkResolver {
    id: root

    property ChatStores.MessageStore messageStore

    profileUrlResolver: messageStore?.profileUrlResolver ?? null
    parseLink: messageStore ? url => root.messageStore?.parseInlineLink?.(url) ?? null : null
    resolveLink: messageStore ? target => root.messageStore?.resolveInlineLink?.(target) ?? null : null
    metadataSource: messageStore
    chatModelForLink: messageStore
                      ? communityId => root.messageStore?.chatModelForInlineLink?.(communityId) ?? null
                      : null
    communitiesModel: messageStore?.inlineCommunitiesModel ?? null
    revision: messageStore?.inlineLinkRevision ?? 0
}
