import QtQuick
import QtTest

import utils

import AppLayouts.Chat.stores as ChatStores
import AppLayouts.Chat.views
import AppLayouts.Profile.helpers
import shared.stores as SharedStores

Item {
    id: root

    width: 800
    height: 600

    property string resolvedQuery
    property string lookupId
    readonly property string ownKey: "0x04" + "ab".repeat(64)
    readonly property string ownCompressedKey: "zQ3shOwnKey"
    readonly property string vitalikKey: "0x04" + "cd".repeat(64)

    function makeContact(pubKey, overrides) {
        return Object.assign({
            pubKey: pubKey,
            displayName: "",
            preferredDisplayName: "",
            alias: "",
            ensName: "",
            localNickname: "",
            compressedPubKey: "",
            usesDefaultName: false,
            isEnsVerified: false,
            isBlocked: false,
            isVerified: false,
            isUntrustworthy: false,
            isContact: false,
            contactRequest: Constants.ContactRequestState.None,
            thumbnailImage: "",
            icon: "",
            trustStatus: 0,
            colorId: 0,
            onlineStatus: 0
        }, overrides || {})
    }

    ListModel {
        id: contacts

        function hasUser(pubKey) {
            for (let i = 0; i < count; ++i) {
                if (get(i).pubKey === pubKey)
                    return true
            }
            return false
        }

        Component.onCompleted: {
            // Present, but not a contact: the own-key guard must return before a popup.
            append(root.makeContact(root.ownKey, {
                displayName: "Alice Self",
                preferredDisplayName: "Alice Self",
                isContact: false
            }))
            append(root.makeContact("other-key", {
                displayName: "Alice",
                preferredDisplayName: "Alice",
                alias: "Alice",
                isContact: true
            }))
            append(root.makeContact(root.vitalikKey, {
                displayName: "vitalik.eth",
                preferredDisplayName: "vitalik.eth",
                ensName: "vitalik.eth",
                isEnsVerified: true
            }))
            append(root.makeContact("blocked-key", {
                displayName: "Blocked",
                preferredDisplayName: "Blocked",
                isBlocked: true
            }))
            append(root.makeContact("pending-key", {
                displayName: "Pending",
                preferredDisplayName: "Pending",
                contactRequest: Constants.ContactRequestState.Sent
            }))
        }
    }

    CreateChatView {
        id: page
        anchors.fill: parent
        mutualContactsModel: contacts
        allContactsModel: contacts
        utilsStore: SharedStores.UtilsStore {
            function isChatKey(value) { return value === root.ownKey || value === root.ownCompressedKey }
            function isCompressedPubKey(value) { return value === root.ownCompressedKey }
            function getDecompressedPk(value) { return value === root.ownCompressedKey ? root.ownKey : value }
        }
        createChatPropertiesStore: ChatStores.CreateChatPropertiesStore {}
        rootStore: ChatStores.RootStore {
            contactsStore: QtObject {
                signal resolvedENS(string publicKey, string address, string uuid)
                function resolveENS(value, uuid) { root.resolvedQuery = value; root.lookupId = uuid }
                function joinPrivateChat(key) {}
                function populateContactDetails(pubkey) {}
            }
        }
        selfContact: ContactDetails {
            publicKey: root.ownKey
            compressedPubKey: root.ownCompressedKey
            preferredDisplayName: "Alice Self"
        }
    }

    SignalSpy {
        id: contactRequestSpy
        target: Global
        signalName: "openContactRequestPopup"
    }

    SignalSpy {
        id: profileSpy
        target: Global
        signalName: "openProfilePopupRequested"
    }

    TestCase {
        name: "CreateChatEnsResolve"
        when: windowShown

        property var selector

        function init() {
            selector = findChild(page, "createChatMembersSelector")
            verify(!!selector)
            selector.cleanup()
            selector.pastedChatKey = ""
            root.resolvedQuery = ""
            contactRequestSpy.clear()
            profileSpy.clear()
        }

        function expectNoPopups() {
            compare(contactRequestSpy.count, 0)
            compare(profileSpy.count, 0)
        }

        function test_ensNameIsResolved() {
            selector.textPasted("vitalik.eth")
            compare(root.resolvedQuery, "vitalik.eth")
        }

        // Answers a lookup the view made
        function answerLookup(publicKey) {
            selector.resolveENS("someone.eth")
            page.rootStore.contactsStore.resolvedENS(publicKey, "", root.lookupId)
        }

        function test_answerToAnotherLookupIsIgnored() {
            selector.resolveENS("someone.eth")
            page.rootStore.contactsStore.resolvedENS(root.vitalikKey, "", "another-lookup")
            page.rootStore.contactsStore.resolvedENS("blocked-key", "", "")
            expectNoPopups()

            page.rootStore.contactsStore.resolvedENS(root.vitalikKey, "", root.lookupId)
            verify(contactRequestSpy.count >= 1)
        }

        function test_emptyChatKeyDoesNotOpenAPopup() {
            selector.suggestionsDialog.forceHide = true

            answerLookup("")

            compare(selector.suggestionsDialog.forceHide, false)
            compare(selector.model.count, 0)
            expectNoPopups()
        }

        function test_knownContactKeepsTheKeyWithoutAPopup() {
            answerLookup("other-key")

            compare(selector.model.count, 0)
            compare(selector.pastedChatKey, "other-key")
            expectNoPopups()
        }

        function test_ownKeyDoesNotOpenAPopup() {
            answerLookup(root.ownKey)

            compare(selector.model.count, 0)
            expectNoPopups()
        }

        function test_blockedKeyOpensProfile() {
            answerLookup("blocked-key")

            compare(selector.model.count, 0)
            verify(profileSpy.count >= 1)
            compare(profileSpy.signalArguments[0][0], "blocked-key")
            compare(contactRequestSpy.count, 0)
        }

        function test_pendingRequestOpensProfile() {
            answerLookup("pending-key")

            compare(selector.model.count, 0)
            verify(profileSpy.count >= 1)
            compare(profileSpy.signalArguments[0][0], "pending-key")
            compare(contactRequestSpy.count, 0)
        }

        function test_resolvedNameOpensContactRequest() {
            answerLookup(root.vitalikKey)

            compare(selector.model.count, 0)
            verify(contactRequestSpy.count >= 1)
            compare(contactRequestSpy.signalArguments[0][0], root.vitalikKey)
            compare(profileSpy.count, 0)
        }
    }
}
