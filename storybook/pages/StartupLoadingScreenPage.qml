import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

import StatusQ.Core.Theme

import shared.panels

SplitView {
    id: root

    Item {
        SplitView.fillHeight: true
        SplitView.fillWidth: true

        Loader {
            id: loader

            anchors.centerIn: parent
            width: ctrlMobile.checked ? 375 : parent.width
            height: ctrlMobile.checked ? Math.min(parent.height, 812) : parent.height

            Theme.style: ctrlDark.checked ? Theme.Style.Dark : Theme.Style.Light

            sourceComponent: StartupLoadingScreen {}
        }
    }

    Pane {
        SplitView.minimumWidth: 300
        SplitView.preferredWidth: 300

        ColumnLayout {
            Switch {
                id: ctrlDark
                text: "Dark"
                checked: root.Theme.style === Theme.Style.Dark
            }
            Switch {
                id: ctrlMobile
                text: "Mobile"
            }
            Button {
                text: "Replay"
                onClicked: {
                    loader.active = false
                    loader.active = true
                }
            }
            Button {
                text: "Block the GUI thread for 3 s"
                onClicked: {
                    const end = Date.now() + 3000
                    while (Date.now() < end) {}
                }
            }
        }
    }
}

// category: Panels
// status: good
