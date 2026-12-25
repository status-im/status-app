import QtQuick
import QtTest

import StatusQ.Core.Theme

import shared.controls
import utils

// The status menu is built when the button is clicked and destroyed when it closes.
Item {
    id: root

    width: 600
    height: 600

    Component {
        id: buttonComponent

        ProfileButton {
            x: 20
            y: 500
            name: "Alice"
            usesDefaultName: false
            pubKey: "0x04abc"
            compressedPubKey: "zQ3abc"
            iconSource: ""
            colorId: 1
            currentUserStatus: Constants.currentUserStatus.automatic
            getEmojiHashFn: pubKey => []
            getLinkToProfileFn: pubKey => "https://status.app/u/" + pubKey
        }
    }

    Component {
        id: signalSpy
        SignalSpy {}
    }

    TestCase {
        name: "ProfileButton"
        when: windowShown

        property var menu: null  // a var drops to null when its object is destroyed

        function menuOf(button) {
            return findChild(button, "userStatusContextMenu")
        }

        function test_menuIsNotBuiltBeforeTheFirstClick() {
            const button = createTemporaryObject(buttonComponent, root)
            verify(!menuOf(button))
        }

        function test_clickBuildsAndOpensTheMenu() {
            const button = createTemporaryObject(buttonComponent, root)
            mouseClick(button)

            const menu = menuOf(button)
            verify(!!menu)
            tryCompare(menu, "opened", true)
            compare(menu.name, "Alice")
        }

        function test_avatarWithoutPicture_data() {
            return [
                { tag: "one word name", name: "Alice", usesDefaultName: false, initials: "A" },
                { tag: "two word name", name: "Alice Smith", usesDefaultName: false, initials: "AS" },
                { tag: "generated name", name: "Wobbly Calm Otter", usesDefaultName: true, initials: "" }
            ]
        }

        function test_avatarWithoutPicture(data) {
            const button = createTemporaryObject(buttonComponent, root,
                                                 { name: data.name, usesDefaultName: data.usesDefaultName })
            mouseClick(button)
            const menu = menuOf(button)
            tryCompare(menu, "opened", true)

            for (const avatar of [button.identicon, findChild(menu, "userStatusImage")]) {
                verify(!!avatar)
                const letters = findChild(avatar, "statusSmartIdenticonLetter")
                compare(!!letters, !data.usesDefaultName)
                compare(letters ? letters.identiconText.text : "", data.initials)
            }
        }

        function test_closeDestroysTheMenu() {
            const button = createTemporaryObject(buttonComponent, root)
            mouseClick(button)
            menu = menuOf(button)
            tryCompare(menu, "opened", true)

            mouseClick(button)
            tryVerify(() => menu === null)
            verify(!menuOf(button))
        }

        function test_menuRequestsReachTheButton() {
            const button = createTemporaryObject(buttonComponent, root)
            const spy = signalSpy.createObject(root, { target: button, signalName: "settingsRequested" })
            mouseClick(button)
            const menu = menuOf(button)
            tryCompare(menu, "opened", true)

            menu.settingsRequested()

            compare(spy.count, 1)
        }
    
        function test_attentionDotHiddenByDefault() {
            const button = createTemporaryObject(buttonComponent, root, { passwordSetupAvailable: true })
            compare(findChild(button, "profileAttentionDot").visible, false)
            compare(button.Accessible.description, "")
        }

        function test_attentionDotNeedsPasswordSetup() {
            const button = createTemporaryObject(buttonComponent, root, { passwordSetupHighlighted: true })
            compare(findChild(button, "profileAttentionDot").visible, false)
        }

        function test_attentionDotSitsTopRight() {
            const button = createTemporaryObject(buttonComponent, root,
                                                 { passwordSetupAvailable: true, passwordSetupHighlighted: true })
            const dot = findChild(button, "profileAttentionDot")
            verify(dot.visible)
            compare(dot.color, Theme.palette.warningColor1)
            verify(button.Accessible.description !== "")

            const center = dot.mapToItem(button, dot.width / 2, dot.height / 2)
            verify(center.x > button.width / 2)
            verify(center.y < button.height / 2)
        }

        function test_highlightReachesMenuPasswordSection() {
            const button = createTemporaryObject(buttonComponent, root, { passwordSetupAvailable: true })
            mouseClick(button)
            const menu = menuOf(button)
            tryCompare(menu, "opened", true)
            compare(menu.passwordSetupHighlighted, false)

            button.passwordSetupHighlighted = true
            compare(menu.passwordSetupHighlighted, true)
        }

        function test_attentionDotHiddenWhileLoading() {
            const button = createTemporaryObject(buttonComponent, root,
                                                 { passwordSetupAvailable: true, passwordSetupHighlighted: true, loading: true })
            compare(findChild(button, "profileAttentionDot").visible, false)
        }
    }
}
