import QtQml
import QtQml.Models

import StatusQ.Core.Utils

import SortFilterProxyModel

/**
  * Data-oriented adaptor producing the "recent postable destinations" model
  * from a plain model of chats/channels: it keeps only the
  * destinations the user can post to (1-1 chats, group chats, community
  * channels with post rights) and orders them by recency of the user's own
  * last message — the chats the user actually sends to rank first, so a busy
  * channel the user never posts in cannot outrank them. Destinations the user
  * never posted in (lastOwnMessageTimestamp of 0) follow, ordered by recency
  * of the last message from anyone.
  *
  * Expected source roles: canPost (bool), lastOwnMessageTimestamp (int),
  * lastMessageTimestamp (int) plus whatever display roles the consumer needs
  * — all source roles pass through. Consumed by the share-flow destination
  * picker. Threads are inserted after their postable parent in source order.
  */
QObject {
    id: root

    property alias sourceModel: rankedChats.sourceModel
    property var threadModel: null

    /* Chat id never offered as a destination (the user's own 1-1 chat) */
    property string excludedChatId: ""

    readonly property var model: root.threadModel ? destinations : rankedChats

    readonly property SortFilterProxyModel rankedChats: SortFilterProxyModel {
        id: rankedChats

        filters: [
            ValueFilter {
                roleName: "canPost"
                value: true
            },
            ValueFilter {
                roleName: "chatId"
                value: root.excludedChatId
                inverted: true
                enabled: root.excludedChatId !== ""
            }
        ]

        // Descending sort on the own-send timestamp ranks sent-to chats by the
        // user's own recency and ties all never-sent-to chats (timestamp 0) at
        // the bottom, where the secondary sorter falls back to any-message
        // recency.
        sorters: [
            RoleSorter {
                roleName: "lastOwnMessageTimestamp"
                sortOrder: Qt.DescendingOrder
            },
            RoleSorter {
                roleName: "lastMessageTimestamp"
                sortOrder: Qt.DescendingOrder
            }
        ]
    }
    readonly property ListModel destinations: ListModel {
        id: destinations
    }

    function updateDestinations() {
        if (!root.threadModel)
            return

        const threadsByChat = new Map()
        ModelUtils.forEach(root.threadModel, thread => {
            if (!thread.threadId || thread.archived)
                return
            if (!threadsByChat.has(thread.chatId))
                threadsByChat.set(thread.chatId, [])
            threadsByChat.get(thread.chatId).push(thread)
        })

        const rows = []
        ModelUtils.forEach(rankedChats, chat => {
            rows.push(Object.assign({}, chat, { threadId: "", parentChatName: "" }))
            for (const thread of threadsByChat.get(chat.chatId) ?? []) {
                rows.push(Object.assign({}, chat, { name: thread.name, threadId: thread.threadId,
                                                   parentChatName: chat.name }))
            }
        })

        // Keep the existing delegate and scroll position when rows are updated.
        for (let index = 0; index < rows.length; ++index) {
            const row = rows[index]
            let previousIndex = index
            for (; previousIndex < destinations.count; ++previousIndex) {
                const previous = destinations.get(previousIndex)
                if (previous.chatId === row.chatId && previous.threadId === row.threadId)
                    break
            }
            if (previousIndex === destinations.count) {
                destinations.insert(index, row)
            } else {
                if (previousIndex !== index)
                    destinations.move(previousIndex, index, 1)
                destinations.set(index, row)
            }
        }
        if (destinations.count > rows.length)
            destinations.remove(rows.length, destinations.count - rows.length)
    }

    onThreadModelChanged: Qt.callLater(updateDestinations)

    component ModelChanges: Connections {
        function onRowsInserted() { Qt.callLater(root.updateDestinations) }
        function onRowsRemoved() { Qt.callLater(root.updateDestinations) }
        function onRowsMoved() { Qt.callLater(root.updateDestinations) }
        function onLayoutChanged() { Qt.callLater(root.updateDestinations) }
        function onModelReset() { Qt.callLater(root.updateDestinations) }
        function onDataChanged() { Qt.callLater(root.updateDestinations) }
    }

    property Connections rankedChatChanges: ModelChanges { target: rankedChats }
    property Connections threadChanges: ModelChanges { target: root.threadModel }

}
