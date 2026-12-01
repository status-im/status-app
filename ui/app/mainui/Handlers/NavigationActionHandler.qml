import QtQml
import QtQml.Models

import StatusQ.Core.Utils as SQUtils

import QtModelsToolkit

/**
  Maps the action of a navigation link (e.g. `status-app://send`) to the feature it opens.
  Action names come from navigation_links.nim.
*/
QtObject {
    id: root

    required property bool walletEnabled
    required property bool swapEnabled
    required property bool buyEnabled

    /**
      Model structure:

        key         [string] - action name
        name        [string] - localized name
        icon        [string] - icon name
        parentPath  [string] - path of the navigation link the action belongs to, if any
        available   [bool]   - whether the action can be opened now
    */
    readonly property var actionsModel: ObjectProxyModel {
        sourceModel: ListModel {
            ListElement { key: "profile"; icon: "profile"; parentPath: "" }
            ListElement { key: "send"; icon: "send"; parentPath: "wallet" }
            ListElement { key: "swap"; icon: "swap"; parentPath: "wallet" }
            ListElement { key: "buy"; icon: "token"; parentPath: "wallet" }
            ListElement { key: "receive"; icon: "receive"; parentPath: "wallet" }
        }

        delegate: QtObject {
            readonly property string name: {
                switch (model.key) {
                case "profile":
                    return qsTr("Profile")
                case "send":
                    return qsTr("Send")
                case "swap":
                    return qsTr("Swap")
                case "buy":
                    return qsTr("Buy")
                case "receive":
                    return qsTr("Receive")
                }
                return ""
            }

            readonly property bool available: {
                switch (model.key) {
                case "profile":
                    return true
                case "swap":
                    return root.walletEnabled && root.swapEnabled
                case "buy":
                    return root.walletEnabled && root.buyEnabled
                }
                return root.walletEnabled
            }
        }

        expectedRoles: ["key"]
        exposedRoles: ["name", "available"]
    }

    signal profileRequested()
    signal sendRequested()
    signal swapRequested()
    signal buyRequested()
    signal receiveRequested()
    signal unavailable()

    function isAvailable(action: string): bool {
        return SQUtils.ModelUtils.getByKey(root.actionsModel, "key", action, "available") ?? false
    }

    function open(action: string) {
        if (!root.isAvailable(action)) {
            root.unavailable()
            return
        }
        switch (action) {
        case "profile":
            root.profileRequested()
            break
        case "send":
            root.sendRequested()
            break
        case "swap":
            root.swapRequested()
            break
        case "buy":
            root.buyRequested()
            break
        case "receive":
            root.receiveRequested()
            break
        }
    }
}
