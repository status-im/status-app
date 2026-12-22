import QtQuick
import QtTest

import AppLayouts.Profile.views.wallet
import AppLayouts.Profile.stores as ProfileStores

import StatusQ.Core
import StatusQ.Core.Utils as SQUtils

import utils

Item {
    id: root

    width: 600
    height: 800

    readonly property string lowercaseAddress: "0xcdc2ea3b6ba8fed3a3402f8db8b2fab53e7b7421"
    readonly property string checksumAddress: "0xcDC2Ea3b6bA8FEd3a3402F8dB8b2fAb53E7B7421"

    function usdAmount(amount) {
        return {
            amount: amount,
            symbol: "USD",
            displayDecimals: 2,
            stripTrailingZeroes: false
        }
    }

    QtObject {
        id: globalUtilsMock
        function isCompressedPubKey(_publicKey) { return false }
        function getCompressedPk(publicKey) { return publicKey }
    }

    ProfileStores.WalletStore {
        id: walletStoreMock
    }

    ListModel {
        id: emptyNetworks
    }

    SignalSpy {
        id: shownSpy
        signalName: "addressShown"
    }

    Component {
        id: componentUnderTest

        AccountView {
            width: root.width
            walletStore: walletStoreMock
            activeNetworks: emptyNetworks
            userProfilePublicKey: ""
            keyPair: ({
                          pairType: Constants.keypair.type.profile,
                          migratedToColdWallet: false,
                          operability: Constants.keypair.operability.fullyOperable,
                          name: "Profile",
                          pubKey: "",
                          icon: "",
                          image: "",
                          accounts: []
                      })
        }
    }

    SignalSpy {
        id: toggleSpy
        signalName: "updateWatchAccountHiddenFromTotalBalance"
    }

    TestCase {
        name: "AccountView"
        when: windowShown

        property AccountView controlUnderTest: null

        function initTestCase() {
            Utils.globalUtilsInst = globalUtilsMock
        }

        function cleanupTestCase() {
            Utils.globalUtilsInst = null
        }

        function cleanup() {
            toggleSpy.target = null
            toggleSpy.clear()
            if (!!controlUnderTest) {
                controlUnderTest.destroy()
                controlUnderTest = null
            }
        }

        function profileAccount(extra) {
            extra = extra || {}
            return {
                name: extra.name || "Status account",
                address: extra.address || root.lowercaseAddress,
                mixedcaseAddress: extra.mixedcaseAddress !== undefined ? extra.mixedcaseAddress : root.checksumAddress,
                emoji: extra.emoji || "",
                colorId: extra.colorId || "primary",
                path: extra.path !== undefined ? extra.path : "m/44'/60'/0'/0/0",
                isDefaultAccount: extra.isDefaultAccount !== undefined ? extra.isDefaultAccount : true,
                hideFromTotalBalance: extra.hideFromTotalBalance || false,
                balance: extra.balance !== undefined ? extra.balance : null
            }
        }

        function watchOnlyKeyPair() {
            return {
                pairType: Constants.keypair.type.watchOnly,
                migratedToColdWallet: false,
                operability: Constants.keypair.operability.fullyOperable,
                name: "",
                pubKey: "",
                icon: "",
                image: "",
                accounts: []
            }
        }

        function child(objectName) {
            return findChild(controlUnderTest, objectName)
        }

        function createView(account, keyPair, extraProps) {
            cleanup()
            const props = Object.assign({ account: account }, extraProps ?? {})
            if (keyPair)
                props.keyPair = keyPair
            controlUnderTest = createTemporaryObject(componentUnderTest, root, props)
            verify(!!controlUnderTest)
            waitForRendering(controlUnderTest)
            toggleSpy.target = controlUnderTest
            return controlUnderTest
        }

        function test_addressListItemShowsMixedcaseAddress() {
            createView(profileAccount())
            compare(child("Address_ListItem").subTitle, root.checksumAddress)
        }

        // Watch-only and cold-wallet accounts are shown in full even without a password
        function test_addressRevealNeedsPassword_data() {
            return [
                { tag: "profile key pair", keyPair: null, elided: true },
                { tag: "watch-only", keyPair: "watch", elided: false },
                { tag: "cold wallet", keyPair: "cold", elided: false },
            ]
        }
        function test_addressRevealNeedsPassword(data) {
            let keyPair = null
            if (data.keyPair === "watch")
                keyPair = watchOnlyKeyPair()
            else if (data.keyPair === "cold")
                keyPair = { pairType: Constants.keypair.type.profile, migratedToColdWallet: true,
                            operability: Constants.keypair.operability.fullyOperable, name: "Profile",
                            pubKey: "", icon: "", image: "", accounts: [] }
            createView(profileAccount(), keyPair, { addressRevealNeedsPassword: true })
            compare(child("Address_ListItem").subTitle,
                    data.elided ? SQUtils.Utils.elideAndFormatWalletAddress(root.checksumAddress) : root.checksumAddress)
        }

        function test_addressListItemFallsBackToAddress() {
            createView(profileAccount({ mixedcaseAddress: "" }))
            compare(child("Address_ListItem").subTitle, root.lowercaseAddress)
        }

        function test_profileAccountHidesIncludeInTotalBalanceAndShowsDerivationPath() {
            createView(profileAccount())
            verify(!child("includeTotalBalanceListItem").visible)
            verify(child("DerivationPath_ListItem").visible)
        }

        function test_watchOnlyAccountDetailsAndIncludeToggle() {
            const balance = root.usdAmount(12.5)
            createView(profileAccount({
                name: "Watched",
                path: "",
                isDefaultAccount: false,
                hideFromTotalBalance: true,
                balance: balance
            }), watchOnlyKeyPair())

            compare(child("walletAccountViewAccountName").text, "Watched")
            compare(child("Address_ListItem").subTitle, root.checksumAddress)
            compare(child("Origin_ListItem").subTitle, qsTr("Watched address"))
            compare(child("Balance_ListItem").subTitle, LocaleUtils.currencyAmountToLocaleString(balance))
            verify(!child("DerivationPath_ListItem").visible)
            verify(!child("Stored_ListItem").visible)
            verify(child("includeTotalBalanceListItem").visible)

            const includeSwitch = child("includeTotalBalanceSwitch")
            verify(!includeSwitch.checked)
            mouseClick(includeSwitch)
            compare(toggleSpy.count, 1)
            compare(toggleSpy.signalArguments[0][0], root.lowercaseAddress)
            compare(toggleSpy.signalArguments[0][1], false)
        }

        // Reported as shown only while shown in full, and once a password reveals it
        function test_addressShown() {
            createView(profileAccount(), null, { addressRevealNeedsPassword: true })
            shownSpy.target = controlUnderTest
            shownSpy.clear()
            controlUnderTest.reportAddressShown()
            compare(shownSpy.count, 0)

            controlUnderTest.addressRevealNeedsPassword = false
            compare(shownSpy.count, 1)
            controlUnderTest.reportAddressShown()
            compare(shownSpy.count, 2)
            compare(shownSpy.signalArguments[1][0], root.lowercaseAddress)
        }

        // A password set from elsewhere doesn't show an account the user isn't looking at
        function test_addressNotShownWhileHidden() {
            createView(profileAccount(), null, { addressRevealNeedsPassword: true })
            shownSpy.target = controlUnderTest
            shownSpy.clear()
            controlUnderTest.visible = false

            controlUnderTest.addressRevealNeedsPassword = false
            compare(shownSpy.count, 0)
        }

        // Without hover the address menu is reachable only if its button stays shown
        function test_addressMenuButton_data() {
            return [
                { tag: "touch", alwaysVisible: true },
                { tag: "pointer", alwaysVisible: false },
            ]
        }
        function test_addressMenuButton(data) {
            createView(profileAccount())
            const item = child("Address_ListItem")
            item.buttonsAlwaysVisible = data.alwaysVisible
            const button = findChild(item, "walletAccountDetailsMoreButton")
            compare(button.visible, data.alwaysVisible)
            if (!data.alwaysVisible)
                return
            // Shown after creation, so the row lays it out on the next polish
            tryVerify(() => button.mapToItem(root, 0, 0).x + button.width <= root.width)
            mouseClick(button)
            tryCompare(child("walletAddressMenu"), "opened", true)
        }
    }
}
