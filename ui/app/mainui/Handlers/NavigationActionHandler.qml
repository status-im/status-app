import QtQml

/**
  Maps the action of a navigation link (e.g. `status-app://send`) to the feature it opens.
  Action names come from navigation_links.nim.
*/
QtObject {
    id: root

    required property bool walletEnabled
    required property bool swapEnabled
    required property bool buyEnabled

    signal profileRequested()
    signal sendRequested()
    signal swapRequested()
    signal buyRequested()
    signal receiveRequested()
    signal unavailable()

    function open(action: string) {
        switch (action) {
        case "profile":
            root.profileRequested()
            return
        case "send":
            if (root.walletEnabled) {
                root.sendRequested()
                return
            }
            break
        case "swap":
            if (root.walletEnabled && root.swapEnabled) {
                root.swapRequested()
                return
            }
            break
        case "buy":
            if (root.walletEnabled && root.buyEnabled) {
                root.buyRequested()
                return
            }
            break
        case "receive":
            if (root.walletEnabled) {
                root.receiveRequested()
                return
            }
            break
        }
        root.unavailable()
    }
}
