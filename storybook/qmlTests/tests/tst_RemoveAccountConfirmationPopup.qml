import QtQuick
import QtTest

import shared.popups

import utils

Item {
    id: root

    width: 1024
    height: 768

    Component {
        id: componentUnderTest

        RemoveAccountConfirmationPopup {
            accountType: Constants.generatedWalletType
            accountName: "acc1"
            accountAddress: "0x7F47C2e18a4BBf5487E6fb082eC2D9Ab0E6d7240"
            accountDerivationPath: "m/44'/60'/0'/0/1"
            emoji: ""
            color: "red"
        }
    }

    TestCase {
        name: "RemoveAccountConfirmationPopup"
        when: windowShown

        function test_checkboxUncheckedOnReopen() {
            const popup = createTemporaryObject(componentUnderTest, root)
            popup.open()
            tryCompare(popup, "opened", true)

            const checkbox = findChild(popup.contentItem, "RemoveAccountPopup-HavePenPaper")
            const confirmButton = findChild(popup.footer, "RemoveAccountPopup-ConfirmButton")
            verify(!!checkbox)
            verify(!!confirmButton)

            mouseClick(checkbox)
            verify(checkbox.checked)
            verify(confirmButton.enabled)

            popup.close()
            tryCompare(popup, "visible", false)

            popup.accountName = "acc2"
            popup.open()
            tryCompare(popup, "opened", true)

            verify(!checkbox.checked)
            verify(!confirmButton.enabled)
        }
    }
}
