import QtQuick

import StatusQ

import AppLayouts.Profile.stores as ProfileStores

// The app may have stopped after creating the profile but before saving the credential that reopens it
QtObject {
    id: root

    property ProfileStores.PrivacyStore privacyStore
    required property SecureStorage secureStorage

    property bool applicationActive: Qt.application.state === Qt.ApplicationActive

    // Done once the outcome is definite; an unreachable store or a failed write is tried again
    function storeMissingCredential() : void {
        if (d.done || !root.privacyStore)
            return
        if (!root.privacyStore.zeroOnboarded) {
            d.done = true
            return
        }
        if (!root.secureStorage.available)
            return
        const keyUid = root.privacyStore.keyUid
        const status = root.secureStorage.hasCredential(keyUid)
        if (status === SecureStorage.StatusSuccess) {
            d.done = true
            return
        }
        if (status !== SecureStorage.StatusNotFound)
            return
        const credential = root.privacyStore.getZeroOnboardedCredentialForStorage(keyUid)
        if (credential !== "" && root.secureStorage.setCredential(keyUid, credential) === SecureStorage.StatusSuccess) {
            d.done = true
            root.privacyStore.setStayLoggedIn(true)
            return
        }
        console.warn("zero-onboarding: the credential that reopens the profile could not be stored")
    }

    onPrivacyStoreChanged: {
        if (d.completed)
            root.storeMissingCredential()
    }
    onApplicationActiveChanged: {
        if (root.applicationActive)
            root.storeMissingCredential()
    }
    Component.onCompleted: {
        d.completed = true
        root.storeMissingCredential()
    }

    readonly property Connections _storageConnections: Connections {
        target: root.secureStorage
        function onAvailableChanged() { root.storeMissingCredential() }
    }

    readonly property QtObject _d: QtObject {
        id: d

        property bool completed: false
        property bool done: false
    }
}
