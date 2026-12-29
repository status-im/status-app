import QtQuick
import QtTest

import Models
import StatusQ.Core.Theme
import StatusQ.Popups
import shared.popups
import utils

Item {
    id: root
    width: 500
    height: 700

    Component {
        id: menuComponent

        UserStatusContextMenu {
            compressedPubKey: "zxcvdeadbeef"
            emojiHash: []
            name: "Alice"
            headerIcon: ""
            colorId: 0
            usesDefaultName: true
            bio: "Test bio"
            isMobile: false
            currentUserStatus: Constants.currentUserStatus.automatic
            directParent: root
            linkToProfile: Constants.userLinkPrefix + compressedPubKey
        }
    }

    SignalSpy {
        id: viewProfileSpy
        signalName: "viewProfileRequested"
    }

    SignalSpy {
        id: copyLinkSpy
        signalName: "copyLinkRequested"
    }

    SignalSpy {
        id: shareProfileSpy
        signalName: "shareOwnProfileRequested"
    }

    SignalSpy {
        id: settingsSpy
        signalName: "settingsRequested"
    }

    SignalSpy {
        id: statusSpy
        signalName: "setCurrentUserStatusRequested"
    }

    SignalSpy {
        id: signOutSpy
        signalName: "signOutRequested"
    }

    SignalSpy {
        id: quitSpy
        signalName: "quitRequested"
    }

    SignalSpy {
        id: setPasswordSpy
        signalName: "setPasswordRequested"
    }

    SignalSpy {
        id: createOrLoginSpy
        signalName: "createOrLoginRequested"
    }

    TestCase {
        name: "UserStatusContextMenu"
        when: windowShown

        property var menuUnderTest: null

        function cleanup() {
            if (menuUnderTest) {
                menuUnderTest.close()
                menuUnderTest.destroy()
                menuUnderTest = null
            }

            viewProfileSpy.target = null
            copyLinkSpy.target = null
            shareProfileSpy.target = null
            settingsSpy.target = null
            statusSpy.target = null
            signOutSpy.target = null
            quitSpy.target = null
            viewProfileSpy.clear()
            copyLinkSpy.clear()
            shareProfileSpy.clear()
            settingsSpy.clear()
            statusSpy.clear()
            signOutSpy.clear()
            setPasswordSpy.target = null
            setPasswordSpy.clear()
            createOrLoginSpy.target = null
            createOrLoginSpy.clear()
            quitSpy.clear()
        }

        function createMenu(props) {
            menuUnderTest = createTemporaryObject(menuComponent, root, props || {})
            verify(!!menuUnderTest, "Component exists")
            menuUnderTest.open()
            tryCompare(menuUnderTest, "opened", true)
            return menuUnderTest
        }

        function findAction(menu, objectName) {
            return findChild(menu, objectName)
        }

        function triggerAction(menu, objectName) {
            const action = findAction(menu, objectName)
            verify(!!action)
            action.action.trigger()
            return action
        }

        function triggerButton(menu, objectName) {
            const button = findAction(menu, objectName)
            verify(!!button)
            button.click()
            return button
        }

        function test_headerIconAndDefaultNameUpdateUserImage() {
            const menu = createMenu({
                headerIcon: "",
                usesDefaultName: true
            })
            const userImage = findChild(menu, "userStatusImage")
            verify(!!userImage, "Object exists")
            compare(userImage.image, "")
            compare(userImage.usesDefaultName, true)
            tryCompare(userImage, "status", Loader.Ready)
            compare(userImage.item.asset.name, "contact")
            compare(userImage.item.asset.isImage, false)

            menu.headerIcon = ModelsData.icons.cryptPunks
            menu.usesDefaultName = false
            tryCompare(userImage, "image", ModelsData.icons.cryptPunks)
            tryCompare(userImage, "usesDefaultName", false)
            tryCompare(userImage.item.asset, "name", ModelsData.icons.cryptPunks)
            tryCompare(userImage.item.asset, "isImage", true)
        }

        function test_viewProfileActionEmitsRequested() {
            const menu = createMenu()
            viewProfileSpy.target = menu
            viewProfileSpy.clear()

            triggerButton(menu, "userStatusViewMyProfileAction")

            tryCompare(viewProfileSpy, "count", 1)
            tryCompare(menu, "opened", false)
        }

        // The chat key's share button, then the profile link's. StatusIcon renames itself, so no objectName
        function shareButtons(panel) {
            const found = []
            const visit = item => {
                if (item.textToShare !== undefined)
                    found.push(item)
                for (const child of item.children)
                    visit(child)
            }
            visit(panel)
            compare(found.length, 2)
            return found
        }

        function test_shareSendsTheInvitationText() {
            const menu = createMenu({ isMobile: true })
            const [keyButton, linkButton] = shareButtons(findChild(menu, "chatKeyLinkInfoPanel"))
            verify(keyButton.visible)
            verify(linkButton.visible)
            const intro = "Join me on Status for private, end-to-end encrypted chats on a decentralised messaging network "
                        + "run by its users, with no specific relay operators or centralised message routing. "
                        + "No ads, no tracking, no data collection."
            compare(keyButton.textToShare,
                    intro + "\n\nUse my chat key to find and connect with me:\n\n" + menu.compressedPubKey
                    + "\n\nDownload Status at https://status.app")
            compare(linkButton.textToShare,
                    intro + "\n\nUse my profile link to download Status and connect with me: " + menu.linkToProfile)
        }

        function test_qrRequestKeepsTheMenuOpen() {
            const menu = createMenu()
            shareProfileSpy.target = menu
            findChild(menu, "chatKeyLinkInfoPanel").showMyQrCodeRequested()
            compare(shareProfileSpy.count, 1)
            compare(menu.opened, true)
        }

        function test_settingsActionEmitsRequested() {
            const menu = createMenu()
            settingsSpy.target = menu
            settingsSpy.clear()

            triggerAction(menu, "userStatusSettingsAction")

            tryCompare(settingsSpy, "count", 1)
            tryCompare(menu, "opened", false)
        }

        function test_statusActionEmitsSelectedStatus() {
            const menu = createMenu()
            statusSpy.target = menu
            statusSpy.clear()

            const userImage = findChild(menu, "userStatusImage")
            verify(!!userImage)
            mouseClick(userImage)

            waitForRendering(menu.contentItem)

            const userStatusPopup = findChild(menu, "userStatusPopup")
            verify(!!userStatusPopup)
            waitForRendering(userStatusPopup.contentItem)
            tryCompare(userStatusPopup, "opened", true)

            const automaticAction = findAction(userStatusPopup, "userStatusMenuAutomaticAction")
            verify(!!automaticAction)
            compare(automaticAction.checked, true)

            triggerButton(menu, "userStatusMenuAlwaysOnlineAction")

            tryCompare(statusSpy, "count", 1)
            compare(statusSpy.signalArguments[0][0], Constants.currentUserStatus.alwaysOnline)
            tryCompare(menu, "opened", true)
        }

        function test_statusActionsReflectCurrentUserStatus_data() {
            return [
                {
                    tag: "unknown",
                    status: Constants.currentUserStatus.unknown,
                    automatic: false,
                    alwaysOnline: false,
                    inactive: false
                },
                {
                    tag: "automatic",
                    status: Constants.currentUserStatus.automatic,
                    automatic: true,
                    alwaysOnline: false,
                    inactive: false
                },
                {
                    tag: "always online",
                    status: Constants.currentUserStatus.alwaysOnline,
                    automatic: false,
                    alwaysOnline: true,
                    inactive: false
                },
                {
                    tag: "inactive",
                    status: Constants.currentUserStatus.inactive,
                    automatic: false,
                    alwaysOnline: false,
                    inactive: true
                }
            ]
        }

        function test_statusActionsReflectCurrentUserStatus(data) {
            const menu = createMenu({ currentUserStatus: data.status })

            compare(findAction(menu, "userStatusMenuAutomaticAction").checked, data.automatic)
            compare(findAction(menu, "userStatusMenuAlwaysOnlineAction").checked, data.alwaysOnline)
            compare(findAction(menu, "userStatusMenuInactiveAction").checked, data.inactive)
        }

        function test_signOutActionEmitsRequested() {
            const menu = createMenu()
            signOutSpy.target = menu
            quitSpy.target = menu

            triggerButton(menu, "userStatusSignOutAction")

            tryCompare(signOutSpy, "count", 1)
            compare(quitSpy.count, 0)
            tryCompare(menu, "opened", false)
        }

        function test_quitActionEmitsRequested() {
            const menu = createMenu()
            signOutSpy.target = menu
            quitSpy.target = menu

            compare(findAction(menu, "userStatusQuitAction").visible, true)
            triggerButton(menu, "userStatusQuitAction")

            tryCompare(quitSpy, "count", 1)
            compare(signOutSpy.count, 0)
            tryCompare(menu, "opened", false)
        }

        function test_quitActionDesktopOnly() {
            const menu = createMenu({ isMobile: true })

            compare(findAction(menu, "userStatusQuitAction").visible, true)
            compare(findAction(menu, "userStatusSignOutAction").visible, true)
        }

        function test_passwordSetupReplacesSignOut() {
            const menu = createMenu({ signOutAvailable: false, passwordSetupAvailable: true })

            compare(findAction(menu, "userStatusSignOutAction").visible, false)
            compare(findAction(menu, "userStatusQuitAction").visible, true)
            const setPassword = findAction(menu, "userStatusSetPasswordAction")
            const createOrLogin = findAction(menu, "userStatusCreateOrLoginAction")
            compare(setPassword.visible, true)
            compare(setPassword.text, qsTr("Set password for this profile"))
            compare(setPassword.icon.name, "password")
            compare(createOrLogin.visible, true)
            compare(createOrLogin.text, qsTr("Create new profile or Log in"))
            compare(createOrLogin.icon.name, "profile")

            const settingsY = findAction(menu, "userStatusSettingsAction").mapToItem(menu.contentItem, 0, 0).y
            const setPasswordY = setPassword.mapToItem(menu.contentItem, 0, 0).y
            const createOrLoginY = createOrLogin.mapToItem(menu.contentItem, 0, 0).y
            verify(settingsY > setPasswordY && setPasswordY < createOrLoginY)
        }

        function itemTextColor(item) {
            return item.contentItem.children[0].color
        }

        function test_passwordSectionHasBannerColorsWhenHighlighted() {
            const menu = createMenu({ passwordSetupAvailable: true, passwordSetupHighlighted: true })

            for (const name of ["userStatusSetPasswordAction", "userStatusCreateOrLoginAction"]) {
                const item = findAction(menu, name)
                verify(item.visible)
                compare(item.action.type, StatusAction.Type.Warning)
                compare(item.background.color, Theme.palette.warningColor1)
                compare(itemTextColor(item), Theme.palette.indirectColor1)
            }
        }

        function test_passwordSectionIsPlainUntilHighlighted() {
            const menu = createMenu({ passwordSetupAvailable: true })

            const items = ["userStatusSetPasswordAction", "userStatusCreateOrLoginAction"]
                .map(name => findAction(menu, name))
            for (const item of items) {
                verify(item.visible)
                compare(item.action.type, StatusAction.Type.Normal)
                compare(item.background.color, Qt.color("transparent"))
                compare(itemTextColor(item), Theme.palette.directColor1)
            }

            menu.passwordSetupHighlighted = true
            for (const item of items)
                compare(item.background.color, Theme.palette.warningColor1)
        }

        function test_passwordSectionItemsRippleOnPress_data() {
            return [
                { tag: "plain", highlighted: false },
                { tag: "highlighted", highlighted: true },
            ]
        }
        function test_passwordSectionItemsRippleOnPress(data) {
            const menu = createMenu({ passwordSetupAvailable: true, passwordSetupHighlighted: data.highlighted })
            const item = findAction(menu, "userStatusSetPasswordAction")
            verify(!findChild(item, "statusMenuItemRipple"))
            mousePress(item)
            tryVerify(() => !!findChild(item, "statusMenuItemRipple"))
            mouseRelease(item)
        }

        function test_regularProfileHasNoPasswordSection() {
            const menu = createMenu()

            compare(findAction(menu, "userStatusSetPasswordAction").visible, false)
            compare(findAction(menu, "userStatusCreateOrLoginAction").visible, false)
        }

        function test_passwordSectionActionsEmitRequested() {
            let menu = createMenu({ passwordSetupAvailable: true })
            setPasswordSpy.target = menu
            triggerAction(menu, "userStatusSetPasswordAction")
            tryCompare(setPasswordSpy, "count", 1)
            tryCompare(menu, "opened", false)

            menu = createMenu({ passwordSetupAvailable: true })
            createOrLoginSpy.target = menu
            triggerAction(menu, "userStatusCreateOrLoginAction")
            tryCompare(createOrLoginSpy, "count", 1)
        }

        // A phone's bottom sheet can be shorter than the menu with the password section
        function test_lastItemReachableWhenShorterThanContent() {
            const menu = createMenu({ isMobile: true, signOutAvailable: false, passwordSetupAvailable: true })
            menu.height = 300

            const view = menu.contentItem.flickable
            verify(!!view)
            tryVerify(() => view.contentHeight > view.height)
            menu.contentItem.scrollEnd()
            const last = findAction(menu, "userStatusMenuAutomaticAction")
            const lastBottom = last.mapToItem(view, 0, last.height).y
            verify(lastBottom <= view.height + 1)
        }
    }
}
