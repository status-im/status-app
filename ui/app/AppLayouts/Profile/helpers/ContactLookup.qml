import QtQuick

import StatusQ.Core.Backpressure
import StatusQ.Core.Utils as SQUtils

import AppLayouts.stores as AppLayoutStores
import shared.stores as SharedStores
import utils

// Looks a user up by a chat key, an ENS name or a profile link
SQUtils.QObject {
    id: root

    property AppLayoutStores.ContactsStore contactsStore
    property SharedStores.UtilsStore utilsStore
    // Gives the contact data a profile link holds, or null
    property var parseContactUrl: link => null

    enum Result {
        None,
        NotFound,
        OwnKey,
        Blocked,
        Contacts,
        Pending,
        Received,
        Found
    }

    readonly property int result: {
        if (!d.answered)
            return ContactLookup.Result.None
        // A compressed key that cannot be decompressed names nobody
        if (!d.publicKey)
            return ContactLookup.Result.NotFound
        if (d.ownKey)
            return ContactLookup.Result.OwnKey
        if (d.contact?.isBlocked)
            return ContactLookup.Result.Blocked
        switch (d.contact?.contactRequestState) {
        case Constants.ContactRequestState.Mutual:
            return ContactLookup.Result.Contacts
        case Constants.ContactRequestState.Sent:
            return ContactLookup.Result.Pending
        case Constants.ContactRequestState.Received:
            return ContactLookup.Result.Received
        }
        return ContactLookup.Result.Found
    }

    readonly property string publicKey: d.publicKey
    // What is looked up for the text: the text itself, or the key its link holds
    readonly property string lookupKey: d.lookupKey

    function find(text: string) : void {
        d.answered = false
        d.lookupId = ""
        d.lookupKey = ""
        d.resolvedKey = ""

        let key = text.trim()
        if (Utils.isStatusDeepLink(key)) {
            key = d.keyFromLink(Utils.canonicalStatusUrl(key))
            // Not a profile link, or a broken one
            if (!key) {
                d.answered = true
                return
            }
        }
        if (key.length < d.minLookupLength)
            return
        d.lookupKey = key
        d.lookup()
    }

    QtObject {
        id: d

        // A chat key or an ENS name is longer
        readonly property int minLookupLength: 4

        property string lookupKey
        // Names the lookup under way: the store's answers go to every listener
        property string lookupId
        property bool answered: false
        property string resolvedKey

        readonly property string publicKey: {
            if (!d.resolvedKey)
                return ""
            const key = root.utilsStore?.isCompressedPubKey(d.resolvedKey) ? root.utilsStore.getDecompressedPk(d.resolvedKey)
                                                                          : d.resolvedKey
            // The lookup returns a hex key as typed; the contacts model has it in lower case
            return /^0x/i.test(key) ? key.toLowerCase() : key
        }
        readonly property bool ownKey: !!d.resolvedKey
                                       && (d.publicKey === root.contactsStore.myPublicKey.toLowerCase()
                                           || d.resolvedKey === root.contactsStore.myCompressedPublicKey)

        readonly property Loader contactLoader: Loader {
            active: !!d.publicKey

            sourceComponent: ContactModelEntry {
                publicKey: d.publicKey
                contactsModel: root.contactsStore.contactsModel
                onPopulateContactDetailsRequested: root.contactsStore.populateContactDetails(d.publicKey)
            }
        }
        readonly property var contact: d.contactLoader.item?.available ? d.contactLoader.item.contactDetails : null

        readonly property var lookup: Backpressure.debounce(root, 400, () => {
            if (!d.lookupKey)
                return
            d.lookupId = Utils.uuid()
            root.contactsStore.resolveENS(d.lookupKey, d.lookupId)
        })

        // Of a profile link only the key is trusted
        function keyFromLink(link: string) : string {
            const publicKey = root.parseContactUrl(link)?.publicKey
            if (publicKey)
                return publicKey
            return link.startsWith(Constants.userKeyLinkPrefix) ? link.slice(Constants.userKeyLinkPrefix.length) : ""
        }
    }

    Connections {
        target: root.contactsStore

        function onResolvedENS(resolvedPubKey: string, resolvedAddress: string, uuid: string) {
            if (!d.lookupId || uuid !== d.lookupId)
                return
            d.lookupId = ""
            d.resolvedKey = resolvedPubKey
            d.answered = true
        }
    }
}
