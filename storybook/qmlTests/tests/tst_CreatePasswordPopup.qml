import QtQuick
import QtTest
import QtQuick.Controls

import shared.popups

Item {
    id: root
    width: 800
    height: 900

    Component {
        id: popupComponent

        CreatePasswordPopup {
            parent: root
            passwordStrengthScoreFunction: (password) => 4
            stayLoggedInAvailable: true
            biometricsAvailable: true
        }
    }

    SignalSpy {
        id: submittedSpy
        signalName: "submitted"
    }

    TestCase {
        name: "CreatePasswordPopup"
        when: windowShown

        readonly property string validPassword: "ValidPass1!"

        function cleanup() {
            submittedSpy.target = null
            submittedSpy.clear()
        }

        function createPopup(props) {
            const popup = createTemporaryObject(popupComponent, root, props || {})
            verify(!!popup)
            popup.open()
            tryCompare(popup, "opened", true)
            submittedSpy.target = popup
            return popup
        }

        function enterPassword(popup, password, confirmation) {
            findChild(popup, "passwordViewNewPassword").text = password
            findChild(popup, "passwordViewNewPasswordConfirm").text = confirmation ?? password
        }

        function confirmButton(popup) {
            return findChild(popup, "createPasswordConfirmButton")
        }

        function test_defaultTitle() {
            const popup = createPopup()
            compare(popup.title, qsTr("Create password for this profile"))
        }

        function test_customTitle() {
            const popup = createPopup({ title: "Set password to copy address" })
            compare(popup.title, "Set password to copy address")
        }

        function test_noCurrentPasswordAsked() {
            const popup = createPopup()
            compare(findChild(popup, "passwordViewCurrentPassword").visible, false)
            verify(findChild(popup, "passwordViewNewPassword").visible)
            verify(findChild(popup, "passwordViewNewPasswordConfirm").visible)
            verify(findChild(popup, "passwordStrengthIndicator").visible)
        }

        function test_introWithInfo() {
            const popup = createPopup()
            compare(findChild(popup, "createPasswordIntroText").text, qsTr("Can’t be recovered"))
            const info = findChild(popup, "createPasswordInfoButton")
            verify(info.visible)
            compare(info.tooltip.text, qsTr("Your password is local to this device. Status doesn't know it and cannot recover or reset it"))
        }

        // One line above the first field: the intro on the left, the length hint on the right
        function test_introSharesTheLengthHintRow() {
            const popup = createPopup()
            const intro = findChild(popup, "createPasswordIntroText")
            const hint = findChild(popup, "passwordViewMinCharsText")
            const field = findChild(popup, "passwordViewNewPassword")
            compare(hint.text, "≥10")
            const introBox = intro.mapToItem(popup.contentItem, 0, 0)
            const hintBox = hint.mapToItem(popup.contentItem, 0, 0)
            compare(introBox.y + intro.height / 2, hintBox.y + hint.height / 2)
            verify(introBox.x + intro.width < hintBox.x)
            verify(hintBox.y + hint.height <= field.mapToItem(popup.contentItem, 0, 0).y)
        }

        function test_togglesOnByDefault() {
            const popup = createPopup()
            verify(findChild(popup, "stayLoggedInSwitch").checked)
            verify(findChild(popup, "biometricsSwitch").checked)
        }

        function test_togglesHiddenWhenUnavailable() {
            const popup = createPopup({ stayLoggedInAvailable: false, biometricsAvailable: false })
            compare(findChild(popup, "stayLoggedInSection").visible, false)
            compare(findChild(popup, "biometricsSection").visible, false)
        }

        function test_confirmNeedsMatchingPasswords() {
            const popup = createPopup()
            compare(confirmButton(popup).enabled, false)
            enterPassword(popup, validPassword, "Different1!")
            compare(confirmButton(popup).enabled, false)
            enterPassword(popup, validPassword)
            compare(confirmButton(popup).enabled, true)
        }

        function test_submitsPasswordAndToggles_data() {
            return [
                { tag: "both on", clickStay: false, clickBio: false, stay: true, bio: true },
                { tag: "stay off", clickStay: true, clickBio: false, stay: false, bio: true },
                { tag: "biometrics off", clickStay: false, clickBio: true, stay: true, bio: false },
            ]
        }
        function test_submitsPasswordAndToggles(data) {
            const popup = createPopup()
            if (data.clickStay)
                mouseClick(findChild(popup, "stayLoggedInSwitch"))
            if (data.clickBio)
                mouseClick(findChild(popup, "biometricsSwitch"))
            enterPassword(popup, validPassword)
            mouseClick(confirmButton(popup))

            compare(submittedSpy.count, 1)
            compare(submittedSpy.signalArguments[0][0], validPassword)
            compare(submittedSpy.signalArguments[0][1], data.stay)
            compare(submittedSpy.signalArguments[0][2], data.bio)
        }

        function test_unavailableTogglesSubmitOff() {
            const popup = createPopup({ stayLoggedInAvailable: false, biometricsAvailable: false })
            enterPassword(popup, validPassword)
            mouseClick(confirmButton(popup))

            compare(submittedSpy.count, 1)
            compare(submittedSpy.signalArguments[0][1], false)
            compare(submittedSpy.signalArguments[0][2], false)
        }

        // The fields carry no labels, only placeholders
        function test_fieldsUsePlaceholders() {
            const popup = createPopup()
            const form = findChild(popup, "createPasswordForm")
            compare(form.fieldLabelsVisible, false)
            compare(findChild(popup, "passwordViewNewPassword").placeholderText, qsTr("Type password"))
            compare(findChild(popup, "passwordViewNewPasswordConfirm").placeholderText, qsTr("Repeat password"))
            compare(confirmButton(popup).text, qsTr("Confirm"))
        }

        function test_cancelButtonCloses() {
            const popup = createPopup()
            const cancel = findChild(popup, "createPasswordCancelButton")
            compare(cancel.text, qsTr("Cancel"))
            // Side by side, Cancel first
            compare(cancel.parent, confirmButton(popup).parent)
            verify(cancel.x < confirmButton(popup).x)
            mouseClick(cancel)
            tryCompare(popup, "opened", false)
            compare(submittedSpy.count, 0)
        }

        function test_loadingBlocksSubmitAndClose() {
            const popup = createPopup()
            enterPassword(popup, validPassword)
            popup.loading = true
            compare(confirmButton(popup).interactive, false)
            compare(findChild(popup, "createPasswordCancelButton").enabled, false)
            compare(popup.closePolicy, Popup.NoAutoClose)
        }

        // The header close button goes through closeHandler
        function test_cannotBeClosedWhileLoading() {
            const popup = createPopup()
            popup.loading = true
            popup.closeHandler()
            verify(popup.opened)

            popup.loading = false
            popup.closeHandler()
            tryCompare(popup, "opened", false)
        }

        function test_errorShown() {
            const popup = createPopup()
            popup.errorText = "failed"
            const error = findChild(popup, "createPasswordErrorText")
            verify(error.visible)
            compare(error.text, "failed")
        }

        // A touch never raises a tooltip
        function test_introInfoShownOnTap_data() {
            return [
                { tag: "touch", onTap: true },
                { tag: "pointer", onTap: false },
            ]
        }
        function test_introInfoShownOnTap(data) {
            const popup = createPopup()
            const form = findChild(popup, "createPasswordForm")
            form.introInfoShownOnTap = data.onTap
            const info = findChild(popup, "createPasswordInfoButton")
            mouseClick(info)
            tryCompare(info.tooltip, "opened", data.onTap)
            if (!data.onTap)
                return
            // Dismissed by a press outside, then tapped again
            mouseClick(popup.contentItem, 2, 2)
            tryCompare(info.tooltip, "opened", false)
            mouseClick(info)
            tryCompare(info.tooltip, "opened", true)
        }

        // A tablet with a mouse: hover keeps working after a tap
        function test_introInfoHoverAfterTap() {
            const popup = createPopup()
            findChild(popup, "createPasswordForm").introInfoShownOnTap = true
            const info = findChild(popup, "createPasswordInfoButton")
            mouseClick(info)
            tryCompare(info.tooltip, "opened", true)
            mouseClick(popup.contentItem, 2, 2)
            tryCompare(info.tooltip, "opened", false)

            mouseMove(info, info.width / 2, info.height / 2)
            tryCompare(info.tooltip, "opened", true)
            mouseMove(popup.contentItem, 2, 2)
            tryCompare(info.tooltip, "opened", false)
        }

        // In portrait it fills the window while the keyboard is up, its header below the status bar;
        // without the keyboard it fits its content, so the buttons follow the form
        function test_fullHeightOnlyWithKeyboard() {
            const window = root.Window.window
            const size = Qt.size(window.width, window.height)
            window.width = 412
            window.height = 880
            // The status bar is there before the popup opens
            const statusBar = 40
            root.Overlay.overlay.SafeArea.additionalMargins.top = statusBar
            const popup = createPopup({ keyboardVisible: false })
            const overlay = popup.parent
            tryVerify(() => popup.bottomSheet)
            tryVerify(() => popup.height < overlay.Window.height / 2 + 200)
            const confirm = confirmButton(popup)
            tryCompare(popup, "y", overlay.Window.height - popup.height)

            popup.keyboardVisible = true
            overlay.SafeArea.additionalMargins.bottom = 330
            tryCompare(popup, "height", overlay.Window.height)
            tryCompare(popup, "y", 0)
            const close = findChild(popup.header, "headerActionsCloseButton")
            tryVerify(() => close.mapToItem(overlay, 0, 0).y >= statusBar)
            tryVerify(() => confirm.mapToItem(overlay, 0, confirm.height).y <= overlay.Window.height - 330)

            popup.keyboardVisible = false
            overlay.SafeArea.additionalMargins.bottom = 0
            tryVerify(() => popup.height < overlay.Window.height / 2 + 200)
            tryCompare(popup, "y", overlay.Window.height - popup.height)

            overlay.SafeArea.additionalMargins.top = 0
            window.width = size.width
            window.height = size.height
        }

        function test_headerCloseButtonCloses() {
            const popup = createPopup()
            mouseClick(findChild(popup.header, "headerActionsCloseButton"))
            tryCompare(popup, "opened", false)
        }

        // The keyboard comes as a bottom safe area on the overlay; the buttons and the first field stay above it
        function test_keyboardKeepsTheFormInView() {
            const popup = createPopup()
            const overlay = popup.parent
            const keyboard = 330
            overlay.SafeArea.additionalMargins.bottom = keyboard
            const confirm = confirmButton(popup)
            const field = findChild(popup, "passwordViewNewPassword")
            const keyboardTop = overlay.height - keyboard
            tryVerify(() => confirm.mapToItem(overlay, 0, confirm.height).y <= keyboardTop)
            verify(field.mapToItem(overlay, 0, field.height).y <= keyboardTop)
            verify(field.mapToItem(overlay, 0, 0).y >= 0)
            overlay.SafeArea.additionalMargins.bottom = 0
        }

        // With the keyboard open the error at the end of the content is out of view
        function test_errorScrolledIntoView() {
            const popup = createPopup()
            // As the on-screen keyboard does
            popup.footer.bottomPadding = 400
            const scrollView = findChild(popup, "createPasswordScrollView")
            tryVerify(() => scrollView.flickable.contentHeight > scrollView.height)

            popup.errorText = "failed"
            const error = findChild(popup, "createPasswordErrorText")
            tryVerify(() => {
                const bottom = error.mapToItem(scrollView, 0, error.height).y
                return error.visible && bottom <= scrollView.height + 1
            })
        }
    }
}
