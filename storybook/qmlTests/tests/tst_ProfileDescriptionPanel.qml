import QtQuick
import QtTest

import AppLayouts.Profile.panels
import shared.stores
import shared.validators

Item {
    id: root

    width: 500
    height: 400

    Component {
        id: panelComponent

        ProfileDescriptionPanel {
            width: root.width

            property var checkedNames: []

            savedDisplayName: "Saved Name"
            displayName.text: savedDisplayName
            displayName.validators: validators.validators
            checkDisplayNameDuplicate: name => {
                checkedNames.push(name)
                return name === "Taken Name"
            }

            DisplayNameValidators {
                id: validators
                utilsStore: UtilsStore {
                    function isAlias(name) { return false }
                }
            }
        }
    }

    TestCase {
        name: "ProfileDescriptionPanel"
        when: windowShown

        function test_invalidEditStaysInvalidAfterDebounce() {
            const panel = createTemporaryObject(panelComponent, root)
            verify(panel)
            verify(panel.displayNameValid)

            panel.displayName.text = "Valid Name"
            verify(panel.displayName.valid)
            verify(!panel.displayNameValid)

            panel.displayName.text = "Valid Name!"
            verify(!panel.displayName.valid)
            verify(!panel.displayNameValid)
            wait(650)
            verify(!panel.displayNameValid)
            compare(panel.checkedNames, [])

            panel.displayName.text = "Valid Name"
            tryCompare(panel, "displayNameValid", true)
            compare(panel.checkedNames, ["Valid Name"])
        }

        function test_duplicateResultOnlyAppliesToCurrentEdit() {
            const panel = createTemporaryObject(panelComponent, root)
            verify(panel)

            panel.displayName.text = "Old Edit"
            panel.displayName.text = "Taken Name"
            tryVerify(() => panel.checkedNames.length > 0)
            compare(panel.checkedNames, ["Taken Name"])
            verify(!panel.displayNameValid)

            panel.displayName.text = panel.savedDisplayName
            verify(panel.displayNameValid)
        }

        function test_clearingAnExistingNameIsAnInvalidEdit() {
            const panel = createTemporaryObject(panelComponent, root)
            verify(panel)
            panel.displayName.text = ""
            verify(!panel.displayNameValid)
        }

        function test_unchangedBlankNameAllowsOtherEdits() {
            const panel = createTemporaryObject(panelComponent, root, { savedDisplayName: "" })
            verify(panel)
            panel.bio.text = "New bio"
            verify(panel.displayNameValid)
            compare(panel.checkedNames, [])
        }
    }
}
