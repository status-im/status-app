import QtQuick
import QtTest

import utils

import shared.stores as SharedStores

import AppLayouts.stores as AppStores
import AppLayouts.Communities.stores
import AppLayouts.Profile.stores as ProfileStores

import mainui.sectionLoaders

Item {
    id: root

    width: 400
    height: 400

    AppStores.RootStore { id: rootStoreMock }
    AppStores.ContactsStore {
        id: contactsStoreMock

        property int linkRequests: 0

        function getLinkToProfile(publicKey) {
            linkRequests++
            return ""
        }
        function populateContactDetails(publicKey) {}
    }
    ProfileStores.ProfileStore {
        id: profileStoreMock

        function getQrCodeSource(text) { return "" }
    }
    SharedStores.UtilsStore {
        id: utilsStoreMock

        function getEmojiHash(publicKey) { return [] }
    }
    ListModel { id: contactsModelMock }
    SharedStores.RootStore { id: sharedRootStoreMock }
    SharedStores.CommunityTokensStore { id: communityTokensStoreMock }
    SharedStores.NetworksStore { id: networksStoreMock }

    Component {
        id: communitiesStoreComponent

        CommunitiesStore {
            property int communityFetchState: Constants.CommunityFetchState.Idle
            property string communityFetchName: "Dream Comms"
            property int communityFetchTimeoutSeconds: 60
        }
    }

    Component {
        id: loaderComponent

        PopupsLoader {
            popupParent: root
            keychain: null
            secureStorage: null
            sharedRootStore: sharedRootStoreMock
            rootStore: rootStoreMock
            communityTokensStore: communityTokensStoreMock
            networksStore: networksStoreMock
        }
    }

    TestCase {
        name: "PopupsLoader"
        when: windowShown

        function test_communityFetchLoadsPopupsOnFirstUse_data() {
            return [
                { tag: "startsAfterLoader", alreadyFetching: false },
                { tag: "startsBeforeLoader", alreadyFetching: true }
            ]
        }

        function test_communityFetchLoadsPopupsOnFirstUse(data) {
            const store = createTemporaryObject(communitiesStoreComponent, root, {
                communityFetchState: data.alreadyFetching
                    ? Constants.CommunityFetchState.Fetching : Constants.CommunityFetchState.Idle
            })
            const loader = createTemporaryObject(loaderComponent, root, { communitiesStore: store })
            if (!data.alreadyFetching) {
                compare(loader.active, false)
                store.communityFetchState = Constants.CommunityFetchState.Fetching
            }

            compare(loader.active, true)
            tryVerify(() => loader.item?.communityFetchPopupComponent.instance?.opened ?? false)
            compare(loader.item.communityFetchPopupComponent.instance.title, "Community - Dream Comms")

            store.communityFetchState = Constants.CommunityFetchState.Idle
            tryCompare(loader.item.communityFetchPopupComponent.instance, "visible", false)
            loader.active = false
        }

        // The share dialog reads the contacts and profile stores, which come with the session
        function test_shareProfileWaitsForTheStoresItReads() {
            const loader = createTemporaryObject(loaderComponent, root)
            Global.shareProfileDialogRequested("0xdeadbeef")
            compare(loader.active, false)

            loader.contactsStore = contactsStoreMock
            compare(loader.active, false)

            loader.profileStore = profileStoreMock
            tryCompare(loader, "active", true)
        }

        function test_heldShareProfileOpensOnceThePopupsHaveTheStores() {
            const loader = createTemporaryObject(loaderComponent, root, {
                utilsStore: utilsStoreMock, allContactsModel: contactsModelMock })
            // As after the Terms of use, opened from the landing page
            loader.active = true
            loader.loadSection()
            tryCompare(loader, "status", Loader.Ready, 60000)
            Global.shareProfileDialogRequested("0xdeadbeef")

            loader.profileStore = profileStoreMock
            loader.contactsStore = contactsStoreMock
            tryCompare(contactsStoreMock, "linkRequests", 1)
            loader.item.currentPopup?.close()
        }

        function test_shareProfileOpensAtOnceWithItsStores() {
            const loader = createTemporaryObject(loaderComponent, root, {
                contactsStore: contactsStoreMock, profileStore: profileStoreMock })
            Global.shareProfileDialogRequested("0xdeadbeef")
            compare(loader.active, true)
        }
    }
}
