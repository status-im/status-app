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
    }
}
