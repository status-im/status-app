import QtQuick
import QtQuick.Controls

import StatusQ
import StatusQ.Core
import StatusQ.Core.Theme
import StatusQ.Popups

import utils

StatusMenu {
    id: root

    // Expected roles: shortName, iconUrl, blockExplorerURL
    property var flatNetworks

    signal explorerClicked(string blockExplorerUrl)

    title: qsTr("View on blockchain explorer")
    assetSettings.name: "link"

    StatusMenuInstantiator {
        id: menuLoader

        model: root.flatNetworks
        menu: root
        delegate: StatusMenuItem {
            action: StatusAction {
                enabled: !!model.blockExplorerURL
                text: Utils.getChainExplorerName(model.shortName)
                assetSettings.name: Assets.svg(model.iconUrl)
                assetSettings.isImage: true
                onTriggered: {
                    root.explorerClicked(model.blockExplorerURL)
                    root.dismiss()
                }
            }
            arrow: StatusIcon {
                anchors.right: parent.right
                anchors.rightMargin: parent.horizontalPadding
                anchors.verticalCenter: parent.verticalCenter
                icon: "external-link"
                color: Theme.palette.primaryColor1
            }
        }
    }
}
