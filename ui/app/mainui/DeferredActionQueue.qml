import QtQml

import StatusQ.Core.Utils as SQUtils

/**
  * Runs scheduled actions right away, or holds them while `blocked`.
  * Actions scheduled with `waitForIdle` are also held while `busy` or while
  * other actions are held.
  * Once unblocked, held actions run one at a time in scheduling order, each
  * waiting until `busy` is false (rechecked on the next event loop turn after
  * `blocked` or `busy` changes); one that fails doesn't hold back the rest.
  * Scheduling a key that is already held replaces its action and keeps its
  * place, unless scheduled `ahead`, which moves it before every held action.
  */
SQUtils.QObject {
    id: root

    property bool blocked: false
    property bool busy: false

    readonly property int pendingCount: d.keys.length

    function schedule(key: string, action, waitForIdle = false, ahead = false) {
        if (!root.blocked && (!waitForIdle || (!root.busy && d.keys.length === 0))) {
            action()
            return
        }
        if (ahead)
            d.keys = [key].concat(d.keys.filter(k => k !== key))
        else if (!d.keys.includes(key))
            d.keys = d.keys.concat([key])
        d.actions[key] = action
        if (!root.blocked && !root.busy)
            Qt.callLater(d.drain)
    }

    // Deferred: an action that opens a popup flips a bound `busy` back while
    // its change is still being notified, which Qt drops as a binding loop.
    onBlockedChanged: Qt.callLater(d.drain)
    onBusyChanged: Qt.callLater(d.drain)

    QtObject {
        id: d

        property var keys: []
        property var actions: ({})

        function drain() {
            while (!root.blocked && !root.busy && d.keys.length > 0) {
                const key = d.keys[0]
                const action = d.actions[key]
                delete d.actions[key]
                d.keys = d.keys.slice(1)
                try {
                    action()
                } catch (e) {
                    console.warn("DeferredActionQueue: action", key, "failed:", e)
                }
            }
        }
    }
}
