import QtQuick
import QtTest

import AppLayouts.Profile.helpers
import StatusQ.Core.Utils as SQUtils
import utils

Item {
    id: root

    Component {
        id: modelComponent

        SettingsEntriesModel {
            showWalletEntries: true
            showBrowserEntries: true
            showBackUpSeed: true
            showSubSubSections: true
        }
    }

    TestCase {
        name: "SettingsEntriesModelLinkKeys"

        function test_syncingEntryHasNoBadge() {
            const model = createTemporaryObject(modelComponent, root, { messagingBadgeCount: 4 })
            compare(SQUtils.ModelUtils.getByKey(model, "subsection", Constants.settingsSubsection.syncingSettings, "badgeCount"), 0)
            compare(SQUtils.ModelUtils.getByKey(model, "subsection", Constants.settingsSubsection.messaging, "badgeCount"), 4)
        }

        function test_linkKeyOpensItsSubsection_data() {
            return [
                {tag: "profile", subsection: Constants.settingsSubsection.profile},
                {tag: "password", subsection: Constants.settingsSubsection.password},
                {tag: "keycard", subsection: Constants.settingsSubsection.keycardNew},
                {tag: "notifications", subsection: Constants.settingsSubsection.notifications}
            ]
        }

        function test_linkKeyOpensItsSubsection(data) {
            const model = createTemporaryObject(modelComponent, root)
            compare(model.subsectionForLinkKey(data.tag), data.subsection)
        }

        function test_unknownLinkKeyHasNoSubsection_data() {
            return [{tag: "nowhere"}, {tag: ""}, {tag: "Keycard"}, {tag: "keycardNew"}]
        }

        function test_unknownLinkKeyHasNoSubsection(data) {
            const model = createTemporaryObject(modelComponent, root)
            compare(model.subsectionForLinkKey(data.tag), -1)
        }

        function test_hiddenEntryHasNoSubsection() {
            const model = createTemporaryObject(modelComponent, root,
                                                {isKeycardEnabled: false, showPassword: false})
            compare(model.subsectionForLinkKey("keycard"), -1)
            compare(model.subsectionForLinkKey("password"), -1)
            compare(model.subsectionForLinkKey("profile"), Constants.settingsSubsection.profile)
        }

        function test_entryBecomesAvailableWhenShown() {
            const model = createTemporaryObject(modelComponent, root, {isKeycardEnabled: false})
            compare(model.subsectionForLinkKey("keycard"), -1)
            model.isKeycardEnabled = true
            tryVerify(() => model.subsectionForLinkKey("keycard") === Constants.settingsSubsection.keycardNew)
        }
    }
}
