import QtQuick
import QtTest

import utils

import AppLayouts.Profile.views

Item {
    id: root

    width: 800
    height: 700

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

    EnsSearchView {
        id: search
        anchors.fill: parent
        profileContentWidth: 600
        ensUsernamesStore: ensStore
    }

    TestCase {
        name: "EnsSearchView"
        when: windowShown

        function show(status, text, statusName) {
            search.isStatus = statusName
            const field = findChild(search, "ensUsernameInput")
            verify(!!field)
            field.text = text
            ensModule.usernameAvailabilityChecked(text, "", status, "", 0)
        }

        function test_searchState_data() {
            return [
                { tag: "not registered", status: "not-registered", text: "free.eth", statusName: false, next: false },
                { tag: "unsupported", status: "unsupported", text: "bob.base.eth", statusName: false, next: false },
                { tag: "pending", status: "pending", text: "alice", statusName: true, next: false },
                { tag: "available", status: Constants.ens_available, text: "alice", statusName: true, next: true },
                { tag: "owned", status: Constants.ens_owned, text: "alice", statusName: true, next: true },
                { tag: "connected", status: Constants.ens_connected, text: "alice", statusName: true, next: true },
                {
                    tag: "connected different key",
                    status: Constants.ens_connected_dkey,
                    text: "alice",
                    statusName: true,
                    next: true
                },
                {
                    tag: "already connected",
                    status: Constants.ens_already_connected,
                    text: "alice",
                    statusName: true,
                    next: false
                },
                { tag: "taken", status: Constants.ens_taken, text: "alice", statusName: true, next: false }
            ]
        }

        function test_searchState(data) {
            show(data.status, data.text, data.statusName)

            compare(search.validationMessage, Constants.ensState[data.status])
            compare(search.valid, data.next)
            const button = findChild(search, "ensNextButton")
            verify(!!button)
            compare(button.visible, data.next)
        }
    }
}