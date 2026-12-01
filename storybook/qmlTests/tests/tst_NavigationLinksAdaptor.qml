import QtQuick
import QtTest

import StatusQ.Core.Utils as SQUtils
import QtModelsToolkit

import AppLayouts.Profile.helpers
import mainui.adaptors
import utils

Item {
    id: root

    readonly property var links: [
        {name: "home-page", kind: "Section", target: "homePage", hasSubPaths: false},
        {name: "wallet", kind: "Section", target: "wallet", hasSubPaths: false},
        {name: "browser", kind: "Section", target: "browser", hasSubPaths: false},
        {name: "settings", kind: "Section", target: "profileSettings", hasSubPaths: true},
        {name: "chats", kind: "Chats", target: "", hasSubPaths: false},
        {name: "ac", kind: "ActivityCenter", target: "", hasSubPaths: false},
        {name: "contact-requests", kind: "ContactRequests", target: "", hasSubPaths: false},
        {name: "send", kind: "Action", target: "send", hasSubPaths: false},
        {name: "swap", kind: "Action", target: "swap", hasSubPaths: false},
        {name: "unknown-action", kind: "Action", target: "teleport", hasSubPaths: false},
        {name: "future", kind: "Future", target: "", hasSubPaths: false}
    ]

    // no home page section
    readonly property var sections: [
        {id: "wallet", sectionType: Constants.appSection.wallet, name: "Wallet", icon: "wallet", enabled: true},
        {id: "browser", sectionType: Constants.appSection.browser, name: "Browser", icon: "browser", enabled: true},
        {id: "profileSettings", sectionType: Constants.appSection.profile, name: "Settings", icon: "settings", enabled: true}
    ]

    readonly property var actions: [
        {key: "send", name: "Send", icon: "send", parentPath: "wallet", available: true},
        {key: "swap", name: "Swap", icon: "swap", parentPath: "wallet", available: false}
    ]

    Component {
        id: listModelComponent

        ListModel {}
    }

    Component {
        id: adaptorComponent

        NavigationLinksAdaptor {
            navigationLinks: root.links
            settingsEntriesModel: SettingsEntriesModel {
                showWalletEntries: true
                showBrowserEntries: true
                showBackUpSeed: true
                showSubSubSections: true
            }
            browserEnabled: true
        }
    }

    SignalSpy {
        id: rowsInsertedSpy

        signalName: "rowsInserted"
    }

    TestCase {
        name: "NavigationLinksAdaptor"

        function createAdaptor() {
            const sectionsModel = createTemporaryObject(listModelComponent, root)
            sectionsModel.append(root.sections)
            const actionsModel = createTemporaryObject(listModelComponent, root)
            actionsModel.append(root.actions)
            const adaptor = createTemporaryObject(adaptorComponent, root, {sectionsModel, actionsModel})
            verify(adaptor)
            return adaptor
        }

        function row(adaptor, key) {
            return SQUtils.ModelUtils.getByKey(adaptor.model, "key", key)
        }

        function test_everyLinkAndSettingsSubsectionIsListed() {
            const adaptor = createAdaptor()
            compare(adaptor.model.ModelCount.count, root.links.length + 4)
            for (const key of ["settings/profile", "settings/password", "settings/keycard", "settings/notifications"])
                verify(!!row(adaptor, key), key)
        }

        function test_sectionTakesItsDataFromTheSectionsModel() {
            const wallet = row(createAdaptor(), "wallet")
            compare(wallet.link, "status-app://wallet")
            compare(wallet.webLink, "https://status.app/wallet")
            compare(wallet.name, "Wallet")
            compare(wallet.icon, "wallet")
            compare(wallet.parentPath, "")
            compare(wallet.available, true)
        }

        function test_missingSectionIsUnavailable() {
            const homePage = row(createAdaptor(), "home-page")
            compare(homePage.available, false)
            compare(homePage.name, "")
        }

        function test_disabledSectionIsUnavailable() {
            const adaptor = createAdaptor()
            compare(row(adaptor, "wallet").available, true)
            adaptor.sectionsModel.setProperty(0, "enabled", false)
            tryVerify(() => !row(adaptor, "wallet").available)
        }

        function test_browserFollowsItsFlag() {
            const adaptor = createAdaptor()
            compare(row(adaptor, "browser").available, true)
            adaptor.browserEnabled = false
            tryVerify(() => !row(adaptor, "browser").available)
        }

        function test_settingsSubsectionTakesItsDataFromTheSettingsEntries() {
            const adaptor = createAdaptor()
            const keycard = row(adaptor, "settings/keycard")
            compare(keycard.link, "status-app://settings/keycard")
            compare(keycard.name, adaptor.settingsEntriesModel.getNameForSubsection(Constants.settingsSubsection.keycardNew))
            compare(keycard.icon, "keycard")
            compare(keycard.parentPath, "settings")
            compare(keycard.available, true)
        }

        function test_hiddenSettingsEntryIsUnavailableButKeepsItsName() {
            const adaptor = createAdaptor()
            adaptor.settingsEntriesModel.isKeycardEnabled = false
            tryVerify(() => !row(adaptor, "settings/keycard").available)
            verify(row(adaptor, "settings/keycard").name.length > 0)
            compare(row(adaptor, "settings/profile").available, true)
        }

        function test_settingsSubsectionNeedsTheSettingsSection() {
            const adaptor = createAdaptor()
            adaptor.sectionsModel.setProperty(2, "enabled", false)
            tryVerify(() => !row(adaptor, "settings").available)
            compare(row(adaptor, "settings/profile").available, false)
        }

        function test_actionTakesItsDataFromTheActionsModel() {
            const adaptor = createAdaptor()
            const send = row(adaptor, "send")
            compare(send.name, "Send")
            compare(send.icon, "send")
            compare(send.parentPath, "wallet")
            compare(send.available, true)
            compare(row(adaptor, "swap").available, false)

            adaptor.actionsModel.setProperty(1, "available", true)
            tryVerify(() => row(adaptor, "swap").available)
        }

        function test_whatTheUiDoesNotKnowIsUnavailable() {
            const adaptor = createAdaptor()
            compare(row(adaptor, "unknown-action").available, false)
            compare(row(adaptor, "future").available, false)
        }

        function test_placesWithoutASectionAreAlwaysAvailable() {
            const adaptor = createAdaptor()
            for (const key of ["chats", "ac", "contact-requests"]) {
                const place = row(adaptor, key)
                compare(place.available, true, key)
                verify(place.name.length > 0, key)
                verify(place.icon.length > 0, key)
            }
        }

        function test_rowsStayWhenASettingsEntryOnlyChangesItsText() {
            const adaptor = createAdaptor()
            rowsInsertedSpy.target = adaptor.model
            rowsInsertedSpy.clear()
            verify(rowsInsertedSpy.valid)
            adaptor.settingsEntriesModel.backUpSeedBadgeCount = 1
            wait(50)
            compare(rowsInsertedSpy.count, 0)
        }
    }
}
