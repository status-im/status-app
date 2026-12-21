import QtQuick
import QtTest

import shared.views.profile

Item {
    id: root
    width: 1200
    height: 680

    Component {
        id: dialogComponent

        ShareProfileDialog {
            isCurrentUser: false
            publicKey: ""
            qrCode: ""
            linkToProfile: "https://status.app/u/example"
            emojiHash: ["😀", "😃", "😄", "😁", "😆", "😅", "😂", "🙂", "😉", "😊", "😇", "😍", "🙃", "😎"]
            colorId: 0
            displayName: "Test contact"
            usesDefaultName: false
            largeImage: ""
        }
    }

    TestCase {
        name: "ShareProfileDialog"
        when: windowShown

        function verifyLayout(dialog, width, height) {
            root.width = width
            root.height = height
            tryCompare(dialog.parent, "width", width)
            tryCompare(dialog.parent, "height", height)

            const qr = findChild(dialog, "profileQRCodeImage")
            const link = findChild(dialog, "profileLinkInput")
            const hash = findChild(dialog, "emojiHashInput")
            const emojis = findChild(hash, "profileEmojiHash")
            const copyButton = findChild(hash, "profileEmojiHashCopyButton")
            const scrollView = dialog.contentChildren[0]

            verify(emojis.oneRow)
            tryVerify(() => {
                const qrPosition = qr.mapToItem(scrollView, 0, 0)
                const linkPosition = link.mapToItem(scrollView, 0, 0)
                const hashPosition = hash.mapToItem(scrollView, 0, 0)
                const landscape = width >= height

                return qr.width > 0 && qr.width === qr.height
                        && (landscape ? linkPosition.x > qrPosition.x + qr.width
                                      : Math.abs(qrPosition.x + qr.width / 2 - scrollView.width / 2) < 1
                                        && linkPosition.y > qrPosition.y + qr.height)
                        && hashPosition.x === linkPosition.x && hashPosition.y > linkPosition.y + link.height
                        && hash.width >= hash.implicitWidth
                        && emojis.mapToItem(hash, emojis.width, 0).x <= copyButton.mapToItem(hash, 0, 0).x
                        && copyButton.mapToItem(hash, copyButton.width, 0).x <= hash.width
                        && hashPosition.x + hash.width <= scrollView.width
                        && hashPosition.y + hash.height <= scrollView.height
                        && scrollView.contentHeight <= scrollView.availableHeight
                        && scrollView.contentWidth <= scrollView.availableWidth
            })
        }

        function test_contentFitsWhenWindowChangesSize() {
            const dialog = createTemporaryObject(dialogComponent, root)
            verify(dialog)
            dialog.open()
            tryCompare(dialog, "opened", true)

            verifyLayout(dialog, 1200, 680)
            verifyLayout(dialog, 681, 680)
            verifyLayout(dialog, 680, 681)
            verifyLayout(dialog, 751, 752)
            verifyLayout(dialog, 753, 754)
            verifyLayout(dialog, 568, 320)
            verifyLayout(dialog, 390, 844)
            verifyLayout(dialog, 360, 640)
            verifyLayout(dialog, 320, 568)
            verifyLayout(dialog, 1200, 680)
        }

        function openDialog(props = {}) {
            const dialog = createTemporaryObject(dialogComponent, root, props)
            dialog.open()
            tryCompare(dialog, "opened", true)
            return dialog
        }

        function cleanup() {
            root.width = 1200
            root.height = 680
        }

        function test_sharesTheLinkAndTheEmojiHashByDefault() {
            const dialog = openDialog()
            compare(dialog.title, "Test contact's profile")
            compare(dialog.fullScreenSheet, false)
            compare(dialog.header.headline.title, dialog.title)
            verify(dialog.header.showDivider)

            verify(findChild(dialog, "profileQRCodeImage").visible)
            verify(findChild(dialog, "profileLinkInput").visible)
            verify(findChild(dialog, "emojiHashInput").visible)
        }

        function test_codeOnlyShowsNothingButTheCodeAndTheCloseButton() {
            const dialog = openDialog({ qrCodeOnly: true })
            compare(dialog.title, "")
            compare(dialog.width, 360)
            compare(dialog.fullScreenSheet, true)
            verify(!dialog.header.showDivider)

            const code = findChild(dialog, "profileQRCodeImage")
            verify(code.visible)
            tryCompare(code, "width", 328)
            compare(code.height, 328)
            const user = findChild(dialog, "profileQRCodeUserImage")
            compare(user.imageWidth, 112)
            compare(user.imageHeight, 112)
            verify(!findChild(dialog, "profileLinkInput").visible)
            verify(!findChild(dialog, "emojiHashInput").visible)
        }

        function test_codeOnlySitsInTheMiddleOfAPhoneSheet_data() {
            return [
                { tag: "phone", width: 390, height: 844 },
                { tag: "barely taller than wide", width: 600, height: 680 }
            ]
        }

        function test_codeOnlySitsInTheMiddleOfAPhoneSheet(data) {
            root.width = data.width
            root.height = data.height
            const dialog = openDialog({ qrCodeOnly: true })
            tryCompare(dialog, "bottomSheet", true)
            tryCompare(dialog, "height", data.height)

            const code = findChild(dialog, "profileQRCodeImage")
            const area = dialog.contentItem
            tryVerify(() => Math.abs(code.mapToItem(area, 0, code.height / 2).y - area.height / 2) <= 1)
            const rect = code.mapToItem(area, 0, 0, code.width, code.height)
            verify(rect.y >= 0, "cut off at the top")
            verify(rect.y + rect.height <= area.height, "cut off at the bottom")
        }

        function test_closeButtonCloses_data() {
            return [
                { tag: "all", qrCodeOnly: false },
                { tag: "code only", qrCodeOnly: true }
            ]
        }

        function test_closeButtonCloses(data) {
            const dialog = openDialog({ qrCodeOnly: data.qrCodeOnly })
            const closeButton = dialog.header.actions.closeButton
            verify(closeButton.visible)
            mouseClick(closeButton)
            tryCompare(dialog, "opened", false)
        }
    }
}
