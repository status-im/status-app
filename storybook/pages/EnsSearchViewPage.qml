import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

import AppLayouts.Profile.views

import Storybook

import utils

SplitView {
    id: root

    orientation: Qt.Vertical

    Logs { id: logs }

    function findChildByName(item, name) {
        if (!item)
            return null
        if (item.objectName === name)
            return item
        const kids = item.children
        for (let i = 0; i < kids.length; ++i) {
            const found = findChildByName(kids[i], name)
            if (found)
                return found
        }
        return null
    }

    QtObject {
        id: ensModule

        signal usernameAvailabilityChecked(string checkedUsername, string normalizedName,
                                           string availabilityStatus, string ownerAddress,
                                           int minLength)
    }

    QtObject {
        id: ensStore

        property var ensUsernamesModule: ensModule

        function checkEnsUsernameAvailability(ensName, isStatus) {}
    }

    Item {
        SplitView.fillWidth: true
        SplitView.fillHeight: true

        EnsSearchView {
            id: searchView

            anchors.fill: parent
            profileContentWidth: Math.min(parent.width, 600)
            ensUsernamesStore: ensStore

            onBackBtnClicked: logs.logEvent("EnsSearchView::backBtnClicked")
            onConnectUsername: (username, ownerAddress) =>
                logs.logEvent("EnsSearchView::connectUsername: " + username + " owner=" + ownerAddress)
            onContinueClicked: (output, username) =>
                logs.logEvent("EnsSearchView::continueClicked: " + username)
        }
    }

    LogsAndControlsPanel {
        id: logsAndControlsPanel

        SplitView.minimumHeight: 100
        SplitView.preferredHeight: 260

        logsView.logText: logs.logText

        ColumnLayout {
            RowLayout {
                Label { text: qsTr("Search text:") }
                TextField {
                    id: ctrlSearchText
                    Layout.preferredWidth: 240
                    text: "alice"
                }
            }

            Switch {
                id: ctrlStatusName
                text: qsTr("Status name (.stateofus.eth)")
                checked: true
                onCheckedChanged: searchView.isStatus = checked
            }

            RowLayout {
                Label { text: qsTr("Availability:") }
                ComboBox {
                    id: ctrlStatusPicker
                    Layout.preferredWidth: 300
                    model: [
                        Constants.ens_available,
                        "not-registered",
                        Constants.ens_owned,
                        Constants.ens_connected,
                        Constants.ens_connected_dkey,
                        Constants.ens_already_connected,
                        Constants.ens_taken,
                        "pending",
                        "unsupported"
                    ]
                }
            }

            Button {
                text: qsTr("Apply")

                onClicked: root.applyAvailability()
            }
        }
    }

    function applyAvailability() {
        searchView.isStatus = ctrlStatusName.checked
        searchView.loading = false
        const name = ctrlSearchText.text
        const field = findChildByName(searchView, "ensUsernameInput")
        if (field)
            field.text = name
        ensModule.usernameAvailabilityChecked(name, "", ctrlStatusPicker.currentText, "", 0)
        logs.logEvent("validation: " + searchView.validationMessage + " valid=" + searchView.valid)
    }

    Component.onCompleted: Qt.callLater(root.applyAvailability)
}

// category: Views