import QtQml

import StatusQ.Core.Utils

/**
  * The share selection: the set of destination ids the user ticked.
  * Unordered; consumers order it by their own model. State changes only
  * through the methods. Holds at most maxCount ids: toggling a new one in
  * while full is refused.
  */
QtObject {
    id: root

    readonly property var destinationIds: d.ids
    property int maxCount: 5

    readonly property int count: root.destinationIds.length
    readonly property bool isFull: root.count >= root.maxCount

    signal changed()

    readonly property QtObject d: QtObject {
        id: d
        property var ids: []
    }

    function idFor(chatId, threadId) {
        // Chat IDs and thread IDs do not contain a colon.
        return threadId ? chatId + ":" + threadId : chatId
    }

    function contains(destinationId) {
        return root.destinationIds.indexOf(destinationId) !== -1
    }

    function toggle(destinationId) {
        const ids = root.destinationIds.slice()
        const index = ids.indexOf(destinationId)
        if (index === -1) {
            if (root.isFull)
                return
            ids.push(destinationId)
        } else {
            ids.splice(index, 1)
        }
        d.ids = ids
        root.changed()
    }

    function clear() {
        if (root.destinationIds.length === 0)
            return
        d.ids = []
        root.changed()
    }

    function retainOnly(model) {
        if (root.count === 0)
            return
        const available = new Set()
        ModelUtils.forEach(model, row => available.add(idFor(row.chatId, row.threadId)))
        const kept = root.destinationIds.filter(id => available.has(id))
        if (kept.length === root.destinationIds.length)
            return
        d.ids = kept
        root.changed()
    }
}
