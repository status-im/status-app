import QtQuick

import StatusQ.Popups

StatusMenu {
    id: root

    required property string networkExplorerName
    property bool explorerAvailable: true

    signal viewTxOnExplorerRequested
    signal copyTxHashRequested

    StatusAction {
        objectName: "viewTxOnExplorerItem"
        text: qsTr("View on %1").arg(networkExplorerName)
        icon.name: "link"
        enabled: root.explorerAvailable
        onTriggered: root.viewTxOnExplorerRequested()
    }
    StatusSuccessAction {
        objectName: "copyTxHashItem"
        text: qsTr("Copy transaction hash")
        successText: qsTr("Copied")
        icon.name: "copy"
        onTriggered: root.copyTxHashRequested()
    }
}
