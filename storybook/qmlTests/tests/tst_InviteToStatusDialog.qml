import QtQuick
import QtTest

import StatusQ
import StatusQ.Core.Theme

import AppLayouts.Profile.popups

Item {
    id: root

    width: 800
    height: 700

    readonly property string compressedKey: "zQ3shwQPhRuDJSjVGVBnTjCdgXy5i9WQaeVPdGJD6yTarJQSj"
    readonly property string link: "https://status.app/u/G10A4B0JdgwyRww90WXtnP1oNH1ZLQNM0yX0Ja9YyAMjrqSZIYINOHCbFhrnKRAcPGStPxCMJDSZlGCKzmZrJcimHY8BbcXlORrElv#zQ3shwQPhRuDJSjVGVBnTjCdgXy5i9WQaeVPdGJD6yTarJQSj"

    Component {
        id: dialogComponent

        InviteToStatusDialog {
            compressedKey: root.compressedKey
            linkToProfile: root.link
        }
    }

    SignalSpy {
        id: qrSpy
        signalName: "qrCodeRequested"
    }

    TestCase {
        name: "InviteToStatusDialog"
        when: windowShown

        function openDialog(props = {}) {
            const dialog = createTemporaryObject(dialogComponent, root, props)
            qrSpy.target = dialog
            qrSpy.clear()
            dialog.open()
            tryCompare(dialog, "opened", true)
            return dialog
        }

        function cleanup() {
            qrSpy.target = null
        }

        function panelButtons(dialog, propertyName) {
            const found = []
            const visit = item => {
                if (item[propertyName] !== undefined)
                    found.push(item)
                for (const child of item.children)
                    visit(child)
            }
            visit(findChild(dialog, "chatKeyLinkInfoPanel"))
            compare(found.length, 2)
            return found
        }

        function shareButtons(dialog) {
            return panelButtons(dialog, "textToShare")
        }

        function copyButtons(dialog) {
            return panelButtons(dialog, "textToCopy")
        }

        function test_showsTheChatKeyAndLinkPanel_data() {
            return [{ tag: "desktop", isMobile: false }, { tag: "mobile", isMobile: true }]
        }

        function test_showsTheChatKeyAndLinkPanel(data) {
            const dialog = openDialog({ isMobile: data.isMobile })
            compare(dialog.title, "Invite to Status")
            compare(dialog.width, 360)

            const panel = findChild(dialog, "chatKeyLinkInfoPanel")
            verify(panel.visible)
            compare(panel.compressedKey, root.compressedKey)
            compare(panel.linkToProfile, root.link)
            compare(panel.isMobile, data.isMobile)
            compare(panel.width, dialog.availableWidth)
            for (const button of shareButtons(dialog))
                compare(button.visible, data.isMobile)
        }

        function test_shareSendsTheInvitationText() {
            const dialog = openDialog({ isMobile: true })
            const [keyButton, linkButton] = shareButtons(dialog)
            compare(keyButton.textToShare,
                    "Join me on Status for private, end-to-end encrypted chats on a decentralised messaging network "
                    + "run by its users, with no specific relay operators or centralised message routing. "
                    + "No ads, no tracking, no data collection."
                    + "\n\nUse my chat key to find and connect with me:\n\n" + root.compressedKey
                    + "\n\nDownload Status at https://status.app")
            compare(linkButton.textToShare,
                    "Join me on Status for private, end-to-end encrypted chats on a decentralised messaging network "
                    + "run by its users, with no specific relay operators or centralised message routing. "
                    + "No ads, no tracking, no data collection."
                    + "\n\nUse my profile link to download Status and connect with me: " + root.link)
        }

        function test_chatKeyTipStaysUpLongerAfterATap_data() {
            return [
                { tag: "tap", shownOnTap: true, timeout: 6000 },
                { tag: "hover", shownOnTap: false, timeout: -1 },
            ]
        }

        function test_chatKeyTipStaysUpLongerAfterATap(data) {
            const dialog = openDialog()
            const button = findChild(dialog, "chatKeyInfoButton")
            button.shownOnTap = data.shownOnTap
            compare(button.tooltip.timeout, data.timeout)
        }

        function test_spacingIgnoresThePaddingFactor() {
            const window = root.Window.window
            window.Theme.padding = Theme.defaultPadding * ThemeUtils.paddingFactorXXS
            const dialog = openDialog()
            const padding = dialog.contentItem.Theme.padding
            window.Theme.padding = undefined
            compare(padding, Theme.defaultPadding)
        }

        function test_desktopCopyPutsTheChatKeyAndProfileLinkOnTheClipboard() {
            const dialog = openDialog({ isMobile: false })
            const [keyButton, linkButton] = copyButtons(dialog)
            verify(keyButton.visible)
            verify(linkButton.visible)

            ClipboardUtils.setText("before")
            mouseClick(keyButton)
            compare(ClipboardUtils.text, root.compressedKey)

            ClipboardUtils.setText("before")
            mouseClick(linkButton)
            compare(ClipboardUtils.text, root.link)
        }

        function test_qrRequestKeepsTheDialogOpen() {
            const dialog = openDialog()
            findChild(dialog, "chatKeyLinkInfoPanel").showMyQrCodeRequested()
            compare(qrSpy.count, 1)
            compare(dialog.opened, true)
        }

        function test_closeButtonCloses() {
            const dialog = openDialog()
            mouseClick(findChild(dialog, "headerActionsCloseButton"))
            tryCompare(dialog, "opened", false)
        }
    }
}
