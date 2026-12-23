import QtQuick
import QtTest

import StatusQ.Core
import StatusQ.Core.Utils as SQUtils
import StatusQ.Core.Theme
import StatusQ.Controls

import QtQuick.Controls

import utils
import shared.stores
import AppLayouts.Wallet.popups.swap
import AppLayouts.Wallet.stores
import AppLayouts.Wallet
import AppLayouts.Wallet.adaptors

import Storybook
import Models
import Mocks

Item {
    id: root
    width: 800
    height: 700

    readonly property string ethGroupKey: Constants.ethGroupKey
    readonly property string sttGroupKey: Constants.sttGroupKey

    readonly property var dummySwapTransactionRoutes: SwapTransactionRoutes {}

    readonly property var swapStore: SwapStore {
        // suggestedRoutesReady / transactionSent / transactionSendingComplete come from the stub
        accounts: WalletAccountsModel {}
        function getWei2Eth(wei, decimals) {
            return wei/(10**decimals)
        }
        property var lastRouteRequest: null
        function fetchSuggestedRoutes(uuid, accountFrom, accountTo, amountIn, amountOut, tokenFrom, tokenTo,
                                      fromChainID, toChainID, sendType, slippagePercentage, routeOrder) {
            swapStore.lastRouteRequest = {
                fromChainID: fromChainID,
                toChainID: toChainID,
                sendType: sendType
            }
            swapStore.fetchSuggestedRoutesCalled()
        }
        function authenticateAndTransfer(uuid, accountFrom, accountTo, tokenFrom,
                                         tokenTo, sendType, tokenName, tokenIsOwnerToken, paths) {}
        function resetData() {}
        function reevaluateSwap(uuid, pathName, chainId, isApprovalTx) {
            swapStore.reevaluateSwapCalled(pathName)
        }
        // local signals for testing function calls
        signal fetchSuggestedRoutesCalled()
        signal reevaluateSwapCalled(string pathName)
    }

    readonly property SwapModalAdaptor swapAdaptor: SwapModalAdaptor {
        currencyStore: CurrenciesStore {}
        walletAssetsStore: WalletAssetsStoreMock {
            id: thisWalletAssetStore
            walletTokensStore: TokensStoreMock {
                tokenGroupsModel: TokenGroupsModel {}
                searchResultModel: TokenGroupsModel {
                    skipInitialLoad: true
                    tokenGroupsForChainModel: thisWalletAssetStore.walletTokensStore.tokenGroupsModel
                }
                _displayAssetsBelowBalanceThresholdDisplayAmountFunc: () => 0
            }
            readonly property var baseGroupedAccountAssetModel: GroupedAccountsAssetsModel {}
        }
        swapStore: root.swapStore
        swapFormData: root.swapFormData
        swapOutputData: SwapOutputData{}
        networksStore: NetworksStore {
            areTestNetworksEnabled: true
        }
    }

    property SwapInputParamsForm swapFormData: SwapInputParamsForm {}

    readonly property WalletAccountsSelectorAdaptor accountsSelectorAdaptor: WalletAccountsSelectorAdaptor {
        accounts: root.swapAdaptor.swapStore.accounts
        assetsModel: root.swapAdaptor.walletAssetsStore.baseGroupedAccountAssetModel
        tokenGroupsModel: root.swapAdaptor.walletAssetsStore.walletTokensStore.tokenGroupsModel
        filteredFlatNetworksModel: root.swapAdaptor.networksStore.activeNetworks

        selectedGroupKey: root.swapFormData.fromGroupKey
        selectedNetworkChainId: root.swapFormData.selectedNetworkChainId

        fnFormatCurrencyAmountFromBigInt: function(balance, symbol, decimals, options = null) {
            return root.swapAdaptor.currencyStore.formatCurrencyAmountFromBigInt(balance, symbol, decimals, options)
        }
    }

    // an adaptor whose wallet token list lacks a token that the destination-chain catalog has
    Component {
        id: catalogAdaptorComponent
        SwapModalAdaptor {
            currencyStore: CurrenciesStore {}
            walletAssetsStore: WalletAssetsStoreMock {
                walletTokensStore: TokensStoreMock {
                    tokenGroupsModel: TokenGroupsModel {}
                    searchResultModel: TokenGroupsModel { skipInitialLoad: true }
                    _displayAssetsBelowBalanceThresholdDisplayAmountFunc: () => 0
                }
                readonly property var baseGroupedAccountAssetModel: GroupedAccountsAssetsModel {}
            }
            swapStore: root.swapStore
            swapFormData: SwapInputParamsForm {}
            swapOutputData: SwapOutputData {}
            networksStore: NetworksStore { areTestNetworksEnabled: true }
        }
    }

    Component {
        id: componentUnderTest
        SwapModal {
            swapInputParamsForm: root.swapFormData
            swapAdaptor: root.swapAdaptor
            buyEnabled: true
            routeOrderEnabled: true
        }
    }

    SignalSpy {
        id: formValuesChanged
        target: root.swapFormData
        signalName: "formValuesChanged"
    }

    SignalSpy {
        id: fetchSuggestedRoutesCalled
        target: root.swapStore
        signalName: "fetchSuggestedRoutesCalled"
    }

    SignalSpy {
        id: pricesForGroupRequested
        target: root.swapAdaptor.walletAssetsStore.walletTokensStore
        signalName: "pricesForGroupRequested"
    }

    SignalSpy {
        id: reevaluateSwapCalled
        target: root.swapStore
        signalName: "reevaluateSwapCalled"
    }

    Component {
        id: openPopupSpyComponent
        SignalSpy {
            target: Global
            signalName: "openPopupRequested"
        }
    }

    TestCase {
        name: "SwapModal"
        when: windowShown

        property SwapModal controlUnderTest: null

        // helper functions -------------------------------------------------------------

        function init() {

            swapAdaptor.swapFormData = root.swapFormData
            controlUnderTest = createTemporaryObject(componentUnderTest, root, { swapInputParamsForm: root.swapFormData})
        }

        function cleanup() {
            root.swapAdaptor.reset()
            root.swapFormData.resetFormData()
            formValuesChanged.clear()
            reevaluateSwapCalled.clear()
            fetchSuggestedRoutesCalled.clear()
            // per-test store stubs must not leak into the next test, even after a failure
            const store = root.swapAdaptor.walletAssetsStore.walletTokensStore
            store.tokenSelectorStubData = []
            store.allTokensByKey = {}
            store.tokenSelectorEmptyAccounts = []
        }

        function approx(formatted) {
            return qsTr("≈ %1").arg(formatted)
        }

        function launchAndVerfyModal() {
            formValuesChanged.clear()
            verify(!!controlUnderTest)

            if (root.swapFormData.selectedNetworkChainId === -1) {
                root.swapFormData.selectedNetworkChainId = 1
            }
            // a launch always names the paying account; the pickers wait for it
            if (root.swapFormData.selectedAccountAddress === "") {
                root.swapFormData.selectedAccountAddress = "0x7F47C2e18a4BBf5487E6fb082eC2D9Ab0E6d7240"
            }

            controlUnderTest.open()
            tryVerify(() => controlUnderTest.opened)
            tryVerify(() => controlUnderTest.enabled)
            // The token picker models are created lazily just after the modal opens
            // (kept off the open critical path); wait for them so the tests below can
            // read payPanel/receivePanel.tokenSelectorModel.
            const payPanel = findChild(controlUnderTest, "payPanel")
            tryVerify(() => !!payPanel && !!payPanel.tokenSelectorModel)
        }

        function closeAndVerfyModal() {
            verify(!!controlUnderTest)
            controlUnderTest.close()
            verify(!controlUnderTest.opened)
            formValuesChanged.clear()
            root.swapAdaptor.reset()
            root.swapFormData.resetFormData()
        }

        // Opens the modal, fills the form the way a user would (so a route fetch is really
        // triggered) and answers it with the Relay route; returns the modal.
        function openWithRelayRoute(props, errCode) {
            return openWithRoute(root.dummySwapTransactionRoutes.txHasRoutesApprovalNeededViaRelay, props, errCode)
        }

        function openWithRoute(txRoutes, props, errCode) {
            controlUnderTest = createTemporaryObject(componentUnderTest, root,
                                                     Object.assign({ swapInputParamsForm: root.swapFormData }, props ?? {}))
            launchAndVerfyModal()
            const receivePanel = findChild(controlUnderTest, "receivePanel")
            verify(!!receivePanel)

            root.swapFormData.fromGroupKey = sttGroupKey
            formValuesChanged.wait()
            root.swapFormData.toGroupKey = root.swapAdaptor.walletAssetsStore.walletTokensStore.tokenGroupsModel.get(1).key
            root.swapFormData.fromTokenAmount = "0.001"
            waitForRendering(receivePanel)
            formValuesChanged.wait()
            root.swapFormData.selectedNetworkChainId = 11155420
            formValuesChanged.wait()
            root.swapFormData.selectedAccountAddress = "0x7F47C2e18a4BBf5487E6fb082eC2D9Ab0E6d7240"
            formValuesChanged.wait()
            fetchSuggestedRoutesCalled.wait()

            txRoutes.uuid = root.swapAdaptor.uuid
            root.swapStore.suggestedRoutesReady(txRoutes, errCode ?? "", errCode ?? "")
            verify(root.swapAdaptor.validSwapProposalReceived)
            waitForRendering(controlUnderTest.contentItem)
            return controlUnderTest
        }

        function getProcessedAccountsModel() {
            const model = root.accountsSelectorAdaptor.processedWalletAccounts
            verify(!!model)
            return model
        }

        function getPayAccountPill() {
            const payPanel = findChild(controlUnderTest, "payPanel")
            verify(!!payPanel)
            const pill = findChild(payPanel, "accountSelectorPill")
            verify(!!pill)
            return pill
        }

        // mirrors the modal-title rule the confirm button follows
        function expectedConfirmText() {
            const form = root.swapFormData
            if (!form.fromGroupKey || !form.toGroupKey)
                return qsTr("Confirm %1").arg(qsTr("Swap + Bridge"))
            const isBridge = form.toNetworkChainId !== -1
                           && form.toNetworkChainId !== form.selectedNetworkChainId
            if (!isBridge)
                return qsTr("Confirm %1").arg(qsTr("Swap"))
            return qsTr("Confirm %1").arg(form.fromGroupKey === form.toGroupKey
                                          ? qsTr("Bridge") : qsTr("Swap + Bridge"))
        }

        function popupSearchRoot() {
            const overlay = controlUnderTest.Overlay.overlay
            verify(!!overlay)
            return overlay
        }

        function openFromAccountPopup() {
            const walletAccounts = getProcessedAccountsModel()
            tryVerify(() => walletAccounts.count > 0)
            const pill = getPayAccountPill()
            mouseClick(pill)
            const overlay = popupSearchRoot()
            let listView = null
            tryVerify(() => {
                const anyDelegate = findChild(overlay, walletAccounts.get(0).name)
                if (!anyDelegate)
                    return false
                listView = anyDelegate.ListView.view
                return !!listView
            }, 2000, "SwapFromAccountPopup did not open")
            return listView
        }

        function verifyLoadingAndNoErrorsState(payPanel, receivePanel) {
            // verify loading state was set and no errors currently
            verify(!root.swapAdaptor.validSwapProposalReceived)
            verify(root.swapAdaptor.swapProposalLoading, "root.swapAdaptor.swapProposalLoading is false with value: " + payPanel.value + " and key: " + payPanel.selectedHoldingId + " and chainID: " + root.swapFormData.selectedNetworkChainId + " and address: " + root.swapFormData.selectedAccountAddress)
            compare(root.swapAdaptor.swapOutputData.rawPaths, [])
            compare(root.swapAdaptor.swapOutputData.hasError, false)

            // verfy input and output panels
            verify(!payPanel.mainInputLoading)
            verify(payPanel.bottomTextLoading)
            compare(payPanel.selectedHoldingId, root.swapFormData.fromGroupKey)
            compare(payPanel.value, Number(root.swapFormData.fromTokenAmount))
            compare(payPanel.rawValue, SQUtils.AmountsArithmetic.fromNumber(root.swapFormData.fromTokenAmount, root.swapAdaptor.fromToken.decimals).toString())
            verify(payPanel.valueValid, "payPanel.valueValid is false with value: " + payPanel.value + " and key: " + payPanel.selectedHoldingId + " and chainID: " + root.swapFormData.selectedNetworkChainId + " and address: " + root.swapFormData.selectedAccountAddress)
            verify(receivePanel.mainInputLoading)
            verify(receivePanel.bottomTextLoading)
            verify(!receivePanel.interactive)
            compare(receivePanel.selectedHoldingId, root.swapFormData.toGroupKey)
            compare(receivePanel.value, 0)
            compare(receivePanel.rawValue, "0")
        }
        // end helper functions -------------------------------------------------------------

        function test_account_pill_default_account() {
            verify(!!controlUnderTest)

            launchAndVerfyModal()

            const pill = getPayAccountPill()
            const pillText = findChild(pill, "accountPillText")
            verify(!!pillText)
            const pillBackground = findChild(pill, "accountPillBackground")
            verify(!!pillBackground)

            let walletAccounts = getProcessedAccountsModel()
            /* using a for loop set different accounts as the selected account and
            check that the pay account pill reflects the correct name/emoji/color */
            for (let i = 0; i< walletAccounts.count; i++) {
                const accountToTest = walletAccounts.get(i)
                root.swapFormData.selectedAccountAddress = accountToTest.address

                tryCompare(pill, "name", accountToTest.name)
                compare(pill.emoji, accountToTest.emoji)
                compare(pill.colorId, accountToTest.colorId)
                compare(pill.address, accountToTest.address)

                compare(pillText.text, accountToTest.name)
                compare(pillBackground.color.toString().toUpperCase(),
                        Utils.getColorForId(controlUnderTest.Theme.palette, accountToTest.colorId).toString().toUpperCase())
            }
            closeAndVerfyModal()
        }

        function test_account_pill_doesnt_contain_watch_accounts() {
            // main input list from store should contian watch accounts
            let hasWatchAccount = false
            for(let i =0; i< swapStore.accounts.count; i++) {
                if(swapStore.accounts.get(i).walletType === Constants.watchWalletType) {
                    hasWatchAccount = true
                    break
                }
            }
            verify(!!hasWatchAccount)

            launchAndVerfyModal()

            const walletAccounts = getProcessedAccountsModel()
            let listHasWatchAccount = false
            for(let i =0; i< walletAccounts.count; i++) {
                if(walletAccounts.get(i).walletType === Constants.watchWalletType) {
                    listHasWatchAccount = true
                    break
                }
            }
            verify(!listHasWatchAccount)

            const listView = openFromAccountPopup()
            compare(listView.count, walletAccounts.count)

            closeAndVerfyModal()
        }

        function test_account_pill_list_items() {
            launchAndVerfyModal()
            let walletAccounts = getProcessedAccountsModel()

            const comboBoxList = openFromAccountPopup()
            verify(!!comboBoxList)
            waitForRendering(comboBoxList)
            compare(comboBoxList.count, walletAccounts.count)

            for(let i =0; i< comboBoxList.count; i++) {
                let delegateUnderTest = comboBoxList.itemAtIndex(i)
                verify(!!delegateUnderTest)
                let accountToBeTested = walletAccounts.get(i)
                let elidedAddress = SQUtils.Utils.elideAndFormatWalletAddress(accountToBeTested.address)
                compare(delegateUnderTest.title, accountToBeTested.name)
                compare(delegateUnderTest.subTitle, elidedAddress)
                compare(delegateUnderTest.asset.color.toString().toUpperCase(),
                        Utils.getColorForId(Theme.palette, accountToBeTested.colorId).toString().toUpperCase())
                compare(delegateUnderTest.asset.emoji, accountToBeTested.emoji)

                const walletAccountCurrencyBalance = findChild(delegateUnderTest, "walletAccountCurrencyBalance")
                verify(!!walletAccountCurrencyBalance)
                verify(walletAccountCurrencyBalance.text, LocaleUtils.currencyAmountToLocaleString(accountToBeTested.currencyBalance))

                if(root.swapFormData.selectedAccountAddress === accountToBeTested.address) {
                    verify(delegateUnderTest.color, Theme.palette.statusListItem.highlightColor)
                }
                else {
                    verify(delegateUnderTest.color, StatusColors.transparent)
                }
            }
            controlUnderTest.close()
        }

        function test_account_pill_after_setting_fromAsset() {
            // Launch popup
            launchAndVerfyModal()

            let comboBoxList = openFromAccountPopup()
            verify(!!comboBoxList)

            root.swapFormData.selectedNetworkChainId = root.swapAdaptor.filteredFlatNetworksModel.get(0).chainId
            root.swapFormData.fromGroupKey = root.swapAdaptor.walletAssetsStore.walletTokensStore.tokenGroupsModel.get(0).key
            compare(controlUnderTest.swapInputParamsForm.selectedNetworkChainId, root.swapFormData.selectedNetworkChainId)
            compare(controlUnderTest.swapInputParamsForm.fromGroupKey, root.swapFormData.fromGroupKey)

            // the adaptor still computes accountBalance (SwapApproveCapModal
            // reads it), but the account rows no longer render the token tag
            tryVerify(() => {
                for (let j = 0; j < comboBoxList.count; j++) {
                    const d = comboBoxList.itemAtIndex(j)
                    if (!d || !d.model.accountBalance)
                        return false
                }
                return true
            })

            for(let i =0; i< comboBoxList.count; i++) {
                let delegateUnderTest = comboBoxList.itemAtIndex(i)
                verify(!!delegateUnderTest)
                compare(delegateUnderTest.inlineTagModel, 0)
                verify(!findChild(delegateUnderTest, "inlineTagDelegate_0"))
            }

            closeAndVerfyModal()
        }

        function test_account_pill_selection() {
            // Launch popup
            launchAndVerfyModal()

            let walletAccounts = getProcessedAccountsModel()

            const pill = getPayAccountPill()

            const payPanel = findChild(controlUnderTest, "payPanel")
            verify(!!payPanel)
            const amountToSendInput = findChild(payPanel, "amountToSendInput")
            verify(!!amountToSendInput)
            verify(amountToSendInput.cursorVisible)

            for(let i =0; i< walletAccounts.count; i++) {
                const expectedAccount = walletAccounts.get(i)

                const comboBoxList = openFromAccountPopup()
                verify(!!comboBoxList)

                let delegateUnderTest = comboBoxList.itemAtIndex(i)
                verify(!!delegateUnderTest)

                delegateUnderTest.clicked(delegateUnderTest.itemId ?? "", null)

                tryCompare(root.swapFormData, "selectedAccountAddress", expectedAccount.address)

                tryVerify(() => !findChild(popupSearchRoot(), expectedAccount.name), 1000, "SwapFromAccountPopup did not close")

                tryCompare(pill, "name", expectedAccount.name)
                compare(pill.emoji, expectedAccount.emoji)
                compare(pill.colorId, expectedAccount.colorId)

                tryVerify(() => amountToSendInput.cursorVisible)
            }
            closeAndVerfyModal()
        }

        function test_network_default_and_selection() {
            compare(root.swapFormData.selectedNetworkChainId, -1)

            // Launch popup
            launchAndVerfyModal()

            const payPanel = findChild(controlUnderTest, "payPanel")
            verify(!!payPanel)
            const amountToSendInput = findChild(payPanel, "amountToSendInput")
            verify(!!amountToSendInput)
            verify(amountToSendInput.cursorVisible)

            const networkBadge = findChild(payPanel, "networkBadge")
            verify(!!networkBadge)
            const networkBadgeText = findChild(payPanel, "networkBadgeText")
            verify(!!networkBadgeText)

            compare(root.swapFormData.selectedNetworkChainId, 1)
            compare(root.swapAdaptor.filteredFlatNetworksModel.get(0).chainId, 560048 /*Hoodi*/)

            const activeNetworks = root.swapAdaptor.networksStore.activeNetworks

            for (let i=0; i<activeNetworks.count; i++) {
                const networkItem = activeNetworks.get(i)
                root.swapFormData.selectedNetworkChainId = networkItem.chainId

                tryCompare(root.swapFormData, "selectedNetworkChainId", networkItem.chainId)
                verify(networkBadge.visible)
                tryCompare(networkBadgeText, "text", networkItem.chainName)
            }
            closeAndVerfyModal()
        }

        function test_network_and_account_header_items() {
            // Launch popup
            launchAndVerfyModal()

            const payPanel = findChild(controlUnderTest, "payPanel")
            verify(!!payPanel)
            const networkBadgeText = findChild(payPanel, "networkBadgeText")
            verify(!!networkBadgeText)

            root.swapFormData.fromGroupKey = root.swapAdaptor.walletAssetsStore.walletTokensStore.tokenGroupsModel.get(0).key

            const activeNetworks = root.swapAdaptor.networksStore.activeNetworks

            const comboBoxList = openFromAccountPopup()
            verify(!!comboBoxList)

            for (let i=0; i<activeNetworks.count; i++) {
                let networkModelItem = activeNetworks.get(i)

                root.swapFormData.selectedNetworkChainId = networkModelItem.chainId
                tryCompare(networkBadgeText, "text", networkModelItem.chainName)

                waitForRendering(comboBoxList)

                // the account rows no longer render the per-network token tag
                for(let j =0; j< comboBoxList.count; j++) {
                    let accountDelegateUnderTest = comboBoxList.itemAtIndex(j)
                    verify(!!accountDelegateUnderTest)
                    waitForItemPolished(accountDelegateUnderTest)
                    compare(accountDelegateUnderTest.inlineTagModel, 0)
                    verify(!findChild(accountDelegateUnderTest, "inlineTagDelegate_0"))
                }
            }
            root.swapFormData.selectedNetworkChainId = -1
            closeAndVerfyModal()
        }

        function test_edit_slippage() {
            // Launch popup
            launchAndVerfyModal()

            const slippageButton = findChild(controlUnderTest, "slippageButton")
            verify(!!slippageButton)

            root.swapAdaptor.validSwapProposalReceived = true
            verify(slippageButton.visible)
            compare(slippageButton.text, "%1%".arg(LocaleUtils.numberToLocaleString(root.swapFormData.selectedSlippage)))
            compare(slippageButton.text, "%1%".arg(0.5))

            // applying a slippage invalidates the proposal, which hides the quote
            // row (and the button) until the refetch answers — the mock adaptor
            // never answers, so re-arm the proposal before every open
            function openSlippagePopup() {
                root.swapAdaptor.validSwapProposalReceived = true
                tryCompare(slippageButton, "visible", true)
                waitForRendering(slippageButton)
                // invoked directly for the same reason the route order options
                // are: synthesized clicks are unreliable against the overlay
                slippageButton.clicked()
            }

            const presets = [0.1, 0.5, 1]
            for (const preset of presets) {
                openSlippagePopup()

                // the dialog reparents to the overlay, so search from there
                let presetButton = null
                tryVerify(() => {
                    presetButton = findChild(popupSearchRoot(), "slippagePreset_" + preset)
                    return !!presetButton
                }, 2000, "SwapSlippagePopup did not open")

                // mouseClick on a nested delegate doesn't register here, same as
                // the route order options
                presetButton.clicked()

                compare(root.swapFormData.selectedSlippage, preset)
                tryCompare(slippageButton, "text", "%1%".arg(LocaleUtils.numberToLocaleString(preset)))

                // a preset click applies and closes the popup
                tryVerify(() => !findChild(popupSearchRoot(), "slippageCustomInput"),
                          2000, "SwapSlippagePopup did not close")
            }

            // a valid custom value applies live
            openSlippagePopup()
            let customInput = null
            tryVerify(() => {
                customInput = findChild(popupSearchRoot(), "slippageCustomInput")
                return !!customInput
            }, 2000, "SwapSlippagePopup did not open")

            // opened with a preset applied, the field is empty behind its hint
            // (the initial sync is deferred a tick past component completion)
            tryCompare(customInput, "length", 0)

            // the opening dialog moves focus around while it settles; insist
            tryVerify(() => {
                customInput.forceActiveFocus()
                return customInput.activeFocus
            }, 2000, "custom slippage input did not take focus")
            keyClick(Qt.Key_2)
            tryCompare(root.swapFormData, "selectedSlippage", 2)
            tryCompare(slippageButton, "text", "%1%".arg(LocaleUtils.numberToLocaleString(2)))

            // Return commits and closes; also keeps the shared overlay clean
            // for the tests that follow
            keyClick(Qt.Key_Return)
            tryVerify(() => !findChild(popupSearchRoot(), "slippageCustomInput"),
                      2000, "SwapSlippagePopup did not close on Return")
            compare(root.swapFormData.selectedSlippage, 2)

            const signButton = findChild(controlUnderTest, "signButton")
            verify(!!signButton)
            verify(signButton.enabled)
        }

        function test_modal_swap_proposal_setup() {
            root.swapAdaptor.reset()

            // Launch popup
            launchAndVerfyModal()

            waitForItemPolished(controlUnderTest.contentItem)

            const signButton = findChild(controlUnderTest, "signButton")
            verify(!!signButton)

            const errorTag = findChild(controlUnderTest, "errorTag")
            verify(!!errorTag)

            const payPanel = findChild(controlUnderTest, "payPanel")
            verify(!!payPanel)

            const receivePanel = findChild(controlUnderTest, "receivePanel")
            verify(!!receivePanel)

            verify(!signButton.interactive)
            verify(!errorTag.visible)

            // set input values in the form correctly
            root.swapFormData.fromGroupKey = sttGroupKey
            formValuesChanged.wait()
            root.swapFormData.toGroupKey = root.swapAdaptor.walletAssetsStore.walletTokensStore.tokenGroupsModel.get(1).key
            root.swapFormData.fromTokenAmount = "0.001"
            waitForRendering(receivePanel)
            formValuesChanged.wait()
            root.swapFormData.selectedNetworkChainId = 11155420
            formValuesChanged.wait()
            root.swapFormData.selectedAccountAddress = "0x7F47C2e18a4BBf5487E6fb082eC2D9Ab0E6d7240"
            formValuesChanged.wait()

            // wait for fetchSuggestedRoutes function to be called
            fetchSuggestedRoutesCalled.wait()

            // verify loading state was set and no errors currently
            verifyLoadingAndNoErrorsState(payPanel, receivePanel)

            // emit event that no routes were found with unknown error
            const txRoutes = root.dummySwapTransactionRoutes.txNoRoutes
            txRoutes.uuid = root.swapAdaptor.uuid
            root.swapStore.suggestedRoutesReady(txRoutes, "NO_ROUTES", "No routes found")

            // verify loading state was removed and that error was displayed
            verify(!root.swapAdaptor.validSwapProposalReceived)
            verify(!root.swapAdaptor.swapProposalLoading)
            compare(root.swapAdaptor.swapOutputData.fromTokenAmount, "")
            compare(root.swapAdaptor.swapOutputData.toTokenAmount, "")
            compare(root.swapAdaptor.swapOutputData.totalFees, 0)
            compare(root.swapAdaptor.swapOutputData.approvalNeeded, false)
            compare(root.swapAdaptor.swapOutputData.hasError, true)
            verify(errorTag.visible)
            verify(errorTag.text, qsTr("An error has occured, please try again"))
            verify(!signButton.interactive)
            compare(signButton.text, expectedConfirmText())

            // verfy input and output panels
            verify(!payPanel.mainInputLoading)
            verify(!payPanel.bottomTextLoading)
            verify(!receivePanel.mainInputLoading)
            verify(!receivePanel.bottomTextLoading)
            verify(!receivePanel.interactive)
            compare(receivePanel.selectedHoldingId, root.swapFormData.toGroupKey)
            compare(receivePanel.value, 0)
            compare(receivePanel.rawValue, "0")

            // edit some params to retry swap
            root.swapFormData.fromTokenAmount = "0.00011"
            waitForRendering(receivePanel)
            formValuesChanged.wait()

            // wait for fetchSuggestedRoutes function to be called
            fetchSuggestedRoutesCalled.wait()

            // verify loading state was set and no errors currently
            verifyLoadingAndNoErrorsState(payPanel, receivePanel)

            // emit event that no routes were found due to not enough token balance
            txRoutes.uuid = root.swapAdaptor.uuid
            root.swapStore.suggestedRoutesReady(txRoutes, Constants.routerErrorCodes.router.errNotEnoughTokenBalance, "errNotEnoughTokenBalance")

            // verify loading state was removed and that error was displayed
            verify(!root.swapAdaptor.validSwapProposalReceived)
            verify(!root.swapAdaptor.swapProposalLoading)
            compare(root.swapAdaptor.swapOutputData.fromTokenAmount, "")
            compare(root.swapAdaptor.swapOutputData.toTokenAmount, "")
            compare(root.swapAdaptor.swapOutputData.totalFees, 0)
            compare(root.swapAdaptor.swapOutputData.approvalNeeded, false)
            compare(root.swapAdaptor.swapOutputData.hasError, true)
            verify(errorTag.visible)
            verify(errorTag.text, qsTr("Insufficient funds for swap"))
            verify(!signButton.interactive)
            compare(signButton.text, expectedConfirmText())

            // verfy input and output panels
            verify(!payPanel.mainInputLoading)
            verify(!payPanel.bottomTextLoading)
            verify(!receivePanel.mainInputLoading)
            verify(!receivePanel.bottomTextLoading)
            verify(!receivePanel.interactive)
            compare(receivePanel.selectedHoldingId, root.swapFormData.toGroupKey)
            compare(receivePanel.value, 0)
            compare(receivePanel.rawValue, "0")

            // edit some params to retry swap
            root.swapFormData.fromTokenAmount = "0.00012"
            waitForRendering(receivePanel)
            formValuesChanged.wait()

            // wait for fetchSuggestedRoutes function to be called
            fetchSuggestedRoutesCalled.wait()

            // verify loading state was set and no errors currently
            verifyLoadingAndNoErrorsState(payPanel, receivePanel)

            // emit event that no routes were found due to not enough eth balance
            txRoutes.uuid = root.swapAdaptor.uuid
            root.swapStore.suggestedRoutesReady(txRoutes, Constants.routerErrorCodes.router.errNotEnoughNativeBalance, "errNotEnoughNativeBalance")

            // verify loading state was removed and that error was displayed
            verify(!root.swapAdaptor.validSwapProposalReceived)
            verify(!root.swapAdaptor.swapProposalLoading)
            compare(root.swapAdaptor.swapOutputData.fromTokenAmount, "")
            compare(root.swapAdaptor.swapOutputData.toTokenAmount, "")
            compare(root.swapAdaptor.swapOutputData.totalFees, 0)
            compare(root.swapAdaptor.swapOutputData.approvalNeeded, false)
            compare(root.swapAdaptor.swapOutputData.hasError, true)
            verify(errorTag.visible)
            verify(errorTag.text, qsTr("Not enough ETH to pay gas fees"))
            verify(!signButton.interactive)
            compare(signButton.text, expectedConfirmText())

            // verfy input and output panels
            verify(!payPanel.mainInputLoading)
            verify(!payPanel.bottomTextLoading)
            verify(!receivePanel.mainInputLoading)
            verify(!receivePanel.bottomTextLoading)
            verify(!receivePanel.interactive)
            compare(receivePanel.selectedHoldingId, root.swapFormData.toGroupKey)
            compare(receivePanel.value, 0)
            compare(receivePanel.rawValue, "0")

            // edit some params to retry swap
            root.swapFormData.fromTokenAmount = "0.00013"
            waitForRendering(receivePanel)
            formValuesChanged.wait()

            // wait for fetchSuggestedRoutes function to be called
            fetchSuggestedRoutesCalled.wait()

            // verify loading state was set and no errors currently
            verifyLoadingAndNoErrorsState(payPanel, receivePanel)

            // emit event that no routes were found due to price timeout
            txRoutes.uuid = root.swapAdaptor.uuid
            root.swapStore.suggestedRoutesReady(txRoutes, Constants.routerErrorCodes.processor.errPriceTimeout, "errPriceTimeout")

            // verify loading state was removed and that error was displayed
            verify(!root.swapAdaptor.validSwapProposalReceived)
            verify(!root.swapAdaptor.swapProposalLoading)
            compare(root.swapAdaptor.swapOutputData.fromTokenAmount, "")
            compare(root.swapAdaptor.swapOutputData.toTokenAmount, "")
            compare(root.swapAdaptor.swapOutputData.totalFees, 0)
            compare(root.swapAdaptor.swapOutputData.approvalNeeded, false)
            compare(root.swapAdaptor.swapOutputData.hasError, true)
            verify(errorTag.visible)
            verify(errorTag.text, qsTr("Fetching the price took longer than expected. Please, try again later."))
            verify(!signButton.interactive)
            compare(signButton.text, expectedConfirmText())

            // verfy input and output panels
            verify(!payPanel.mainInputLoading)
            verify(!payPanel.bottomTextLoading)
            verify(!receivePanel.mainInputLoading)
            verify(!receivePanel.bottomTextLoading)
            verify(!receivePanel.interactive)
            compare(receivePanel.selectedHoldingId, root.swapFormData.toGroupKey)
            compare(receivePanel.value, 0)
            compare(receivePanel.rawValue, "0")

            // edit some params to retry swap
            root.swapFormData.fromTokenAmount = "0.00014"
            waitForRendering(receivePanel)
            formValuesChanged.wait()

            // wait for fetchSuggestedRoutes function to be called
            fetchSuggestedRoutesCalled.wait()

            // verify loading state was set and no errors currently
            verifyLoadingAndNoErrorsState(payPanel, receivePanel)

            // emit event that no routes were found due to not enough liquidity
            txRoutes.uuid = root.swapAdaptor.uuid
            root.swapStore.suggestedRoutesReady(txRoutes, Constants.routerErrorCodes.processor.errNotEnoughLiquidity, "errNotEnoughLiquidity")

            // verify loading state was removed and that error was displayed
            verify(!root.swapAdaptor.validSwapProposalReceived)
            verify(!root.swapAdaptor.swapProposalLoading)
            compare(root.swapAdaptor.swapOutputData.fromTokenAmount, "")
            compare(root.swapAdaptor.swapOutputData.toTokenAmount, "")
            compare(root.swapAdaptor.swapOutputData.totalFees, 0)
            compare(root.swapAdaptor.swapOutputData.approvalNeeded, false)
            compare(root.swapAdaptor.swapOutputData.hasError, true)
            // a failed route leaves nothing to price: that row goes, the rest stays
            const metricsRow = findChild(controlUnderTest, "routeMetricsRow")
            verify(!!metricsRow)
            verify(!metricsRow.visible, "routeMetricsRow must be hidden on a route error")
            for (const name of ["quoteRow", "slippageButton", "amountSliderRow"]) {
                const shownItem = findChild(controlUnderTest, name)
                verify(!!shownItem, name)
                verify(shownItem.visible, name + " must stay on a route error")
            }
            verify(errorTag.visible)
            verify(errorTag.text, qsTr("Not enough liquidity. Lower token amount or try again later."))
            verify(!signButton.interactive)
            compare(signButton.text, expectedConfirmText())

            // verfy input and output panels
            verify(!payPanel.mainInputLoading)
            verify(!payPanel.bottomTextLoading)
            verify(!receivePanel.mainInputLoading)
            verify(!receivePanel.bottomTextLoading)
            verify(!receivePanel.interactive)
            compare(receivePanel.selectedHoldingId, root.swapFormData.toGroupKey)
            compare(receivePanel.value, 0)
            compare(receivePanel.rawValue, "0")

            // edit some params to retry swap
            root.swapFormData.fromTokenAmount = "0.00015"
            waitForRendering(receivePanel)
            formValuesChanged.wait()
            // verify loading state was set and no errors currently
            verifyLoadingAndNoErrorsState(payPanel, receivePanel)

            // emit event with route that needs no approval
            const txHasRouteNoApproval = root.dummySwapTransactionRoutes.txHasRouteNoApproval
            txHasRouteNoApproval.uuid = root.swapAdaptor.uuid
            root.swapStore.suggestedRoutesReady(txHasRouteNoApproval, "", "")

            // verify loading state removed and data is displayed as expected on the Modal
            verify(root.swapAdaptor.validSwapProposalReceived)
            verify(!root.swapAdaptor.swapProposalLoading)
            compare(root.swapAdaptor.swapOutputData.fromTokenAmount, "")
            compare(root.swapAdaptor.swapOutputData.toTokenAmount,
                    SQUtils.AmountsArithmetic.div(
                        SQUtils.AmountsArithmetic.fromString(txHasRouteNoApproval.amountToReceive),
                        SQUtils.AmountsArithmetic.fromNumber(1, root.swapAdaptor.toToken.decimals)
                        ).toString())

            // calculation needed for total fees
            let gasTimeEstimate = txHasRouteNoApproval.gasTimeEstimate
            let totalTokenFeesInFiat = gasTimeEstimate.totalTokenFees * root.swapAdaptor.fromToken.marketDetails.currencyPrice.amount
            let totalFees = root.swapAdaptor.currencyStore.getFiatValue(gasTimeEstimate.totalFeesInNativeCrypto, Constants.ethToken) + totalTokenFeesInFiat

            compare(root.swapAdaptor.swapOutputData.totalFees, totalFees)
            compare(root.swapAdaptor.swapOutputData.approvalNeeded, false)
            compare(root.swapAdaptor.swapOutputData.hasError, false)
            verify(!errorTag.visible, "error tag visible with text: " + errorTag.text)
            verify(signButton.enabled)
            compare(signButton.text, expectedConfirmText())

            // verfy input and output panels
            waitForRendering(receivePanel)
            verify(payPanel.valueValid)
            verify(!payPanel.mainInputLoading)
            verify(!payPanel.bottomTextLoading)
            verify(!receivePanel.mainInputLoading)
            verify(!receivePanel.bottomTextLoading)
            verify(!receivePanel.interactive)
            compare(receivePanel.selectedHoldingId, root.swapFormData.toGroupKey)
            compare(receivePanel.value, root.swapStore.getWei2Eth(txHasRouteNoApproval.amountToReceive, root.swapAdaptor.toToken.decimals))
            compare(receivePanel.rawValue,
                    SQUtils.AmountsArithmetic.times(
                        SQUtils.AmountsArithmetic.fromString(root.swapAdaptor.swapOutputData.toTokenAmount),
                        SQUtils.AmountsArithmetic.fromNumber(1, root.swapAdaptor.toToken.decimals)
                        ).toFixed())

            // edit some params to retry swap
            root.swapFormData.fromTokenAmount = "0.012"
            waitForRendering(receivePanel)
            formValuesChanged.wait()

            // wait for fetchSuggestedRoutes function to be called
            fetchSuggestedRoutesCalled.wait()

            // verify loading state was set and no errors currently
            verifyLoadingAndNoErrorsState(payPanel, receivePanel)

            // emit event with route that needs no approval
            let txRoutes2 = root.dummySwapTransactionRoutes.txHasRoutesApprovalNeeded
            txRoutes2.uuid = root.swapAdaptor.uuid
            root.swapStore.suggestedRoutesReady(txRoutes2, "", "")

            // verify loading state removed and data ius displayed as expected on the Modal
            verify(root.swapAdaptor.validSwapProposalReceived)
            verify(!root.swapAdaptor.swapProposalLoading)
            compare(root.swapAdaptor.swapOutputData.fromTokenAmount, "")
            compare(root.swapAdaptor.swapOutputData.toTokenAmount, SQUtils.AmountsArithmetic.div(
                        SQUtils.AmountsArithmetic.fromString(txRoutes2.amountToReceive),
                        SQUtils.AmountsArithmetic.fromNumber(1, root.swapAdaptor.toToken.decimals)).toString())

            // calculation needed for total fees
            gasTimeEstimate = txRoutes2.gasTimeEstimate
            totalTokenFeesInFiat = gasTimeEstimate.totalTokenFees * root.swapAdaptor.fromToken.marketDetails.currencyPrice.amount
            totalFees = root.swapAdaptor.currencyStore.getFiatValue(gasTimeEstimate.totalFeesInNativeCrypto, Constants.ethToken) + totalTokenFeesInFiat

            compare(root.swapAdaptor.swapOutputData.totalFees, totalFees)
            compare(root.swapAdaptor.swapOutputData.approvalNeeded, true)
            compare(root.swapAdaptor.swapOutputData.hasError, false)

            // fee-reservation interplay: the adaptor derives maxFeesToReserveRaw
            // from the best path's max gas fees (independent of owned balance)
            let bestPath = SQUtils.ModelUtils.get(txRoutes2.suggestedRoutes, 0, "route")
            const totalMaxFees = Math.ceil(bestPath.gasFees.maxFeePerGasM * bestPath.gasAmount)
            const totalMaxFeesInEth = SQUtils.AmountsArithmetic.div(
                                        SQUtils.AmountsArithmetic.fromString(totalMaxFees),
                                        SQUtils.AmountsArithmetic.fromNumber(1, 9))
            const amountToReserve = SQUtils.AmountsArithmetic.times(totalMaxFeesInEth, SQUtils.AmountsArithmetic.fromExponent(18)).toString()
            compare(root.swapAdaptor.swapOutputData.maxFeesToReserveRaw, amountToReserve)
            verify(!errorTag.visible)
            verify(signButton.enabled)
            compare(signButton.text, qsTr("Approve %1").arg(root.swapAdaptor.fromToken.symbol))

            // verfy input and output panels
            waitForRendering(receivePanel)
            verify(payPanel.valueValid)
            verify(!payPanel.mainInputLoading)
            verify(!payPanel.bottomTextLoading)
            verify(!receivePanel.mainInputLoading)
            verify(!receivePanel.bottomTextLoading)
            verify(!receivePanel.interactive)
            compare(receivePanel.selectedHoldingId, root.swapFormData.toGroupKey)
            compare(receivePanel.value, root.swapStore.getWei2Eth(txRoutes2.amountToReceive, root.swapAdaptor.toToken.decimals))
            compare(receivePanel.rawValue,
                    SQUtils.AmountsArithmetic.times(
                        SQUtils.AmountsArithmetic.fromString(root.swapAdaptor.swapOutputData.toTokenAmount),
                        SQUtils.AmountsArithmetic.fromNumber(1, root.swapAdaptor.toToken.decimals)
                        ).toFixed())
        }

        function test_modal_pay_input_default() {
            if (root.swapFormData.selectedNetworkChainId === -1) {
                root.swapFormData.selectedNetworkChainId = 1
            }

            // Launch popup
            launchAndVerfyModal()

            const payPanel = findChild(controlUnderTest, "payPanel")
            verify(!!payPanel)
            const amountToSendInput = findChild(payPanel, "amountToSendInput")
            verify(!!amountToSendInput)
            const bottomItemText = findChild(payPanel, "bottomItemText")
            verify(!!bottomItemText)
            const holdingSelector = findChild(payPanel, "swapPayHoldingSelector")
            verify(!!holdingSelector)
            const balanceLine = findChild(payPanel, "balanceLine")
            verify(!!balanceLine)
            // the button loads another content item once selected: wait for it
            tryCompare(holdingSelector, "isSelected", true)
            const tokenSelectorContentItemText = findChild(payPanel, "tokenSelectorContentItemText")
            verify(!!tokenSelectorContentItemText)
            const payTokenModel = payPanel.tokenSelectorModel
            verify(!!payTokenModel)
            const defaultToken = SQUtils.ModelUtils.getByKey(payTokenModel, "key", root.swapFormData.fromGroupKey)
            verify(!!defaultToken)

            waitForRendering(controlUnderTest.contentItem)

            // check default states for the from input selector
            verify(amountToSendInput.interactive)
            compare(amountToSendInput.text, "")
            verify(amountToSendInput.cursorVisible)
            compare(amountToSendInput.placeholderText, LocaleUtils.numberToLocaleString(0))
            compare(bottomItemText.text, approx(root.swapAdaptor.currencyStore.formatCurrencyAmount(0, root.swapAdaptor.currencyStore.currentCurrency)))
            compare(tokenSelectorContentItemText.text, defaultToken.symbol)
            verify(balanceLine.visible)
            compare(payPanel.selectedHoldingId, root.swapFormData.fromGroupKey)
            compare(payPanel.value, 0)
            compare(payPanel.rawValue, "0")
            verify(!payPanel.valueValid)

            closeAndVerfyModal()
        }

        function test_modal_pay_input_presetValues() {
            // try setting value before popup is launched and check values
            let valueToExchange = 0.001
            let valueToExchangeString = valueToExchange.toString()

            let walletAccounts = getProcessedAccountsModel()

            root.swapFormData.selectedAccountAddress = walletAccounts.get(0).address
            root.swapFormData.selectedNetworkChainId = root.swapAdaptor.filteredFlatNetworksModel.get(0).chainId
            root.swapFormData.fromGroupKey = sttGroupKey
            root.swapFormData.fromTokenAmount = valueToExchangeString

            // Launch popup
            launchAndVerfyModal()

            waitForItemPolished(controlUnderTest.contentItem)

            const payPanel = findChild(controlUnderTest, "payPanel")
            verify(!!payPanel)
            waitForRendering(payPanel)
            const amountToSendInput = findChild(payPanel, "amountToSendInput")
            verify(!!amountToSendInput)
            const bottomItemText = findChild(payPanel, "bottomItemText")
            verify(!!bottomItemText)
            const holdingSelector = findChild(payPanel, "swapPayHoldingSelector")
            verify(!!holdingSelector)
            const balanceLine = findChild(payPanel, "balanceLine")
            verify(!!balanceLine)
            const balanceCryptoText = findChild(payPanel, "balanceCryptoText")
            verify(!!balanceCryptoText)
            // the button loads another content item once selected: wait for it
            tryCompare(holdingSelector, "isSelected", true)
            const tokenSelectorContentItemText = findChild(payPanel, "tokenSelectorContentItemText")
            verify(!!tokenSelectorContentItemText)
            const tokenSelectorIcon = findChild(payPanel, "tokenSelectorIcon")
            verify(!!tokenSelectorIcon)
            const payTokenModel = payPanel.tokenSelectorModel
            verify(!!payTokenModel)

            const expectedToken = SQUtils.ModelUtils.getByKey(payTokenModel, "key", sttGroupKey)
            verify(amountToSendInput.interactive)
            tryCompare(amountToSendInput, "text", valueToExchangeString)
            compare(amountToSendInput.placeholderText, LocaleUtils.numberToLocaleString(0))
            tryCompare(amountToSendInput, "cursorVisible", true)
            tryCompare(bottomItemText, "text", approx(root.swapAdaptor.currencyStore.formatCurrencyAmount(valueToExchange * expectedToken.cryptoPrice, root.swapAdaptor.currencyStore.currentCurrency)))
            tryCompare(tokenSelectorContentItemText, "text", expectedToken.symbol)
            const expectedIconSource = expectedToken.logoUri || Constants.tokenIcon(expectedToken.symbol)
            compare(tokenSelectorIcon.image.source, expectedIconSource)
            verify(tokenSelectorIcon.visible)
            verify(balanceLine.visible)
            compare(balanceCryptoText.text, root.swapAdaptor.currencyStore.formatCurrencyAmount(payPanel.maxCryptoBalance, expectedToken.symbol, {noSymbol: true, roundingMode: LocaleUtils.RoundingMode.Down}))
            compare(payPanel.maxSafeCryptoValue, WalletUtils.calculateMaxSafeSendAmount(payPanel.maxCryptoBalance, expectedToken.symbol, root.swapFormData.selectedNetworkChainId))
            compare(payPanel.selectedHoldingId, expectedToken.key)
            compare(payPanel.value, valueToExchange)
            compare(payPanel.rawValue, SQUtils.AmountsArithmetic.fromNumber(valueToExchangeString, expectedToken.decimals).toString())
            tryCompare(payPanel, "valueValid", expectedToken.currentBalance > 0)

            closeAndVerfyModal()
        }

        function test_modal_pay_input_wrong_value_1() {
            let walletAccounts = getProcessedAccountsModel()

            let invalidValues = ["ABC", "0.0.010201", "12PASA", "100,9.01"]
            for (let i =0; i<invalidValues.length; i++) {
                let invalidValue = invalidValues[i]
                // try setting value before popup is launched and check values
                root.swapFormData.selectedAccountAddress = walletAccounts.get(0).address
                root.swapFormData.selectedNetworkChainId = root.swapAdaptor.filteredFlatNetworksModel.get(0).chainId
                root.swapFormData.fromGroupKey = ""
                root.swapFormData.fromTokenAmount = invalidValue

                // Launch popup
                launchAndVerfyModal()

                const payPanel = findChild(controlUnderTest, "payPanel")
                verify(!!payPanel)
                const amountToSendInput = findChild(payPanel, "amountToSendInput")
                verify(!!amountToSendInput)
                const bottomItemText = findChild(payPanel, "bottomItemText")
                verify(!!bottomItemText)
                const holdingSelector = findChild(payPanel, "swapPayHoldingSelector")
                verify(!!holdingSelector)
                const balanceLine = findChild(payPanel, "balanceLine")
                verify(!!balanceLine)

                waitForRendering(payPanel)
                const payTokenModel = payPanel.tokenSelectorModel
                verify(!!payTokenModel)
                verify(amountToSendInput.interactive)
                compare(amountToSendInput.placeholderText, LocaleUtils.numberToLocaleString(0))
                verify(amountToSendInput.cursorVisible)
                compare(bottomItemText.text, approx(root.swapAdaptor.currencyStore.formatCurrencyAmount(0, root.swapAdaptor.currencyStore.currentCurrency)))
                const defaultTokenEntry = SQUtils.ModelUtils.getByKey(payTokenModel, "key", root.swapFormData.defaultFromGroupKey)
                // the button loads another content item once selected: wait for the right one
                tryCompare(holdingSelector, "isSelected", !!defaultTokenEntry)
                const tokenSelectorContentItemText = findChild(payPanel, "tokenSelectorContentItemText")
                verify(!!tokenSelectorContentItemText)
                compare(tokenSelectorContentItemText.text, defaultTokenEntry ? defaultTokenEntry.symbol : "")
                verify(balanceLine.visible)
                compare(payPanel.selectedHoldingId, root.swapFormData.defaultFromGroupKey)
                compare(payPanel.value, 0)
                compare(payPanel.rawValue, SQUtils.AmountsArithmetic.fromNumber("0", 0).toString())
                verify(!payPanel.valueValid)

                closeAndVerfyModal()
            }
        }

        function test_modal_pay_input_wrong_value_2() {
            let walletAccounts = getProcessedAccountsModel()

            // try setting value before popup is launched and check values
            let valueToExchange = 100
            let valueToExchangeString = valueToExchange.toString()
            root.swapFormData.selectedAccountAddress = walletAccounts.get(0).address
            root.swapFormData.selectedNetworkChainId = root.swapAdaptor.filteredFlatNetworksModel.get(0).chainId
            root.swapFormData.fromGroupKey = sttGroupKey
            root.swapFormData.fromTokenAmount = valueToExchangeString

            // Launch popup
            launchAndVerfyModal()

            waitForItemPolished(controlUnderTest.contentItem)

            const payPanel = findChild(controlUnderTest, "payPanel")
            verify(!!payPanel)
            waitForRendering(payPanel)
            const amountToSendInput = findChild(payPanel, "amountToSendInput")
            verify(!!amountToSendInput)
            const bottomItemText = findChild(payPanel, "bottomItemText")
            verify(!!bottomItemText)
            const holdingSelector = findChild(payPanel, "swapPayHoldingSelector")
            verify(!!holdingSelector)
            const balanceLine = findChild(payPanel, "balanceLine")
            verify(!!balanceLine)
            const balanceCryptoText = findChild(payPanel, "balanceCryptoText")
            verify(!!balanceCryptoText)
            // the button loads another content item once selected: wait for it
            tryCompare(holdingSelector, "isSelected", true)
            const tokenSelectorContentItemText = findChild(payPanel, "tokenSelectorContentItemText")
            verify(!!tokenSelectorContentItemText)
            const tokenSelectorIcon = findChild(payPanel, "tokenSelectorIcon")
            verify(!!tokenSelectorIcon)
            const payTokenModel = payPanel.tokenSelectorModel
            verify(!!payTokenModel)
            const expectedToken = SQUtils.ModelUtils.getByKey(payTokenModel, "key", sttGroupKey)
            verify(amountToSendInput.interactive)
            compare(amountToSendInput.text, valueToExchangeString)
            compare(amountToSendInput.placeholderText, LocaleUtils.numberToLocaleString(0))
            tryCompare(amountToSendInput, "cursorVisible", true)
            tryCompare(bottomItemText, "text", approx(root.swapAdaptor.currencyStore.formatCurrencyAmount(valueToExchange * expectedToken.cryptoPrice, root.swapAdaptor.currencyStore.currentCurrency)))
            compare(tokenSelectorContentItemText.text, expectedToken.symbol)
            const expectedIconSource = expectedToken.logoUri || Constants.tokenIcon(expectedToken.symbol)
            compare(tokenSelectorIcon.image.source, expectedIconSource)
            verify(tokenSelectorIcon.visible)
            verify(balanceLine.visible)
            compare(balanceCryptoText.text, root.swapAdaptor.currencyStore.formatCurrencyAmount(payPanel.maxCryptoBalance, expectedToken.symbol, {noSymbol: true, roundingMode: LocaleUtils.RoundingMode.Down}))
            compare(payPanel.maxSafeCryptoValue, WalletUtils.calculateMaxSafeSendAmount(payPanel.maxCryptoBalance, expectedToken.symbol, root.swapFormData.selectedNetworkChainId))
            compare(payPanel.selectedHoldingId, expectedToken.key)
            compare(payPanel.value, valueToExchange)
            compare(payPanel.rawValue, SQUtils.AmountsArithmetic.fromNumber(valueToExchangeString, expectedToken.decimals).toString())
            // NOTE: the amount-exceeds-owned-balance -> invalid assertion is dropped
            // here — it needs the producer's per-account owned-balance join, which the
            // storybook stub can't reproduce; covered by the Nim model/builder tests.

            closeAndVerfyModal()
        }

        function test_modal_receive_input_default() {
            if (root.swapFormData.selectedNetworkChainId === -1) {
                root.swapFormData.selectedNetworkChainId = 1
            }

            // Launch popup
            launchAndVerfyModal()

            const receivePanel = findChild(controlUnderTest, "receivePanel")
            verify(!!receivePanel)
            waitForRendering(receivePanel)
            const amountToSendInput = findChild(receivePanel, "amountToSendInput")
            verify(!!amountToSendInput)
            const bottomItemText = findChild(receivePanel, "bottomItemText")
            verify(!!bottomItemText)
            const holdingSelector = findChild(receivePanel, "swapReceiveHoldingSelector")
            verify(!!holdingSelector)
            const tokenSelectorContentItemText = findChild(receivePanel, "tokenSelectorContentItemText")
            verify(!!tokenSelectorContentItemText)

            // check default states for the from input selector
            compare(amountToSendInput.text, "")
            // TODO: this should be come interactive under https://github.com/status-im/status-desktop/issues/15095
            verify(!amountToSendInput.interactive)
            verify(!amountToSendInput.cursorVisible)
            compare(amountToSendInput.placeholderText, LocaleUtils.numberToLocaleString(0))
            tryCompare(bottomItemText, "text", approx(root.swapAdaptor.currencyStore.formatCurrencyAmount(0, root.swapAdaptor.currencyStore.currentCurrency)))
            compare(tokenSelectorContentItemText.text, Constants.ethToken)
            compare(receivePanel.selectedHoldingId, Constants.ethGroupKey)
            compare(receivePanel.value, 0)
            compare(receivePanel.rawValue, "0")
            verify(!receivePanel.valueValid)

            closeAndVerfyModal()
        }

        function test_modal_receive_input_presetValues() {
            let walletAccounts = getProcessedAccountsModel()

            let valueToReceive = 0.001
            let valueToReceiveString = valueToReceive.toString()
            // try setting value before popup is launched and check values
            root.swapFormData.selectedAccountAddress = walletAccounts.get(0).address
            root.swapFormData.selectedNetworkChainId = 11155420
            root.swapFormData.toGroupKey = sttGroupKey
            root.swapFormData.toTokenAmount = valueToReceiveString

            // Launch popup
            launchAndVerfyModal()

            waitForItemPolished(controlUnderTest.contentItem)

            const receivePanel = findChild(controlUnderTest, "receivePanel")
            verify(!!receivePanel)
            waitForRendering(receivePanel)
            const amountToSendInput = findChild(receivePanel, "amountToSendInput")
            verify(!!amountToSendInput)
            const bottomItemText = findChild(receivePanel, "bottomItemText")
            verify(!!bottomItemText)
            const holdingSelector = findChild(receivePanel, "swapReceiveHoldingSelector")
            verify(!!holdingSelector)
            const tokenSelectorContentItemText = findChild(receivePanel, "tokenSelectorContentItemText")
            verify(!!tokenSelectorContentItemText)
            const tokenSelectorIcon = findChild(receivePanel, "tokenSelectorIcon")
            verify(!!tokenSelectorIcon)
            const payTokenModel = receivePanel.tokenSelectorModel
            verify(!!payTokenModel)

            let expectedToken = SQUtils.ModelUtils.getByKey(payTokenModel, "key", sttGroupKey)
            // TODO: this should be come interactive under https://github.com/status-im/status-desktop/issues/15095
            verify(!amountToSendInput.interactive)
            verify(!amountToSendInput.cursorVisible)
            compare(amountToSendInput.text, valueToReceive.toLocaleString(Qt.locale(), 'f', -128))
            compare(amountToSendInput.placeholderText, LocaleUtils.numberToLocaleString(0))
            tryCompare(bottomItemText, "text", approx(root.swapAdaptor.currencyStore.formatCurrencyAmount(valueToReceive * expectedToken.cryptoPrice, root.swapAdaptor.currencyStore.currentCurrency)))
            compare(tokenSelectorContentItemText.text, expectedToken.symbol)
            const expectedIconSource = expectedToken.logoUri || Constants.tokenIcon(expectedToken.symbol)
            compare(tokenSelectorIcon.image.source, expectedIconSource)
            verify(tokenSelectorIcon.visible)
            compare(receivePanel.selectedHoldingId, expectedToken.key)
            compare(receivePanel.value, valueToReceive)
            compare(receivePanel.rawValue, SQUtils.AmountsArithmetic.fromNumber(valueToReceiveString, expectedToken.decimals).toString())
            verify(receivePanel.valueValid)

            closeAndVerfyModal()
        }

        function test_modal_max_button_click_with_no_preset_pay_value() {
            launchAndVerfyModal()

            let walletAccounts = getProcessedAccountsModel()

            root.swapFormData.selectedAccountAddress = walletAccounts.get(1).address
            formValuesChanged.clear()

            root.swapFormData.selectedNetworkChainId = root.swapAdaptor.filteredFlatNetworksModel.get(0).chainId
            root.swapFormData.selectedAccountAddress = walletAccounts.get(0).address
            root.swapFormData.fromGroupKey = ethGroupKey
            root.swapFormData.toGroupKey = sttGroupKey

            formValuesChanged.wait()

            const payPanel = findChild(controlUnderTest, "payPanel")
            verify(!!payPanel)
            const balanceLine = findChild(payPanel, "balanceLine")
            verify(!!balanceLine)
            const amountToSendInput = findChild(payPanel, "amountToSendInput")
            verify(!!amountToSendInput)
            const bottomItemText = findChild(payPanel, "bottomItemText")
            verify(!!bottomItemText)
            const payPanelAssetsModel = payPanel.tokenSelectorModel
            verify(!!payPanelAssetsModel)
            const amountSlider = findChild(controlUnderTest, "amountSlider")
            verify(!!amountSlider)

            waitForRendering(payPanel, 200)

            let expectedToken =  SQUtils.ModelUtils.getByKey(payPanelAssetsModel, "key", ethGroupKey)

            verify(balanceLine.visible)
            let maxPossibleValue = WalletUtils.calculateMaxSafeSendAmount(payPanel.maxCryptoBalance, expectedToken.symbol, root.swapFormData.selectedNetworkChainId)
            compare(payPanel.maxSafeCryptoValue, maxPossibleValue)
            tryCompare(amountSlider, "to", maxPossibleValue)
            verify(amountToSendInput.interactive)
            verify(amountToSendInput.cursorVisible)
            compare(amountToSendInput.text, "")
            compare(amountToSendInput.placeholderText, LocaleUtils.numberToLocaleString(0))
            compare(bottomItemText.text, approx(root.swapAdaptor.currencyStore.formatCurrencyAmount(0, root.swapAdaptor.currencyStore.currentCurrency)))

            payPanel.setAmount(payPanel.maxSafeCryptoValue)
            waitForItemPolished(payPanel)

            formValuesChanged.wait()

            verify(amountToSendInput.interactive)
            verify(amountToSendInput.cursorVisible)
            if (maxPossibleValue > 0)
                fuzzyCompare(parseFloat(amountToSendInput.delocalized), maxPossibleValue, 1e-6)
            else
                compare(amountToSendInput.text, "")
            tryCompare(bottomItemText, "text", approx(root.swapAdaptor.currencyStore.formatCurrencyAmount(maxPossibleValue * expectedToken.cryptoPrice, root.swapAdaptor.currencyStore.currentCurrency)))

            closeAndVerfyModal()
        }

        function test_modal_pay_input_switching_accounts() {

            let walletAccounts = getProcessedAccountsModel()

            // test with pay value being set and not set
            let payValuesToTestWith = ["", "0.2"]

            for (let index = 0; index < payValuesToTestWith.length; index++) {
                let valueToExchangeString = payValuesToTestWith[index]
                let valueToExchange = Number(valueToExchangeString)

                // Asset chosen but no pay value set state -------------------------------------------------------------------------------
                root.swapFormData.fromTokenAmount = valueToExchangeString
                root.swapFormData.selectedAccountAddress = walletAccounts.get(0).address
                root.swapFormData.selectedNetworkChainId = root.swapAdaptor.filteredFlatNetworksModel.get(0).chainId
                root.swapFormData.fromGroupKey = sttGroupKey

                // Launch popup
                launchAndVerfyModal()

                const payPanel = findChild(controlUnderTest, "payPanel")
                verify(!!payPanel)
                const balanceLine = findChild(payPanel, "balanceLine")
                verify(!!balanceLine)
                const amountToSendInput = findChild(payPanel, "amountToSendInput")
                verify(!!amountToSendInput)

                const errorTag = findChild(controlUnderTest, "errorTag")
                verify(!!errorTag)

                for (let i=0; i< walletAccounts.count; i++) {
                    root.swapFormData.selectedAccountAddress = walletAccounts.get(i).address

                    waitForRendering(payPanel)

                    const payTokenModel = payPanel.tokenSelectorModel
                    verify(!!payTokenModel)

                    let expectedToken = SQUtils.ModelUtils.getByKey(payTokenModel, "key", sttGroupKey)

                    // check states for the pay input selector
                    tryCompare(balanceLine, "visible", true)
                    let maxPossibleValue = WalletUtils.calculateMaxSafeSendAmount(expectedToken.currentBalance, expectedToken.symbol)
                    tryCompare(payPanel, "maxSafeCryptoValue", WalletUtils.calculateMaxSafeSendAmount(payPanel.maxCryptoBalance, expectedToken.symbol, root.swapFormData.selectedNetworkChainId))
                    compare(payPanel.selectedHoldingId, expectedToken.key)
                    tryCompare(payPanel, "valueValid", !!valueToExchangeString && valueToExchange <= maxPossibleValue)

                    tryCompare(payPanel, "value", valueToExchange)
                    compare(payPanel.rawValue, !!valueToExchangeString ? SQUtils.AmountsArithmetic.fromNumber(valueToExchangeString, expectedToken.decimals).toString(): "0")

                    // check if tag is visible in case amount entered to exchange is greater than max balance to send
                    let amountEnteredGreaterThanMaxBalance = valueToExchange > maxPossibleValue
                    let errortext = amountEnteredGreaterThanMaxBalance ? qsTr("Insufficient funds for swap"): qsTr("An error has occured, please try again")
                    compare(errorTag.visible, amountEnteredGreaterThanMaxBalance)
                    compare(errorTag.text, root.swapAdaptor.errorMessage)
                    compare(errorTag.buttonText, root.swapAdaptor.isTokenBalanceInsufficient ? qsTr("Add assets") : qsTr("Add ETH"))
                    compare(errorTag.buttonVisible, amountEnteredGreaterThanMaxBalance)
                }

                closeAndVerfyModal()
            }
        }

        // the slider tracks the pay amount within the pay token's range: the
        // exchange button keeps the entered amount but swaps in a token with a
        // different balance, and an amount above that balance parks the slider
        // at 100% rather than at whatever position the old range left it in
        function test_slider_follows_pay_amount_across_exchange() {
            const walletAccounts = getProcessedAccountsModel()
            root.swapAdaptor.reset()
            root.swapFormData.selectedNetworkChainId = root.swapAdaptor.filteredFlatNetworksModel.get(0).chainId
            root.swapFormData.selectedAccountAddress = walletAccounts.get(0).address
            root.swapFormData.fromGroupKey = sttGroupKey
            root.swapFormData.toGroupKey = ethGroupKey

            launchAndVerfyModal()

            const payPanel = findChild(controlUnderTest, "payPanel")
            verify(!!payPanel)
            const amountSlider = findChild(controlUnderTest, "amountSlider")
            verify(!!amountSlider)
            const amountPercent = findChild(controlUnderTest, "amountPercent")
            verify(!!amountPercent)
            const swapExchangeButton = findChild(controlUnderTest, "swapExchangeButton")
            verify(!!swapExchangeButton)
            waitForRendering(payPanel)

            tryVerify(() => payPanel.maxSafeCryptoValue > 0)
            const sttMax = payPanel.maxSafeCryptoValue
            payPanel.setAmount(sttMax)
            tryCompare(amountSlider, "value", sttMax)
            compare(amountPercent.text, "100%")

            swapExchangeButton.clicked()
            waitForRendering(payPanel)

            // the amount is kept, the range is now the ETH balance
            tryVerify(() => payPanel.maxSafeCryptoValue > 0 && payPanel.maxSafeCryptoValue !== sttMax)
            fuzzyCompare(payPanel.value, sttMax, 1e-9)
            tryCompare(amountSlider, "to", payPanel.maxSafeCryptoValue)
            tryCompare(amountSlider, "value", Math.min(sttMax, payPanel.maxSafeCryptoValue))

            // an amount above the balance: "Insufficient funds", slider at 100%
            payPanel.setAmount(payPanel.maxSafeCryptoValue * 2)
            tryVerify(() => payPanel.amountEnteredGreaterThanBalance)
            tryCompare(amountSlider, "value", amountSlider.to)
            compare(amountPercent.text, "100%")

            // the range shrinks while a quote is pending (fees reserved from
            // the old route, balance not resolved yet) and grows back: the
            // slider must follow the range back up, not stay where the
            // shrunken range clamped it
            const fullRange = payPanel.maxSafeCryptoValue
            payPanel.cryptoFeesToReserve = payPanel.maxCryptoBalance * 1e18 // raw wei, the whole balance
            tryVerify(() => payPanel.maxSafeCryptoValue < fullRange)
            tryCompare(amountSlider, "value", amountSlider.to)
            payPanel.cryptoFeesToReserve = 0
            tryCompare(payPanel, "maxSafeCryptoValue", fullRange)
            tryCompare(amountSlider, "to", fullRange)
            tryCompare(amountSlider, "value", fullRange)
            compare(amountPercent.text, "100%")

            // back within range: the slider follows the amount again
            payPanel.setAmount(payPanel.maxSafeCryptoValue / 2)
            tryCompare(amountSlider, "value", payPanel.maxSafeCryptoValue / 2)
            compare(amountPercent.text, "50%")

            closeAndVerfyModal()
        }

        function test_modal_exchange_button_enabled_state_data() {
            return [
                        {fromToken: "", fromTokenAmount: "", toToken: "", toTokenAmount: ""},
                        {fromToken: "", fromTokenAmount: "", toToken: sttGroupKey, toTokenAmount: ""},
                        {fromToken: ethGroupKey, fromTokenAmount: "", toToken: "", toTokenAmount: ""},
                        {fromToken: ethGroupKey, fromTokenAmount: "", toToken: sttGroupKey, toTokenAmount: ""},
                        {fromToken: ethGroupKey, fromTokenAmount: "100", toToken: sttGroupKey, toTokenAmount: ""},
                        {fromToken: ethGroupKey, fromTokenAmount: "", toToken: sttGroupKey, toTokenAmount: "50"},
                        {fromToken: ethGroupKey, fromTokenAmount: "100", toToken: sttGroupKey, toTokenAmount: "50"},
                        {fromToken: "", fromTokenAmount: "", toToken: "", toTokenAmount: "50"},
                        {fromToken: "", fromTokenAmount: "100", toToken: "", toTokenAmount: ""}
                    ]
        }

        function test_modal_exchange_button_enabled_state(data) {
            // Launch popup
            launchAndVerfyModal()
            const swapExchangeButton = findChild(controlUnderTest, "swapExchangeButton")
            verify(!!swapExchangeButton)

            root.swapFormData.fromGroupKey = data.fromToken
            root.swapFormData.fromTokenAmount = data.fromTokenAmount
            root.swapFormData.toGroupKey = data.toToken
            root.swapFormData.toTokenAmount = data.toTokenAmount

            tryCompare(swapExchangeButton, "enabled", !!data.fromToken || !!data.toToken)
        }

        function test_modal_exchange_button_default_state_data() {
            return [
                        {fromToken: "", fromTokenAmount: "", toToken: "", toTokenAmount: ""},
                        {fromToken: "", fromTokenAmount: "", toToken: sttGroupKey, toTokenAmount: ""},
                        {fromToken: ethGroupKey, fromTokenAmount: "", toToken: "", toTokenAmount: ""},
                        {fromToken: ethGroupKey, fromTokenAmount: "", toToken: sttGroupKey, toTokenAmount: ""},
                        {fromToken: ethGroupKey, fromTokenAmount: "100", toToken: sttGroupKey, toTokenAmount: ""},
                        {fromToken: ethGroupKey, fromTokenAmount: "", toToken: sttGroupKey, toTokenAmount: "50"},
                        {fromToken: ethGroupKey, fromTokenAmount: "100", toToken: sttGroupKey, toTokenAmount: "50"},
                        {fromToken: "", fromTokenAmount: "", toToken: "", toTokenAmount: "50"},
                        {fromToken: "", fromTokenAmount: "100", toToken: "", toTokenAmount: ""}
                    ]
        }

        function test_modal_exchange_button_default_state(data) {
            const payPanel = findChild(controlUnderTest, "payPanel")
            verify(!!payPanel)
            const receivePanel = findChild(controlUnderTest, "receivePanel")
            verify(!!receivePanel)
            const swapExchangeButton = findChild(controlUnderTest, "swapExchangeButton")
            verify(!!swapExchangeButton)

            const payAmountToSendInput = findChild(payPanel, "amountToSendInput")
            verify(!!payAmountToSendInput)
            const payBottomItemText = findChild(payPanel, "bottomItemText")
            verify(!!payBottomItemText)
            const balanceLine = findChild(payPanel, "balanceLine")
            verify(!!balanceLine)

            const receiveAmountToSendInput = findChild(receivePanel, "amountToSendInput")
            verify(!!receiveAmountToSendInput)
            const receiveBottomItemText = findChild(receivePanel, "bottomItemText")
            verify(!!receiveBottomItemText)

            let walletAccounts = getProcessedAccountsModel()

            root.swapAdaptor.reset()

            // set network and address by default same
            root.swapFormData.selectedNetworkChainId = root.swapAdaptor.filteredFlatNetworksModel.get(0).chainId
            root.swapFormData.selectedAccountAddress = walletAccounts.get(0).address
            root.swapFormData.fromGroupKey = data.fromToken
            // the handler names the pay token through the default too, which keeps
            // the receive default off it (ETH on both sides is never a valid state)
            if (!!data.fromToken) {
                root.swapFormData.defaultFromGroupKey = data.fromToken
                root.swapFormData.defaultToGroupKey = root.swapFormData.getDefaultToGroupKey(root.swapFormData.toNetworkChainId)
            }
            root.swapFormData.fromTokenAmount = data.fromTokenAmount
            root.swapFormData.toGroupKey = data.toToken
            root.swapFormData.toTokenAmount = data.toTokenAmount

            // Launch popup
            launchAndVerfyModal()
            waitForRendering(payPanel)
            waitForRendering(receivePanel)
            waitForRendering(payAmountToSendInput)

            let expectedFromTokenKey = !!data.fromToken ? data.fromToken : root.swapFormData.defaultFromGroupKey
            let expectedToTokenKey = !!data.toToken ? data.toToken : root.swapFormData.defaultToGroupKey
            const payTokenModel = payPanel.tokenSelectorModel
            verify(!!payTokenModel)
            const receiveTokenModel = receivePanel.tokenSelectorModel
            verify(!!receiveTokenModel)
            const expectedFromToken = !!expectedFromTokenKey ? SQUtils.ModelUtils.getByKey(payTokenModel, "key", expectedFromTokenKey) : null
            const expectedToToken = !!expectedToTokenKey ? SQUtils.ModelUtils.getByKey(receiveTokenModel, "key", expectedToTokenKey) : null
            let expectedFromTokenIcon = !!expectedFromToken ? expectedFromToken.logoUri : ""
            let expectedToTokenIcon = !!expectedToToken ? expectedToToken.logoUri : ""

            let paytokenSelectorContentItemText = findChild(payPanel, "tokenSelectorContentItemText")
            verify(!!paytokenSelectorContentItemText)
            let paytokenSelectorIcon = findChild(payPanel, "tokenSelectorIcon")
            verify(!!paytokenSelectorIcon === !!expectedFromTokenKey)
            let receivetokenSelectorContentItemText = findChild(receivePanel, "tokenSelectorContentItemText")
            verify(!!receivetokenSelectorContentItemText)
            let receivetokenSelectorIcon = findChild(receivePanel, "tokenSelectorIcon")
            verify(!!receivetokenSelectorIcon === !!expectedToTokenKey)

            // verify pay values
            compare(payPanel.groupKey, expectedFromTokenKey)
            compare(payPanel.tokenAmount, data.fromTokenAmount)
            verify(payAmountToSendInput.cursorVisible)
            compare(paytokenSelectorContentItemText.text, expectedFromToken ? expectedFromToken.symbol : qsTr("Select asset"))
            compare(!!payPanel.groupKey , !!paytokenSelectorIcon)
            if(!!paytokenSelectorIcon) {
                compare(paytokenSelectorIcon.image.source, expectedFromTokenIcon)
            }
            verify(!!expectedFromTokenKey ? balanceLine.visible: !balanceLine.visible)

            // verify receive values
            compare(receivePanel.groupKey, expectedToTokenKey)
            compare(receivePanel.tokenAmount, data.toTokenAmount)
            verify(!receiveAmountToSendInput.cursorVisible)
            compare(receivetokenSelectorContentItemText.text, expectedToToken ? expectedToToken.symbol : qsTr("Select asset"))
            if(!!receivetokenSelectorIcon) {
                compare(receivetokenSelectorIcon.image.source, expectedToTokenIcon)
            }

            // click exchange button
            swapExchangeButton.clicked()
            waitForRendering(payPanel)
            waitForRendering(receivePanel)

            // verify form values: tokens swap sides, but the ENTERED amount
            // stays on the pay side and the receive amount (a quote for the
            // old direction) is cleared pending a fresh quote
            compare(root.swapFormData.fromGroupKey, expectedToTokenKey)
            compare(root.swapFormData.fromTokenAmount, data.fromTokenAmount)
            compare(root.swapFormData.toGroupKey, expectedFromTokenKey)
            compare(root.swapFormData.toTokenAmount, "")

            paytokenSelectorContentItemText = findChild(payPanel, "tokenSelectorContentItemText")
            verify(!!paytokenSelectorContentItemText)
            paytokenSelectorIcon = findChild(payPanel, "tokenSelectorIcon")
            compare(!!root.swapFormData.fromGroupKey , !!paytokenSelectorIcon)
            receivetokenSelectorContentItemText = findChild(receivePanel, "tokenSelectorContentItemText")
            verify(!!receivetokenSelectorContentItemText)
            receivetokenSelectorIcon = findChild(receivePanel, "tokenSelectorIcon")
            compare(!!root.swapFormData.toGroupKey, !!receivetokenSelectorIcon)

            // verify pay values
            compare(payPanel.groupKey, expectedToTokenKey)
            compare(payPanel.tokenAmount, data.fromTokenAmount)
            verify(payAmountToSendInput.cursorVisible)
            const swappedFromToken = !!root.swapFormData.fromGroupKey ? SQUtils.ModelUtils.getByKey(payTokenModel, "key", root.swapFormData.fromGroupKey) : null
            const swappedToToken = !!root.swapFormData.toGroupKey ? SQUtils.ModelUtils.getByKey(receiveTokenModel, "key", root.swapFormData.toGroupKey) : null
            compare(paytokenSelectorContentItemText.text, swappedFromToken ? swappedFromToken.symbol : qsTr("Select asset"))
            if(!!paytokenSelectorIcon) {
                compare(paytokenSelectorIcon.image.source, swappedFromToken ? swappedFromToken.logoUri : "")
            }
            verify(!!payPanel.groupKey ? balanceLine.visible: !balanceLine.visible)

            // verify receive values
            compare(receivePanel.groupKey, expectedFromTokenKey)
            compare(receivePanel.tokenAmount, "")
            verify(!receiveAmountToSendInput.cursorVisible)
            compare(receivetokenSelectorContentItemText.text, swappedToToken ? swappedToToken.symbol : qsTr("Select asset"))
            if(!!receivetokenSelectorIcon) {
                compare(receivetokenSelectorIcon.image.source, swappedToToken ? swappedToToken.logoUri : "")
            }

            closeAndVerfyModal()
        }

        function test_approval_flow_button_states() {
            root.swapAdaptor.reset()

            // Launch popup
            launchAndVerfyModal()

            const strategyFees = findChild(controlUnderTest, "strategyFees")
            verify(!!strategyFees)
            const signButton = findChild(controlUnderTest, "signButton")
            verify(!!signButton)
            const errorTag = findChild(controlUnderTest, "errorTag")
            verify(!!errorTag)
            const payPanel = findChild(controlUnderTest, "payPanel")
            verify(!!payPanel)
            const receivePanel = findChild(controlUnderTest, "receivePanel")
            verify(!!receivePanel)

            verify(!signButton.interactive)
            verify(!errorTag.visible)

            // set input values in the form correctly
            root.swapFormData.fromGroupKey = sttGroupKey
            formValuesChanged.wait()
            root.swapFormData.toGroupKey = root.swapAdaptor.walletAssetsStore.walletTokensStore.tokenGroupsModel.get(1).key
            root.swapFormData.fromTokenAmount = "0.001"
            formValuesChanged.wait()
            root.swapFormData.selectedNetworkChainId = 11155420
            formValuesChanged.wait()
            root.swapFormData.selectedAccountAddress = "0x7F47C2e18a4BBf5487E6fb082eC2D9Ab0E6d7240"
            formValuesChanged.wait()

            // wait for fetchSuggestedRoutes function to be called
            fetchSuggestedRoutesCalled.wait()

            // verify loading state was set and no errors currently
            verifyLoadingAndNoErrorsState(payPanel, receivePanel)

            // emit event with route that needs no approval
            let txRoutes = root.dummySwapTransactionRoutes.txHasRoutesApprovalNeeded
            txRoutes.uuid = root.swapAdaptor.uuid
            root.swapStore.suggestedRoutesReady(txRoutes, "", "")

            // calculation needed for total fees
            let gasTimeEstimate = txRoutes.gasTimeEstimate
            let totalTokenFeesInFiat = gasTimeEstimate.totalTokenFees * root.swapAdaptor.fromToken.marketDetails.currencyPrice.amount
            let totalFees = root.swapAdaptor.currencyStore.getFiatValue(gasTimeEstimate.totalFeesInNativeCrypto, Constants.ethToken) + totalTokenFeesInFiat
            let bestPath = SQUtils.ModelUtils.get(txRoutes.suggestedRoutes, 0, "route")

            // verify loading state removed and data is displayed as expected on the Modal
            verify(root.swapAdaptor.validSwapProposalReceived)
            verify(!root.swapAdaptor.swapProposalLoading)
            compare(root.swapAdaptor.swapOutputData.fromTokenAmount, "")
            compare(root.swapAdaptor.swapOutputData.toTokenAmount, SQUtils.AmountsArithmetic.div(
                        SQUtils.AmountsArithmetic.fromString(txRoutes.amountToReceive),
                        SQUtils.AmountsArithmetic.fromNumber(1, root.swapAdaptor.toToken.decimals)).toString())
            compare(root.swapAdaptor.swapOutputData.totalFees, totalFees)
            compare(root.swapAdaptor.swapOutputData.hasError, false)
            compare(root.swapAdaptor.swapOutputData.estimatedTime, bestPath.estimatedTime)
            compare(root.swapAdaptor.swapOutputData.estimatedTimeSeconds, bestPath.estimatedTimeSeconds)
            const strategyTime = findChild(controlUnderTest, "strategyTime")
            verify(!!strategyTime)
            compare(bestPath.estimatedTimeSeconds, 135)
            compare(strategyTime.text, qsTr("~%1m %2s").arg(2).arg(15))
            compare(root.swapAdaptor.swapOutputData.txProviderName, bestPath.bridgeName)
            compare(root.swapAdaptor.swapOutputData.approvalNeeded, true)
            compare(root.swapAdaptor.swapOutputData.approvalGasFees, bestPath.approvalGasFees.toString())
            compare(root.swapAdaptor.swapOutputData.approvalAmountRequired, bestPath.approvalAmountRequired)
            compare(root.swapAdaptor.swapOutputData.approvalContractAddress, bestPath.approvalContractAddress)

            verify(!errorTag.visible, "error tag visible with text: " + errorTag.text)
            verify(signButton.enabled)
            verify(!signButton.loadingWithText)
            compare(signButton.text, qsTr("Approve %1").arg(root.swapAdaptor.fromToken.symbol))
            // TODO: note that there is a loss of precision as the approvalGasFees is currently passes as float from the backend and not string.
            tryCompare(strategyFees, "text", root.swapAdaptor.currencyStore.formatCurrencyAmount(
                        root.swapAdaptor.swapOutputData.txFeesInFiat,
                        root.swapAdaptor.currencyStore.currentCurrency))

            // simulate user click on approve button and approval failed
            root.swapStore.transactionSent(root.swapAdaptor.uuid, root.swapFormData.selectedNetworkChainId, true, "0x877ffe47fc29340312611d4e833ab189fe4f4152b01cc9a05bb4125b81b2a89a", "")

            verify(root.swapAdaptor.approvalPending)
            verify(!root.swapAdaptor.approvalSuccessful)
            verify(!errorTag.visible)
            verify(!signButton.interactive)
            verify(signButton.loadingWithText)
            compare(signButton.text, qsTr("Approving %1").arg(root.swapAdaptor.fromToken.symbol))
            // TODO: note that there is a loss of precision as the approvalGasFees is currently passes as float from the backend and not string.
            tryCompare(strategyFees, "text", root.swapAdaptor.currencyStore.formatCurrencyAmount(
                        root.swapAdaptor.swapOutputData.txFeesInFiat,
                        root.swapAdaptor.currencyStore.currentCurrency))

            // simulate approval tx was unsuccessful
            root.swapStore.transactionSendingComplete("0x877ffe47fc29340312611d4e833ab189fe4f4152b01cc9a05bb4125b81b2a89a", "Failed")

            // the route is re-evaluated for the processor that produced it, not a hardcoded one
            compare(reevaluateSwapCalled.count, 1)
            compare(reevaluateSwapCalled.signalArguments[0][0], bestPath.bridgeName)

            verify(!root.swapAdaptor.approvalPending)
            verify(!root.swapAdaptor.approvalSuccessful)
            verify(!errorTag.visible)
            verify(signButton.enabled)
            verify(!signButton.loadingWithText)
            compare(signButton.text, qsTr("Approve %1").arg(root.swapAdaptor.fromToken.symbol))
            // TODO: note that there is a loss of precision as the approvalGasFees is currently passes as float from the backend and not string.
            tryCompare(strategyFees, "text", root.swapAdaptor.currencyStore.formatCurrencyAmount(
                        root.swapAdaptor.swapOutputData.txFeesInFiat,
                        root.swapAdaptor.currencyStore.currentCurrency))

            // simulate user click on approve button and successful approval tx made
            signButton.clicked()
            root.swapStore.transactionSent(root.swapAdaptor.uuid, root.swapFormData.selectedNetworkChainId, true, "0x877ffe47fc29340312611d4e833ab189fe4f4152b01cc9a05bb4125b81b2a89a", "")

            verify(root.swapAdaptor.approvalPending)
            verify(!root.swapAdaptor.approvalSuccessful)
            verify(!errorTag.visible)
            verify(!signButton.interactive)
            verify(signButton.loadingWithText)
            compare(signButton.text, qsTr("Approving %1").arg(root.swapAdaptor.fromToken.symbol))
            // TODO: note that there is a loss of precision as the approvalGasFees is currently passes as float from the backend and not string.
            tryCompare(strategyFees, "text", root.swapAdaptor.currencyStore.formatCurrencyAmount(
                        root.swapAdaptor.swapOutputData.txFeesInFiat,
                        root.swapAdaptor.currencyStore.currentCurrency))

            root.swapStore.transactionSendingComplete("0x877ffe47fc29340312611d4e833ab189fe4f4152b01cc9a05bb4125b81b2a89a", "Success")

            // simulate approval tx was successful
            signButton.clicked()

            root.swapStore.transactionSendingComplete("0x877ffe47fc29340312611d4e833ab189fe4f4152b01cc9a05bb4125b81b2a89a", "Success")

            verify(!root.swapAdaptor.approvalPending)
            verify(root.swapAdaptor.approvalSuccessful)
            verify(!errorTag.visible)
            verify(signButton.interactive)
            verify(!signButton.loadingWithText)
            compare(signButton.text, expectedConfirmText())
            tryCompare(strategyFees, "text", root.swapAdaptor.currencyStore.formatCurrencyAmount(
                        root.swapAdaptor.swapOutputData.txFeesInFiat,
                        root.swapAdaptor.currencyStore.currentCurrency))

            let txHasRouteNoApproval = root.dummySwapTransactionRoutes.txHasRouteNoApproval
            txHasRouteNoApproval.uuid = root.swapAdaptor.uuid
            root.swapStore.suggestedRoutesReady(txHasRouteNoApproval, "", "")

            verify(!root.swapAdaptor.approvalPending)
            verify(root.swapAdaptor.approvalSuccessful)
            verify(!errorTag.visible)
            verify(signButton.enabled)
            verify(!signButton.loadingWithText)
            compare(signButton.text, expectedConfirmText())
            tryCompare(strategyFees, "text", root.swapAdaptor.currencyStore.formatCurrencyAmount(
                        root.swapAdaptor.swapOutputData.txFeesInFiat,
                        root.swapAdaptor.currencyStore.currentCurrency))
            closeAndVerfyModal()
        }

        function sendSwapRefusedForReview(error) {
            const signButton = findChild(controlUnderTest, "signButton")
            root.swapAdaptor.sendSwapTx()
            verify(root.swapAdaptor.swapTxPending)
            verify(!signButton.interactive)

            fetchSuggestedRoutesCalled.clear()
            root.swapStore.transactionSent(root.swapAdaptor.uuid, root.swapFormData.selectedNetworkChainId, false, "",
                                           error || Constants.walletSection.routeNeedsReview)
            // nothing was sent: the route is fetched again in the still open modal
            fetchSuggestedRoutesCalled.wait()
            verify(controlUnderTest.opened)
            verify(!root.swapAdaptor.swapTxPending)
            closeAndVerfyModal()
        }

        function test_swapWithoutApprovalRefusedForReviewFetchesTheRouteAgain() {
            openWithRoute(root.dummySwapTransactionRoutes.txHasRouteNoApproval)
            verify(!root.swapAdaptor.swapOutputData.approvalNeeded)
            sendSwapRefusedForReview()
        }

        function test_mainTxAfterApprovalRefusedForReviewFetchesTheRouteAgain() {
            openWithRoute(root.dummySwapTransactionRoutes.txHasRoutesApprovalNeeded)
            const txHash = "0x877ffe47fc29340312611d4e833ab189fe4f4152b01cc9a05bb4125b81b2a89a"
            root.swapAdaptor.sendApproveTx()
            root.swapStore.transactionSent(root.swapAdaptor.uuid, root.swapFormData.selectedNetworkChainId, true, txHash, "")
            root.swapStore.transactionSendingComplete(txHash, "Success")
            verify(root.swapAdaptor.approvalSuccessful)
            sendSwapRefusedForReview()
        }

        function test_approvalRefusedForReviewFetchesTheRouteAgain() {
            openWithRoute(root.dummySwapTransactionRoutes.txHasRoutesApprovalNeeded)
            root.swapAdaptor.sendApproveTx()
            verify(root.swapAdaptor.approvalPending)
            fetchSuggestedRoutesCalled.clear()
            root.swapStore.transactionSent(
                        root.swapAdaptor.uuid, root.swapFormData.selectedNetworkChainId, true, "",
                        Constants.walletSection.routeNeedsReview)
            fetchSuggestedRoutesCalled.wait()
            verify(!root.swapAdaptor.approvalPending)
            verify(controlUnderTest.opened)
        }

        function test_swapModalStaysOpenUntilTheSwapIsSent() {
            openWithRoute(root.dummySwapTransactionRoutes.txHasRouteNoApproval)
            const chainId = root.swapFormData.selectedNetworkChainId

            root.swapAdaptor.sendSwapTx()
            root.swapStore.transactionSent(root.swapAdaptor.uuid, chainId, false, "", Constants.walletSection.authenticationCanceled)
            verify(controlUnderTest.opened, "a cancelled password prompt can be retried")
            verify(!root.swapAdaptor.swapTxPending)

            root.swapAdaptor.sendSwapTx()
            root.swapStore.transactionSent(root.swapAdaptor.uuid, chainId, false, "0x1234", "")
            tryVerify(() => !controlUnderTest.opened)
        }

        function test_routeChangedWhileTheSwapIsPending() {
            openWithRoute(root.dummySwapTransactionRoutes.txHasRouteNoApproval)
            const chainId = root.swapFormData.selectedNetworkChainId
            const signButton = findChild(controlUnderTest, "signButton")
            const sentUuid = root.swapAdaptor.uuid
            root.swapAdaptor.sendSwapTx()

            // the amount is edited and a new quote arrives meanwhile
            fetchSuggestedRoutesCalled.clear()
            root.swapFormData.fromTokenAmount = "0.002"
            fetchSuggestedRoutesCalled.wait()
            verify(root.swapAdaptor.uuid !== sentUuid)
            const newRoute = root.dummySwapTransactionRoutes.txHasRouteNoApproval
            newRoute.uuid = root.swapAdaptor.uuid
            root.swapStore.suggestedRoutesReady(newRoute, "", "")
            verify(root.swapAdaptor.swapTxPending)
            verify(!signButton.interactive, "no second swap while the first is in flight")

            // the sent request still settles the pending state
            root.swapStore.transactionSent(sentUuid, chainId, false, "", Constants.walletSection.authenticationCanceled)
            verify(!root.swapAdaptor.swapTxPending)
            verify(controlUnderTest.opened)
            tryVerify(() => signButton.interactive)
            closeAndVerfyModal()
        }

        function test_modal_switching_networks_payPanel_data() {
            return [
                        {key: ethGroupKey},
                        {key: "aave"}
                    ]
        }

        function test_modal_switching_networks_payPanel(data) {
            // try setting value before popup is launched and check values
            let valueToExchange = 1
            let valueToExchangeString = valueToExchange.toString()
            root.swapFormData.selectedAccountAddress = "0x7F47C2e18a4BBf5487E6fb082eC2D9Ab0E6d7240"
            root.swapFormData.fromGroupKey = data.key
            root.swapFormData.fromTokenAmount = valueToExchangeString

            // Launch popup
            launchAndVerfyModal()

            const payPanel = findChild(controlUnderTest, "payPanel")
            verify(!!payPanel)
            const networkBadgeText = findChild(payPanel, "networkBadgeText")
            verify(!!networkBadgeText)
            const payAssetsModel = payPanel.tokenSelectorModel
            verify(!!payAssetsModel)

            const activeNetworks = root.swapAdaptor.networksStore.activeNetworks

            for (let i=0; i<activeNetworks.count; i++) {
                const chainId = activeNetworks.get(i).chainId

                payPanel.listChainFilter = chainId
                root.swapFormData.selectedNetworkChainId = chainId

                waitForRendering(payPanel)

                tryCompare(networkBadgeText, "text", activeNetworks.get(i).chainName)

                let existsOnChain = !!SQUtils.ModelUtils.getByKey(root.swapAdaptor.walletAssetsStore.walletTokensStore.chainTokenGroupsModel(chainId), "key", root.swapFormData.fromGroupKey)

                tryVerify(() => (!!SQUtils.ModelUtils.getByKey(payAssetsModel, "key", root.swapFormData.fromGroupKey)) === existsOnChain,
                          1000, "token presence in chain-filtered list mismatch for chain " + chainId)
            }

            closeAndVerfyModal()
        }

        function test_modal_switching_networks_receivePanel_data() {
                return [
                            {key: "aave"},
                            {key: sttGroupKey}
                        ]
        }

        function test_modal_switching_networks_receivePanel(data) {
            // try setting value before popup is launched and check values
            let valueToExchange = 1
            let valueToExchangeString = valueToExchange.toString()
            root.swapFormData.selectedAccountAddress = "0x7F47C2e18a4BBf5487E6fb082eC2D9Ab0E6d7240"
            root.swapFormData.fromGroupKey = ethGroupKey
            root.swapFormData.fromTokenAmount = valueToExchangeString
            root.swapFormData.toGroupKey = data.key

            // Launch popup
            launchAndVerfyModal()

            const receivePanel = findChild(controlUnderTest, "receivePanel")
            verify(!!receivePanel)
            const receiveAssetsModel = receivePanel.tokenSelectorModel
            verify(!!receiveAssetsModel)

            const activeNetworks = root.swapAdaptor.networksStore.activeNetworks

            for (let i=0; i<activeNetworks.count; i++) {
                const chainId = activeNetworks.get(i).chainId

                receivePanel.listChainFilter = chainId
                root.swapFormData.toNetworkChainId = chainId

                waitForRendering(receivePanel)

                let existsOnChain = !!SQUtils.ModelUtils.getByKey(root.swapAdaptor.walletAssetsStore.walletTokensStore.chainTokenGroupsModel(chainId), "key", root.swapFormData.toGroupKey)

                tryVerify(() => (!!SQUtils.ModelUtils.getByKey(receiveAssetsModel, "key", root.swapFormData.toGroupKey)) === existsOnChain,
                          1000, "token presence in chain-filtered list mismatch for chain " + chainId)
            }

            closeAndVerfyModal()
        }

        function test_auto_refresh() {
            // Asset chosen but no pay value set state -------------------------------------------------------------------------------
            root.swapFormData.fromTokenAmount = "0.0001"
            root.swapFormData.selectedAccountAddress = "0x7F47C2e18a4BBf5487E6fb082eC2D9Ab0E6d7240"
            root.swapFormData.selectedNetworkChainId = 11155111
            root.swapFormData.fromGroupKey = ethGroupKey
            // as the handler does: name the pay token through the default too, so the
            // receive default moves off ETH (ETH to ETH on one chain is no swap)
            root.swapFormData.defaultFromGroupKey = ethGroupKey
            root.swapFormData.defaultToGroupKey = root.swapFormData.getDefaultToGroupKey(root.swapFormData.toNetworkChainId)
            // for testing making it 1.2 seconds so as to not make tests running too long
            root.swapFormData.autoRefreshTime = 1200

            // Launch popup
            launchAndVerfyModal()

            // check if fetchSuggestedRoutes called
            fetchSuggestedRoutesCalled.wait()

            // emit routes ready
            let txHasRouteNoApproval = root.dummySwapTransactionRoutes.txHasRouteNoApproval
            txHasRouteNoApproval.uuid = root.swapAdaptor.uuid
            root.swapStore.suggestedRoutesReady(txHasRouteNoApproval, "", "")
        }

        function test_deleteing_input_characters_data() {
            return [
                        {input: "0.001", locale: Qt.locale("en_US")},
                        {input: "1.00015", locale: Qt.locale("en_US")},
                        {input: "0.001", locale: Qt.locale("pl_PL")},
                        {input: "1.90015", locale: Qt.locale("pl_PL")},
                        {input: "100.000000000000151001", locale: Qt.locale("en_US")},
                        {input: "1.020000000000015101", locale: Qt.locale("en_US")}
                    ]
        }

        function test_deleteing_input_characters(data) {
            root.swapFormData.selectedAccountAddress = "0x7F47C2e18a4BBf5487E6fb082eC2D9Ab0E6d7240"
            root.swapFormData.selectedNetworkChainId = 11155111
            root.swapFormData.fromGroupKey = ethGroupKey
            root.swapFormData.fromTokenAmount = data.input

            const amountToSendInput = findChild(controlUnderTest, "amountToSendInput")
            verify(!!amountToSendInput)
            const amountToSend_textField = findChild(controlUnderTest, "amountToSend_textField")
            verify(!!amountToSend_textField)

            amountToSendInput.locale = data.locale

            // Launch popup
            launchAndVerfyModal()
            mouseClick(amountToSendInput)
            waitForRendering(amountToSendInput)
            amountToSend_textField.cursorPosition = amountToSendInput.text.length

            let amountToTestInLocale = data.input.replace('.', amountToSendInput.locale.decimalPoint)
            for(let i =0; i< data.input.length; i++) {
                keyClick(Qt.Key_Backspace)
                let expectedAmount = amountToTestInLocale.substring(0, data.input.length - (i+1))
                tryCompare(amountToSendInput, "text", expectedAmount)
            }
        }

        function test_no_auto_refresh_when_proposalLoading_or_approvalPending() {
            fetchSuggestedRoutesCalled.clear()
            root.swapFormData.fromTokenAmount = "0.0001"
            root.swapFormData.selectedAccountAddress = "0x7F47C2e18a4BBf5487E6fb082eC2D9Ab0E6d7240"
            root.swapFormData.selectedNetworkChainId = 11155111
            root.swapFormData.fromGroupKey = ethGroupKey
            // as the handler does: name the pay token through the default too, so the
            // receive default moves off ETH (ETH to ETH on one chain is no swap)
            root.swapFormData.defaultFromGroupKey = ethGroupKey
            root.swapFormData.defaultToGroupKey = root.swapFormData.getDefaultToGroupKey(root.swapFormData.toNetworkChainId)
            // for testing making it 1.2 seconds so as to not make tests running too long
            root.swapFormData.autoRefreshTime = 1200

            // Launch popup
//            launchAndVerfyModal()

//            // check if fetchSuggestedRoutes called
//            tryCompare(fetchSuggestedRoutesCalled, "count", 1)

            // no new calls to fetch new proposal should be made as the proposal is still loading
//            wait(root.swapFormData.autoRefreshTime*2)
//            compare(fetchSuggestedRoutesCalled.count, 1)

//            // emit routes ready
//            let txHasRouteApproval = root.dummySwapTransactionRoutes.txHasRoutesApprovalNeeded
//            txHasRouteApproval.uuid = root.swapAdaptor.uuid
//            root.swapStore.suggestedRoutesReady(txHasRouteApproval, "", "")

//            // now refresh can occur as no propsal or signing is pending
//            tryCompare(fetchSuggestedRoutesCalled, "count", 2)

//            // emit routes ready
//            txHasRouteApproval.uuid = root.swapAdaptor.uuid
//            root.swapStore.suggestedRoutesReady(txHasRouteApproval, "", "")

//            verify(root.swapAdaptor.swapOutputData.approvalNeeded)
//            verify(!root.swapAdaptor.approvalPending)

//            // sign approval and check that auto refresh doesnt occur
//            root.swapAdaptor.sendApproveTx()

//            // no new calls to fetch new proposal should be made as the approval is pending
//            verify(root.swapAdaptor.swapOutputData.approvalNeeded)
//            verify(root.swapAdaptor.approvalPending)
//            wait(root.swapFormData.autoRefreshTime*2)
//            compare(fetchSuggestedRoutesCalled.count, 2)
        }

        function test_uuid_change() {
            root.swapFormData.fromTokenAmount = "0.0001"
            root.swapFormData.selectedAccountAddress = "0x7F47C2e18a4BBf5487E6fb082eC2D9Ab0E6d7240"
            root.swapFormData.selectedNetworkChainId = 11155111
            root.swapFormData.fromGroupKey = ethGroupKey
            root.swapFormData.toGroupKey = sttGroupKey

            // Launch popup
            launchAndVerfyModal()

            const payPanel = findChild(controlUnderTest, "payPanel")
            verify(!!payPanel)

            const receivePanel = findChild(controlUnderTest, "receivePanel")
            verify(!!receivePanel)

            waitForItemPolished(controlUnderTest.contentItem)

            // check if fetchSuggestedRoutes called
            fetchSuggestedRoutesCalled.wait()

            // emit routes ready
            let txHasRouteNoApproval = root.dummySwapTransactionRoutes.txHasRouteNoApproval
            txHasRouteNoApproval.uuid = root.swapAdaptor.uuid
            root.swapStore.suggestedRoutesReady(txHasRouteNoApproval, "", "")

            let lastUuid = root.swapAdaptor.uuid

            // edit some params to retry swap
            root.swapFormData.fromTokenAmount = "0.00011"
            waitForRendering(receivePanel)
            formValuesChanged.wait()
            // verify loading state was set and no errors currently
            verifyLoadingAndNoErrorsState(payPanel, receivePanel)

            // uuid changed
            verify(root.swapAdaptor.uuid !== lastUuid)

            // emit event with route that needs no approval for previous uuid
            txHasRouteNoApproval.uuid = lastUuid
            root.swapStore.suggestedRoutesReady(txHasRouteNoApproval, "", "")

            // route with old uuid should have been ignored
            verifyLoadingAndNoErrorsState(payPanel, receivePanel)

            // emit routes ready
            txHasRouteNoApproval.uuid = root.swapAdaptor.uuid
            root.swapStore.suggestedRoutesReady(txHasRouteNoApproval, "", "")

            // verify loading state removed and data is displayed as expected on the Modal
            verify(root.swapAdaptor.validSwapProposalReceived)
            verify(!root.swapAdaptor.swapProposalLoading)

            closeAndVerfyModal()
        }

        function test_exchange_rate() {

            root.swapFormData.fromTokenAmount = "1"
            root.swapFormData.selectedAccountAddress = "0x7F47C2e18a4BBf5487E6fb082eC2D9Ab0E6d7240"
            root.swapFormData.selectedNetworkChainId = 11155111
            root.swapFormData.fromGroupKey = ethGroupKey
            root.swapFormData.toGroupKey = ""

            launchAndVerfyModal()

            const cs = root.swapAdaptor.currencyStore

            const quoteText = findChild(controlUnderTest, "swapQuoteText")
            verify(!!quoteText)

            const invertQuoteButton = findChild(controlUnderTest, "invertQuoteButton")
            verify(!!invertQuoteButton)

            // no rate before a receive token is chosen (the element may show its loading
            // placeholder if the panel briefly remapped a token and a fetch started)
            const footer = findChild(controlUnderTest, "swapFooter")
            verify(!!footer)
            compare(footer.quoteText, "")
            verify(!invertQuoteButton.visible)

            // the rate row and the slippage input are there from the start, before any route request:
            // the rate is a market one and the slippage is an input for the request itself
            const quoteRow = findChild(controlUnderTest, "quoteRow")
            verify(!!quoteRow)
            verify(quoteRow.visible)
            verify(quoteText.visible)
            const slippageButton = findChild(controlUnderTest, "slippageButton")
            verify(!!slippageButton)
            verify(slippageButton.visible)
            const countdown = findChild(controlUnderTest, "quoteCountdown")
            verify(!!countdown)
            verify(!countdown.visible) // nothing to count down without a proposal

            fetchSuggestedRoutesCalled.clear()
            root.swapFormData.toGroupKey = sttGroupKey

            tryCompare(fetchSuggestedRoutesCalled, "count", 1)
            // both tokens have a market price, so an indicative rate is shown while the
            // route is being fetched instead of a loading placeholder
            const ethPrice = root.swapAdaptor.fromToken.marketDetails.currencyPrice.amount
            const sttPrice = root.swapAdaptor.toToken.marketDetails.currencyPrice.amount
            verify(ethPrice > 0 && sttPrice > 0)
            tryVerify(() => !quoteText.loading)
            compare(quoteText.text, "1 ETH ≈ %1".arg(cs.formatCurrencyAmount(ethPrice / sttPrice, "STT")))
            verify(invertQuoteButton.visible)

            // emit routes ready
            let txHasRouteNoApproval = root.dummySwapTransactionRoutes.txHasRouteNoApproval
            txHasRouteNoApproval.uuid = root.swapAdaptor.uuid
            txHasRouteNoApproval.amountToReceive = "1000000000000000000" // "1" in STT
            root.swapStore.suggestedRoutesReady(txHasRouteNoApproval, "", "")

            tryVerify(() => !quoteText.loading)
            tryCompare(quoteText, "text", "1 ETH ≈ %1".arg(cs.formatCurrencyAmount(1, "STT")))
            verify(invertQuoteButton.visible)
            verify(countdown.visible)

            fetchSuggestedRoutesCalled.clear()
            root.swapFormData.fromTokenAmount = "2"

            tryCompare(fetchSuggestedRoutesCalled, "count", 1)
            // a refresh falls back to the market rate, not the stale route rate
            tryCompare(quoteText, "text", "1 ETH ≈ %1".arg(cs.formatCurrencyAmount(ethPrice / sttPrice, "STT")))
            verify(!quoteText.loading)
            verify(invertQuoteButton.visible)

            // emit routes ready
            txHasRouteNoApproval = root.dummySwapTransactionRoutes.txHasRouteNoApproval
            txHasRouteNoApproval.uuid = root.swapAdaptor.uuid
            txHasRouteNoApproval.amountToReceive = "4000000000000000000" // "4" in STT
            root.swapStore.suggestedRoutesReady(txHasRouteNoApproval, "", "")

            tryCompare(quoteText, "text", "1 ETH ≈ %1".arg(cs.formatCurrencyAmount(2, "STT")))
            verify(invertQuoteButton.visible)

            mouseClick(invertQuoteButton)
            tryCompare(quoteText, "text", "1 STT ≈ %1".arg(cs.formatCurrencyAmount(0.5, "ETH")))
        }

        function test_exchange_rate_loading_without_prices() {

            const zrxKey = "11155420-0x6b175474e89094c44da98b954eedeac495271e0f"
            const omgKey = "11155420-0x6b175474e89094c44da98b954eedeac495271p0f" // no market price

            root.swapFormData.fromTokenAmount = "1"
            root.swapFormData.selectedAccountAddress = "0x7F47C2e18a4BBf5487E6fb082eC2D9Ab0E6d7240"
            root.swapFormData.selectedNetworkChainId = 11155420
            root.swapFormData.fromGroupKey = zrxKey
            root.swapFormData.toGroupKey = ""

            launchAndVerfyModal()

            const quoteText = findChild(controlUnderTest, "swapQuoteText")
            verify(!!quoteText)
            const invertQuoteButton = findChild(controlUnderTest, "invertQuoteButton")
            verify(!!invertQuoteButton)

            fetchSuggestedRoutesCalled.clear()
            root.swapFormData.toGroupKey = omgKey
            tryCompare(fetchSuggestedRoutesCalled, "count", 1)

            // no rate can be shown yet, so the very first request must still show a
            // loading placeholder, and a wide one
            tryVerify(() => quoteText.loading)
            verify(quoteText.visible)
            // the placeholder only renders over a non-empty text, and takes its height from the
            // text's tight bounding rect, so blank text (spaces) gives a zero-height skeleton
            verify(quoteText.text.trim().length > 0, "placeholder text must have glyphs: '%1'".arg(quoteText.text))
            // the placeholder takes all the room the row leaves between the countdown and the slippage button
            const quoteRow = findChild(controlUnderTest, "quoteRow")
            const slippageButton = findChild(controlUnderTest, "slippageButton")
            tryVerify(() => quoteText.width >= quoteRow.width - slippageButton.width - 3 * 28 - 4 * quoteRow.spacing, 1000,
                      "placeholder width %1 of row %2".arg(quoteText.width).arg(quoteRow.width))
            compare(quoteText.maximumLoadingStateWidth, Math.round(quoteText.width))
            verify(!invertQuoteButton.visible)

            // the request fails and there is no market price either: say so instead of leaving a gap
            const failedRoutes = root.dummySwapTransactionRoutes.txNoRoutes
            failedRoutes.uuid = root.swapAdaptor.uuid
            root.swapStore.suggestedRoutesReady(failedRoutes, Constants.routerErrorCodes.processor.errNotEnoughLiquidity, "")
            tryVerify(() => !quoteText.loading)
            compare(quoteText.text, qsTr("Rate unavailable"))
            verify(!invertQuoteButton.visible)
        }

        // Without an amount no route is requested, so a token without a market price has no
        // rate on its way: say so instead of loading forever.
        function test_exchange_rate_unavailable_without_amount() {

            const zrxKey = "11155420-0x6b175474e89094c44da98b954eedeac495271e0f"
            const omgKey = "11155420-0x6b175474e89094c44da98b954eedeac495271p0f" // no market price

            root.swapFormData.fromTokenAmount = ""
            root.swapFormData.selectedAccountAddress = "0x7F47C2e18a4BBf5487E6fb082eC2D9Ab0E6d7240"
            root.swapFormData.selectedNetworkChainId = 11155420
            root.swapFormData.fromGroupKey = zrxKey
            launchAndVerfyModal()

            fetchSuggestedRoutesCalled.clear()
            root.swapFormData.toGroupKey = omgKey
            wait(1500) // longer than the route request debounce: nothing may be requested
            compare(fetchSuggestedRoutesCalled.count, 0)

            const quoteText = findChild(controlUnderTest, "swapQuoteText")
            verify(!!quoteText)
            tryVerify(() => !quoteText.loading)
            compare(quoteText.text, qsTr("Rate unavailable"))
            const slippageButton = findChild(controlUnderTest, "slippageButton")
            verify(!!slippageButton)
            verify(slippageButton.visible)
        }

        // On narrow (mobile) widths every footer row must fit; nothing may be clipped
        function test_footerFitsNarrowWidth() {
            // a Relay route with a tool gives the longest provider text
            openWithRelayRoute({ width: 360 })

            const footer = findChild(controlUnderTest, "swapFooter")
            verify(!!footer)
            tryVerify(() => footer.width > 0 && footer.width < 360)
            tryVerify(() => footer.contentItem.width <= footer.availableWidth)

            for (const name of ["slippageButton", "strategyTime", "amountPercent", "refreshQuoteButton"]) {
                const item = findChild(controlUnderTest, name)
                verify(!!item, name)
                verify(item.visible, name + " visible")
                const rightEdge = item.mapToItem(footer, item.width, 0).x
                verify(rightEdge <= footer.width + 0.5, "%1 right edge %2 exceeds footer width %3".arg(name).arg(rightEdge).arg(footer.width))
            }

            closeAndVerfyModal()
        }

        // The footer texts elide only when the row is really out of space. A text capped at
        // its own implicit width must not lose its tail while the row still has room.
        function test_footerTextsAreNotElidedWithFreeSpace() {
            openWithRelayRoute({ width: 520, routeOrderEnabled: false }) // as with Relay: no route order in the row

            const quoteText = findChild(controlUnderTest, "swapQuoteText")
            const providerText = findChild(controlUnderTest, "routeProviderText")
            const quoteArea = findChild(controlUnderTest, "quoteArea")
            const metricsSpacer = findChild(controlUnderTest, "routeMetricsSpacer")
            verify(!!quoteText && !!providerText && !!quoteArea && !!metricsSpacer)
            // the room the quote area leaves unused
            const quoteFree = () => quoteArea.width - quoteArea.implicitWidth
            verify(!!quoteText.text)
            compare(providerText.text, qsTr("%1 → %2").arg("Relay").arg("kyberswap"))

            // wide enough for everything: nothing may be elided
            tryVerify(() => quoteFree() > 20 && metricsSpacer.width > 20)
            verify(!quoteText.truncated, "quote text elided at width 520: " + quoteText.text)
            verify(!providerText.truncated, "provider text elided at width 520")
            // and the texts keep just their content, so what follows them sits one row spacing away
            const quoteRow = findChild(controlUnderTest, "quoteRow")
            const invertQuoteButton = findChild(controlUnderTest, "invertQuoteButton")
            verify(!!quoteRow && !!invertQuoteButton && invertQuoteButton.visible)
            tryVerify(() => quoteText.width <= Math.ceil(quoteText.implicitWidth), 5000,
                      "quote text width %1 for implicit %2".arg(quoteText.width).arg(quoteText.implicitWidth))
            fuzzyCompare(invertQuoteButton.x - (quoteText.x + quoteText.width), quoteRow.spacing, 1)

            // shrinking: a text may only elide once its row has no free space left
            for (let width = 520; width >= 340; width -= 3) {
                controlUnderTest.width = width
                waitForRendering(controlUnderTest.contentItem)
                if (quoteText.truncated)
                    verify(quoteFree() < 1, "quote text elided with %1px free at width %2".arg(quoteFree()).arg(width))
                if (providerText.truncated)
                    verify(metricsSpacer.width < 1, "provider text elided with %1px free at width %2".arg(metricsSpacer.width).arg(width))
            }

            closeAndVerfyModal()
        }

        // Insufficient funds comes with a valid proposal (the router still found a route), but
        // the route's fees and time are meaningless next to an error; the rest stays.
        function test_routeMetricsHiddenOnErrorWithProposal() {
            // paying with an ERC20, so a token balance error reads "Insufficient funds"
            openWithRelayRoute({}, Constants.routerErrorCodes.router.errNotEnoughTokenBalance)
            verify(root.swapAdaptor.swapOutputData.hasError)

            const errorTag = findChild(controlUnderTest, "errorTag")
            verify(!!errorTag)
            tryVerify(() => errorTag.visible)
            compare(errorTag.text, qsTr("Insufficient funds"))
            const metricsRow = findChild(controlUnderTest, "routeMetricsRow")
            verify(!!metricsRow)
            verify(!metricsRow.visible, "routeMetricsRow must be hidden on an error")
            for (const name of ["quoteRow", "slippageButton", "amountSliderRow"]) {
                const shownItem = findChild(controlUnderTest, name)
                verify(!!shownItem, name)
                verify(shownItem.visible, name + " must stay on an error")
            }

            closeAndVerfyModal()
        }

        // A receive token picked from the cross-chain catalog is not in the wallet's own token
        // list; the adaptor must still resolve it (symbol, decimals, price) or the received
        // amount is never scaled by the decimals and no rate can be shown.
        function test_receiveTokenResolvedFromTheDestinationCatalog() {
            const adaptor = createTemporaryObject(catalogAdaptorComponent, root)
            verify(!!adaptor)
            const tokensStore = adaptor.walletAssetsStore.walletTokensStore
            // the mock builds the chain's catalog from the full list
            adaptor.holdChainTokenGroups(11155111, true)
            verify(!!adaptor.toChainTokenGroupsModel)
            verify(adaptor.toChainTokenGroupsModel === tokensStore.chainTokenGroupsModel(11155111))
            const idx = SQUtils.ModelUtils.indexOf(tokensStore.tokenGroupsModel, "key", sttGroupKey)
            verify(idx >= 0)
            tokensStore.tokenGroupsModel.remove(idx) // now catalog-only
            compare(SQUtils.ModelUtils.indexOf(tokensStore.tokenGroupsModel, "key", sttGroupKey), -1)
            verify(SQUtils.ModelUtils.indexOf(adaptor.toChainTokenGroupsModel, "key", sttGroupKey) >= 0)

            adaptor.swapFormData.selectedAccountAddress = "0x7F47C2e18a4BBf5487E6fb082eC2D9Ab0E6d7240"
            adaptor.swapFormData.selectedNetworkChainId = 11155111
            adaptor.swapFormData.toNetworkChainId = 11155111
            adaptor.swapFormData.fromGroupKey = ethGroupKey
            adaptor.swapFormData.toGroupKey = sttGroupKey
            adaptor.swapFormData.fromTokenAmount = "1"

            verify(!!adaptor.toToken)
            compare(adaptor.toToken.symbol, "STT")
            verify(adaptor.toToken.decimals > 0)

            // an unknown receive token must resolve to null, not to an empty entry
            adaptor.swapFormData.toGroupKey = "no-such-token"
            compare(adaptor.toToken, null)
            adaptor.swapFormData.toGroupKey = sttGroupKey

            fetchSuggestedRoutesCalled.clear()
            adaptor.fetchSuggestedRoutes("1000000000000000000")
            tryCompare(fetchSuggestedRoutesCalled, "count", 1)

            const txRoutes = root.dummySwapTransactionRoutes.txHasRouteNoApproval
            txRoutes.uuid = adaptor.uuid
            txRoutes.amountToReceive = "2500000000000000000" // 2.5 STT in wei
            root.swapStore.suggestedRoutesReady(txRoutes, "", "")

            verify(adaptor.validSwapProposalReceived)
            compare(adaptor.swapOutputData.toTokenAmount, "2.5")
        }

        // The handler destroys the modal and then resets the form, and the reset
        // clears the source chain before the destination one — a transient bridge
        // state. Building any picker for it (an expensive terminal model) only to
        // throw it away is pure waste on every close.
        function test_noBridgePickerIsBuiltWhileClosing() {
            const store = root.swapAdaptor.walletAssetsStore.walletTokensStore

            launchAndVerfyModal()
            compare(root.swapFormData.selectedNetworkChainId,
                    root.swapFormData.toNetworkChainId, "plain same-chain swap")

            store.createdKinds = []

            controlUnderTest.close()
            verify(!controlUnderTest.opened)
            // same order as SwapModalHandler.onClosed
            root.swapFormData.resetFormData()

            compare(store.createdKinds.indexOf(3), -1,
                    "no destination picker built during teardown, got kinds: "
                    + JSON.stringify(store.createdKinds))
        }

        function test_payChainFilterDrivesTheCatalog() {
            const store = root.swapAdaptor.walletAssetsStore.walletTokensStore

            launchAndVerfyModal()

            const payPanel = findChild(controlUnderTest, "payPanel")
            verify(!!payPanel)
            const payChainId = root.swapFormData.selectedNetworkChainId
            const chainFilter = findChild(payPanel, "chainFilter")
            verify(!!chainFilter)

            const otherChainId = payChainId === 10 ? 1 : 10
            store.acquiredChainIds = []
            chainFilter.chainSelected(otherChainId)

            compare(store.acquiredChainIds, [otherChainId], "catalog scoped to the filter")
            compare(root.swapFormData.selectedNetworkChainId, payChainId,
                    "and the swap stays on its own chain")

            store.acquiredChainIds = []
            chainFilter.chainSelected(-1)

            compare(store.acquiredChainIds, [payChainId], "\"All\" restores this side's catalog")

            closeAndVerfyModal()
        }

        function test_holdsTheCatalogChainOfEachSide() {
            const store = root.swapAdaptor.walletAssetsStore.walletTokensStore
            const otherChainId = 11155420

            launchAndVerfyModal()
            const payChainId = root.swapFormData.selectedNetworkChainId
            verify(payChainId !== otherChainId)
            compare(store.chainTokenGroupsHolderCount(payChainId), 2, "both sides hold the shared chain")

            root.swapFormData.toNetworkChainId = otherChainId
            compare(store.chainTokenGroupsHolderCount(payChainId), 1)
            compare(store.chainTokenGroupsHolderCount(otherChainId), 1, "the receive side moved its hold")

            closeAndVerfyModal()
            tryVerify(() => store.chainTokenGroupsHolderCount(payChainId) === 0
                      && store.chainTokenGroupsHolderCount(otherChainId) === 0,
                      5000, "released on close: " + JSON.stringify(store.chainTokenGroupsHolders))
        }

        function test_bothSidesOfASameChainSwapShareTheChainModel() {
            const store = root.swapAdaptor.walletAssetsStore.walletTokensStore
            const otherChainId = 11155420

            launchAndVerfyModal()
            const payChainId = root.swapFormData.selectedNetworkChainId
            const adaptor = root.swapAdaptor
            compare(adaptor.fromCatalogChainId, payChainId)
            compare(adaptor.toCatalogChainId, payChainId)
            verify(!!adaptor.fromChainTokenGroupsModel)
            verify(adaptor.fromChainTokenGroupsModel === adaptor.toChainTokenGroupsModel, "one model for the shared chain")
            verify(adaptor.fromChainTokenGroupsModel === store.chainTokenGroupsModel(payChainId))

            root.swapFormData.toNetworkChainId = otherChainId
            compare(adaptor.toCatalogChainId, otherChainId)
            verify(adaptor.toChainTokenGroupsModel === store.chainTokenGroupsModel(otherChainId))
            verify(adaptor.toChainTokenGroupsModel !== adaptor.fromChainTokenGroupsModel)

            // back to the pay side's chain, already held and loaded
            root.swapFormData.toNetworkChainId = payChainId
            verify(adaptor.toChainTokenGroupsModel === adaptor.fromChainTokenGroupsModel)

            closeAndVerfyModal()
        }

        // The receive picker lists the receive chain's shared model, also when the
        // pay side loaded that chain before.
        function test_receivePickerListsTheReceiveChain() {
            const store = root.swapAdaptor.walletAssetsStore.walletTokensStore
            const otherChainId = 11155420

            launchAndVerfyModal()
            const payChainId = root.swapFormData.selectedNetworkChainId
            const receivePanel = findChild(controlUnderTest, "receivePanel")
            verify(!!receivePanel)
            tryVerify(() => !!receivePanel.tokenSelectorModel)
            const picker = receivePanel.tokenSelectorModel
            tryVerify(() => picker.sourceModel === store.chainTokenGroupsModel(payChainId))

            root.swapFormData.toNetworkChainId = otherChainId
            tryVerify(() => picker.sourceModel === store.chainTokenGroupsModel(otherChainId))

            root.swapFormData.toNetworkChainId = payChainId
            tryVerify(() => picker.sourceModel === store.chainTokenGroupsModel(payChainId))
            verify(picker.count > 0)

            closeAndVerfyModal()
        }

        // Filtering the PAY list to another chain must not disturb the receive side.
        // Reported against BSC, where it bites hardest: USDC has its own group key
        // there (usd-coin-bsc), so a receive token carried over from another chain
        // has no counterpart row in the BSC catalog to be found under.
        function test_serviceProviderFollowsTheRouteProcessor() {
            root.swapAdaptor.reset()
            launchAndVerfyModal()

            // set input values in the form so a proposal is requested
            root.swapFormData.fromGroupKey = sttGroupKey
            formValuesChanged.wait()
            root.swapFormData.toGroupKey = root.swapAdaptor.walletAssetsStore.walletTokensStore.tokenGroupsModel.get(1).key
            root.swapFormData.fromTokenAmount = "0.001"
            formValuesChanged.wait()
            root.swapFormData.selectedNetworkChainId = 11155420
            formValuesChanged.wait()
            root.swapFormData.selectedAccountAddress = "0x7F47C2e18a4BBf5487E6fb082eC2D9Ab0E6d7240"
            formValuesChanged.wait()
            fetchSuggestedRoutesCalled.wait()

            let txRoutes = root.dummySwapTransactionRoutes.txHasRoutesApprovalNeededViaRelay
            compare(txRoutes.suggestedRoutes.count, 1)
            compare(SQUtils.ModelUtils.get(txRoutes.suggestedRoutes, 0, "route").bridgeName, "Relay")
            txRoutes.uuid = root.swapAdaptor.uuid
            root.swapStore.suggestedRoutesReady(txRoutes, "", "")

            verify(root.swapAdaptor.validSwapProposalReceived)
            compare(root.swapAdaptor.swapOutputData.txProviderName, Constants.swap.relayProcessorName)

            // Relay spells the provider out as text instead of the info icon + tooltip
            compare(root.swapAdaptor.swapOutputData.txProviderTool, "kyberswap")
            const providerText = findChild(controlUnderTest, "routeProviderText")
            verify(!!providerText)
            verify(providerText.visible)
            compare(providerText.text, qsTr("%1 → %2").arg(Constants.swap.relayName).arg("kyberswap"))
            const providerInfo = findChild(controlUnderTest, "routeProviderInfoIcon")
            verify(!!providerInfo)
            verify(!providerInfo.visible)
            compare(Constants.swap.relayName, "Relay")

            closeAndVerfyModal()
        }

        function test_relayRouteErrorsHaveDistinctMessages_data() {
            return [
                { tag: "no route", code: Constants.routerErrorCodes.processor.errNoRoutesFound,
                  message: qsTr("No route. Try other tokens or networks") },
                { tag: "no quotes", code: Constants.routerErrorCodes.processor.errNoQuotesAvailable,
                  message: qsTr("No quotes right now. Try later") },
                { tag: "not enough liquidity", code: Constants.routerErrorCodes.processor.errNotEnoughLiquidity,
                  message: qsTr("Low liquidity. Lower amount or try later") },
                { tag: "slippage exceeded", code: Constants.routerErrorCodes.processor.errSlippageExceeded,
                  message: qsTr("Slippage exceeded. Increase or try later") },
                { tag: "amount too low", code: Constants.routerErrorCodes.processor.errAmountTooLow,
                  message: qsTr("Amount too low. Increase amount") },
                { tag: "amount too high", code: Constants.routerErrorCodes.processor.errAmountTooHigh,
                  message: qsTr("Amount too high. Lower amount") },
                { tag: "unsupported currency", code: Constants.routerErrorCodes.processor.errUnsupportedCurrency,
                  message: qsTr("Unsupported token. Try others") },
                { tag: "unsupported chain", code: Constants.routerErrorCodes.processor.errUnsupportedChain,
                  message: qsTr("Unsupported network. Try another") },
            ]
        }

        function test_relayRouteErrorsHaveDistinctMessages(data) {
            verify(!!data.code) // the code must exist in Constants
            root.swapAdaptor.swapOutputData.reset()
            root.swapAdaptor.swapOutputData.hasError = true
            root.swapAdaptor.swapOutputData.errCode = data.code
            compare(root.swapAdaptor.errorMessage, data.message)
            root.swapAdaptor.swapOutputData.reset()
        }

        function test_routeOrderButtonHiddenWhenDisabled() {
            controlUnderTest = createTemporaryObject(componentUnderTest, root,
                                                     { swapInputParamsForm: root.swapFormData, routeOrderEnabled: false })
            launchAndVerfyModal()
            root.swapAdaptor.validSwapProposalReceived = true

            const trigger = findChild(controlUnderTest, "routeOrderButton")
            verify(!!trigger)
            verify(!trigger.visible)

            closeAndVerfyModal()
        }

        function test_routeOrderPickerDrivesTheRouterParam() {
            launchAndVerfyModal()

            // the route metrics only render once a proposal is in
            root.swapAdaptor.validSwapProposalReceived = true

            compare(root.swapFormData.selectedRouteOrder, Constants.swap.routeOrderBestReturn)

            const trigger = findChild(controlUnderTest, "routeOrderButton")
            verify(!!trigger)
            compare(trigger.text, qsTr("Best return"))

            const triggerArea = findChild(trigger, "routeOrderMouseArea")
            verify(!!triggerArea)
            triggerArea.clicked(null)

            // the dialog reparents to the overlay, so search from there
            let fastest = null
            tryVerify(() => {
                fastest = findChild(popupSearchRoot(),
                                    "routeOrderOption_" + Constants.swap.routeOrderFastest)
                return !!fastest
            }, 2000, "SwapRoutePopup did not open")

            // mouseClick on a nested delegate doesn't register here, same as the
            // slippage buttons above
            fastest.clicked()

            // the choice is what the router is asked for, and the footer follows it
            compare(root.swapFormData.selectedRouteOrder, Constants.swap.routeOrderFastest)
            tryCompare(trigger, "text", qsTr("Fastest"))

            closeAndVerfyModal()
            // and it goes back to the default with the rest of the form
            compare(root.swapFormData.selectedRouteOrder, Constants.swap.routeOrderBestReturn)
        }

        function test_payChainFilterLeavesTheReceiveSelectionAlone() {
            root.swapFormData.selectedNetworkChainId = 1
            launchAndVerfyModal()

            const payPanel = findChild(controlUnderTest, "payPanel")
            const receivePanel = findChild(controlUnderTest, "receivePanel")
            verify(!!payPanel && !!receivePanel)

            // SNT lives on chain 1 but not on 11155420 — the same shape as the BSC
            // report, where USDC's group key differs so the carried-over token has no
            // row in the other chain's catalog.
            root.swapFormData.toGroupKey = Constants.sntGroupKey
            tryCompare(receivePanel, "selectedHoldingId", Constants.sntGroupKey)
            const payHolding = payPanel.selectedHoldingId

            const chainFilter = findChild(payPanel, "chainFilter")
            verify(!!chainFilter)
            chainFilter.chainSelected(11155420)
            wait(100)

            compare(receivePanel.selectedHoldingId, Constants.sntGroupKey,
                    "the receive side does not follow the pay side's list filter")
            compare(payPanel.selectedHoldingId, payHolding,
                    "and filtering the list is not selecting a token")
            compare(root.swapFormData.selectedNetworkChainId, 1)

            closeAndVerfyModal()
        }

        // The handler fills the form only after the modal has opened, so the pay picker
        // is attached before the paying account is known. Until the account is applied
        // its rows are every account's holdings, and the pay side must not read them:
        // it would select a token another account holds and show that account's balance.
        function test_payPanelIgnoresThePickerUntilItIsScopedToTheAccount() {
            const store = root.swapAdaptor.walletAssetsStore.walletTokensStore
            const accounts = root.swapAdaptor.swapStore.accounts
            const emptyAccount = SQUtils.ModelUtils.get(accounts, 1, "address")
            const fundedAccount = SQUtils.ModelUtils.get(accounts, 0, "address")
            verify(!!emptyAccount && !!fundedAccount && emptyAccount !== fundedAccount)
            store.tokenSelectorEmptyAccounts = [emptyAccount]

            root.swapFormData.selectedNetworkChainId = 1
            controlUnderTest.open()
            tryVerify(() => controlUnderTest.opened)
            const payPanel = findChild(controlUnderTest, "payPanel")
            verify(!!payPanel)
            const holdingSelector = findChild(payPanel, "swapPayHoldingSelector")
            verify(!!holdingSelector)
            const balanceLine = findChild(payPanel, "balanceLine")
            verify(!!balanceLine)

            // no account yet: the picker is attached and holds other accounts' rows,
            // none of which may count — nothing selected, no balance
            tryVerify(() => !!payPanel.tokenSelectorModel, 2000, "deferred picker creation")
            verify(payPanel.tokenSelectorModel.count > 0, "other accounts' rows are present, to be ignored")
            compare(holdingSelector.isSelected, false)
            verify(!balanceLine.visible)
            compare(payPanel.rawValue, "0")

            root.swapFormData.selectedAccountAddress = emptyAccount
            tryCompare(payPanel.tokenSelectorModel, "accountAddress", emptyAccount)
            compare(payPanel.tokenSelectorModel.count, 0)
            tryCompare(holdingSelector, "isSelected", false)
            verify(!balanceLine.visible)
            compare(payPanel.rawValue, "0")

            // an account with holdings gets its list and the default selection
            root.swapFormData.selectedAccountAddress = fundedAccount
            tryVerify(() => payPanel.tokenSelectorModel.count > 0)
            tryCompare(holdingSelector, "isSelected", true)
            tryVerify(() => balanceLine.visible)

            store.tokenSelectorEmptyAccounts = []
            closeAndVerfyModal()
        }

        // Switching to an account that holds nothing empties the owned list; that is
        // a settled state, so the stale selection and its balance must go.
        function test_switchingToAnAccountWithNoHoldingsClearsThePaySelection() {
            const store = root.swapAdaptor.walletAssetsStore.walletTokensStore
            const accounts = root.swapAdaptor.swapStore.accounts
            const emptyAccount = SQUtils.ModelUtils.get(accounts, 1, "address")
            store.tokenSelectorEmptyAccounts = [emptyAccount]

            launchAndVerfyModal()
            const payPanel = findChild(controlUnderTest, "payPanel")
            const holdingSelector = findChild(payPanel, "swapPayHoldingSelector")
            const balanceLine = findChild(payPanel, "balanceLine")
            tryCompare(holdingSelector, "isSelected", true)
            tryVerify(() => balanceLine.visible)

            root.swapFormData.selectedAccountAddress = emptyAccount
            tryCompare(payPanel.tokenSelectorModel, "count", 0)
            tryCompare(holdingSelector, "isSelected", false)
            verify(!balanceLine.visible)
            compare(payPanel.rawValue, "0")

            store.tokenSelectorEmptyAccounts = []
            closeAndVerfyModal()
        }

        // A receive token the wallet doesn't hold and that sits past the loaded window of
        // its chain's catalog is in neither model the adaptor resolves tokens from. The
        // route still has to be converted with that token's decimals and named by its
        // symbol; the adaptor falls back to the full token list.
        function test_receiveTokenOutsideTheLoadedModelsStillGetsItsAmount() {
            const store = root.swapAdaptor.walletAssetsStore.walletTokensStore
            const rhtKey = "4663-0x000000000000000000000000000000000000r0b1"
            const rht = { key: rhtKey, groupKey: rhtKey, symbol: "RHT", name: "Robin Token", decimals: 18, chainId: 4663 }
            store.allTokensByKey = { [rhtKey]: rht }
            const row = (key, symbol, decimals, chainId, price) => ({
                key: key, groupKey: key, name: symbol, symbol: symbol, logoUri: "", decimals: decimals,
                cryptoPrice: price, currentBalance: 5, currencyBalance: 5 * price, sectionName: "",
                balances: [{ chainId: chainId, iconUrl: "", chainName: "", balance: 5, rawBalance: "5000000" }],
                tokens: [{ key: key, chainId: chainId }]
            })
            // the pickers list what the pay side holds and what the receive catalog
            // has loaded; RHT is in neither of the adaptor's models, and has no price
            store.tokenSelectorStubData = [row(sttGroupKey, "STT", 18, 11155420, 1), row(ethGroupKey, "ETH", 18, 11155420, 1), row(rhtKey, "RHT", 18, 4663, 0)]
            verify(!SQUtils.ModelUtils.getByKey(store.tokenGroupsModel, "key", rhtKey))

            controlUnderTest = createTemporaryObject(componentUnderTest, root, { swapInputParamsForm: root.swapFormData })
            launchAndVerfyModal()
            root.swapFormData.fromGroupKey = sttGroupKey
            formValuesChanged.wait()
            root.swapFormData.toGroupKey = rhtKey
            root.swapFormData.fromTokenAmount = "0.001"
            formValuesChanged.wait()
            root.swapFormData.selectedNetworkChainId = 11155420
            formValuesChanged.wait()
            fetchSuggestedRoutesCalled.wait()
            compare(root.swapFormData.toGroupKey, rhtKey, "the receive selection held")

            verify(!!root.swapAdaptor.toToken, "receive token resolved through the full token list")
            compare(root.swapAdaptor.toToken.symbol, "RHT")
            compare(root.swapAdaptor.toToken.decimals, 18)

            // the pay side is in fiat mode, mirrored onto the receive side; with no
            // price for RHT the receive side has to show the crypto amount
            const payPanel = findChild(controlUnderTest, "payPanel")
            const receivePanel = findChild(controlUnderTest, "receivePanel")
            payPanel.setFiatMode(true)
            tryCompare(payPanel, "fiatMode", true)
            compare(receivePanel.fiatMode, false)

            const txRoutes = root.dummySwapTransactionRoutes.txHasRouteNoApproval
            txRoutes.uuid = root.swapAdaptor.uuid
            root.swapStore.suggestedRoutesReady(txRoutes, "", "")
            verify(root.swapAdaptor.validSwapProposalReceived)
            compare(root.swapAdaptor.swapOutputData.hasError, false)
            const expectedAmount = SQUtils.AmountsArithmetic.div(SQUtils.AmountsArithmetic.fromString(txRoutes.amountToReceive),
                                                                 SQUtils.AmountsArithmetic.fromNumber(1, 18))
            compare(root.swapAdaptor.swapOutputData.toTokenAmount, expectedAmount.toString())
            // shown in crypto: the mirrored fiat mode has no price to convert with
            tryVerify(() => receivePanel.value > 0, 2000, "the receive amount is shown")
            fuzzyCompare(receivePanel.value, SQUtils.AmountsArithmetic.toNumber(expectedAmount), 1e-9)
            compare(receivePanel.fiatMode, false)
            const receiveText = findChild(receivePanel, "amountToSend_textField")
            verify(!!receiveText)
            verify(receiveText.text !== "", "receive input text is empty")

            closeAndVerfyModal()
        }

        // A token no account holds is outside the periodic price refresh, so the
        // side that settles on it asks the store for its price; once the price
        // lands in the picker rows the receive side turns to fiat like the pay side.
        function test_receiveTokenWithoutAPriceGetsItsPriceRequested() {
            const store = root.swapAdaptor.walletAssetsStore.walletTokensStore
            const rhtKey = "11155420-0x000000000000000000000000000000000000r0b1"
            // on the receive chain, so the receive picker lists it and its row's price is what the panel reads
            const rht = { key: rhtKey, groupKey: rhtKey, symbol: "RHT", name: "Robin Token", decimals: 18, chainId: 11155420 }
            store.allTokensByKey = { [rhtKey]: rht }
            const row = (key, symbol, decimals, chainId, price) => ({
                key: key, groupKey: key, name: symbol, symbol: symbol, logoUri: "", decimals: decimals,
                cryptoPrice: price, currentBalance: 5, currencyBalance: 5 * price, sectionName: "",
                balances: [{ chainId: chainId, iconUrl: "", chainName: "", balance: 5, rawBalance: "5000000" }],
                tokens: [{ key: key, chainId: chainId }]
            })
            store.tokenSelectorStubData = [row(sttGroupKey, "STT", 18, 11155420, 1), row(ethGroupKey, "ETH", 18, 11155420, 1), row(rhtKey, "RHT", 18, 11155420, 0)]

            controlUnderTest = createTemporaryObject(componentUnderTest, root, { swapInputParamsForm: root.swapFormData })
            launchAndVerfyModal()
            root.swapFormData.fromGroupKey = sttGroupKey
            formValuesChanged.wait()
            pricesForGroupRequested.clear()
            root.swapFormData.toGroupKey = rhtKey
            formValuesChanged.wait()
            tryVerify(() => pricesForGroupRequested.count > 0, 2000, "the receive token's price was asked for")
            const requested = []
            for (let i = 0; i < pricesForGroupRequested.count; i++)
                requested.push(pricesForGroupRequested.signalArguments[i][0])
            verify(requested.includes(rhtKey), "asked for the receive group, got " + requested.join(","))

            const payPanel = findChild(controlUnderTest, "payPanel")
            const receivePanel = findChild(controlUnderTest, "receivePanel")
            payPanel.setFiatMode(true)
            tryCompare(payPanel, "fiatMode", true)
            compare(receivePanel.fiatMode, false, "no price yet, so the receive side stays in crypto")

            // the price lands in the picker rows through the market-values update
            // (the mock picker copies the stub rows on creation, so re-seed it directly)
            receivePanel.tokenSelectorModel.sourceData = [row(sttGroupKey, "STT", 18, 11155420, 1), row(ethGroupKey, "ETH", 18, 11155420, 1), row(rhtKey, "RHT", 18, 11155420, 0.5)]
            tryCompare(receivePanel, "fiatMode", true)

            closeAndVerfyModal()
        }

        // The pay side lists what the account holds. When the default pay token is not
        // among the holdings the user is asked to pick one; the chain's native token is
        // NOT selected in its place (that showed ETH on both sides).
        function test_paySideAsksToSelectAssetWhenTheDefaultIsNotHeldAndExchangeKeepsSidesApart() {
            const store = root.swapAdaptor.walletAssetsStore.walletTokensStore
            const row = (key, symbol, chainId) => ({
                key: key, groupKey: key, name: symbol, symbol: symbol, logoUri: "", decimals: 18,
                cryptoPrice: 1, currentBalance: 5, currencyBalance: 5, sectionName: "",
                balances: [{ chainId: chainId, iconUrl: "", chainName: "", balance: 5, rawBalance: "5000000000000000000" }],
                tokens: [{ key: key, chainId: chainId }]
            })
            // the account holds ETH only; the default pay token (USDC) is not held
            store.tokenSelectorStubData = [row(ethGroupKey, "ETH", 1)]

            controlUnderTest = createTemporaryObject(componentUnderTest, root, { swapInputParamsForm: root.swapFormData })
            launchAndVerfyModal()
            compare(root.swapFormData.defaultFromGroupKey, Constants.usdcGroupKeyEvm)

            const payPanel = findChild(controlUnderTest, "payPanel")
            const receivePanel = findChild(controlUnderTest, "receivePanel")
            verify(!!payPanel && !!receivePanel)
            tryCompare(payPanel, "selectedHoldingId", "")
            compare(root.swapFormData.fromGroupKey, "")
            const payTokenText = findChild(payPanel, "tokenSelectorContentItemText")
            verify(!!payTokenText)
            compare(payTokenText.text, qsTr("Select asset"))
            tryCompare(receivePanel, "selectedHoldingId", ethGroupKey)

            // the exchange moves ETH to the pay side; the receive side must not keep
            // (or fall back to) the same token on the same chain
            const swapExchangeButton = findChild(controlUnderTest, "swapExchangeButton")
            verify(!!swapExchangeButton)
            swapExchangeButton.clicked()
            tryCompare(payPanel, "selectedHoldingId", ethGroupKey)
            receivePanel.reevaluateSelectedId()
            const reevaluated = createTemporaryQmlObject("import QtQml; Timer { interval: 0; running: true }", root)
            tryVerify(() => !reevaluated.running)
            compare(receivePanel.selectedHoldingId, "")
            compare(root.swapFormData.fromGroupKey, ethGroupKey)
            compare(root.swapFormData.toGroupKey, "")
            const receiveTokenText = findChild(receivePanel, "tokenSelectorContentItemText")
            verify(!!receiveTokenText)
            compare(receiveTokenText.text, qsTr("Select asset"))

            store.tokenSelectorStubData = []
            closeAndVerfyModal()
        }

        // The receive side always gets its own destination picker on open (so
        // browsing either side's list can't disturb the other), seeded like the
        // pay one; switching to a bridge afterwards must not build anything new.
        function test_receivePickerIsBuiltAndSeededOnOpen() {
            const store = root.swapAdaptor.walletAssetsStore.walletTokensStore
            store.createdKinds = []

            launchAndVerfyModal()

            const receivePanel = findChild(controlUnderTest, "receivePanel")
            verify(!!receivePanel)
            tryVerify(() => !!receivePanel.tokenSelectorModel, 2000,
                      "destination picker built on open")
            verify(store.createdKinds.indexOf(3) !== -1,
                   "a kind-3 (destination catalog) picker was created, got kinds: "
                   + JSON.stringify(store.createdKinds))

            const receiveModel = receivePanel.tokenSelectorModel
            tryCompare(receiveModel, "searchCallCount", 1) // seeded

            store.createdKinds = []
            root.swapFormData.toNetworkChainId = 10 // != source chain => bridge
            compare(store.createdKinds.length, 0,
                    "switching to a bridge builds no new picker")
            compare(receivePanel.tokenSelectorModel, receiveModel,
                    "the receive panel keeps its picker across the bridge switch")

            closeAndVerfyModal()
        }

        function test_confirmLabelAndSendTypeFollowSwapOrBridge_data() {
            return [
                { tag: "same-chain swap", fromKey: sttGroupKey, toKey: sttGroupKey, fromChain: 11155420, toChain: 11155420, sendType: Constants.SendType.Swap },
                { tag: "bridge same token", fromKey: ethGroupKey, toKey: ethGroupKey, fromChain: 11155420, toChain: 10, sendType: Constants.SendType.Bridge },
                { tag: "bridge different tokens", fromKey: ethGroupKey, toKey: sttGroupKey, fromChain: 11155420, toChain: 10, sendType: Constants.SendType.Bridge },
            ]
        }

        function test_confirmLabelAndSendTypeFollowSwapOrBridge(spec) {
            root.swapAdaptor.reset()
            launchAndVerfyModal()

            const payPanel = findChild(controlUnderTest, "payPanel")
            const receivePanel = findChild(controlUnderTest, "receivePanel")
            verify(!!payPanel && !!receivePanel)

            fetchSuggestedRoutesCalled.clear()
            formValuesChanged.clear()
            root.swapStore.lastRouteRequest = null
            if (root.swapFormData.fromGroupKey !== spec.fromKey) {
                root.swapFormData.fromGroupKey = spec.fromKey
                formValuesChanged.wait()
            }
            if (root.swapFormData.toGroupKey !== spec.toKey) {
                root.swapFormData.toGroupKey = spec.toKey
                formValuesChanged.wait()
            }
            root.swapFormData.fromTokenAmount = ""
            formValuesChanged.wait()
            root.swapFormData.fromTokenAmount = "0.001"
            waitForRendering(receivePanel)
            formValuesChanged.wait()
            if (root.swapFormData.selectedNetworkChainId !== spec.fromChain) {
                root.swapFormData.selectedNetworkChainId = spec.fromChain
                formValuesChanged.wait()
            }
            if (root.swapFormData.toNetworkChainId !== spec.toChain) {
                root.swapFormData.toNetworkChainId = spec.toChain
                formValuesChanged.wait()
            }
            if (spec.toChain !== spec.fromChain) {
            }

            fetchSuggestedRoutesCalled.wait()
            const request = root.swapStore.lastRouteRequest
            verify(!!request, "route request captured")
            compare(request.fromChainID, spec.fromChain)
            compare(request.toChainID, spec.toChain)
            compare(request.sendType, spec.sendType)

            const txRoutes = root.dummySwapTransactionRoutes.txNoRoutes
            txRoutes.uuid = root.swapAdaptor.uuid
            root.swapStore.suggestedRoutesReady(txRoutes, "NO_ROUTES", "No routes found")

            const signButton = findChild(controlUnderTest, "signButton")
            verify(!!signButton)
            tryCompare(signButton, "text", expectedConfirmText())

            closeAndVerfyModal()
        }

        readonly property string approvalHash: "0x877ffe47fc29340312611d4e833ab189fe4f4152b01cc9a05bb4125b81b2a89a"

        function openWithPendingApproval(props) {
            openWithRelayRoute(props)
            root.swapAdaptor.sendApproveTx()
            root.swapStore.transactionSent(root.swapAdaptor.uuid, root.swapFormData.selectedNetworkChainId, true, approvalHash, "")
            verify(root.swapAdaptor.approvalPending)
        }

        function test_pendingApprovalLocksTheForm() {
            openWithPendingApproval({ routeOrderEnabled: true })
            const inputs = ["payPanel", "receivePanel", "swapExchangeButton", "amountSlider", "slippageButton", "routeOrderMouseArea"]
                .map(name => findChild(controlUnderTest, name))
            for (const input of inputs)
                verify(!input.enabled, input.objectName)

            root.swapStore.transactionSendingComplete(approvalHash, "Failed")
            for (const input of inputs)
                tryCompare(input, "enabled", true)
            closeAndVerfyModal()
        }

        function test_amountLosesFocusOnceApprovalIsSigned() {
            const popupSpy = createTemporaryObject(openPopupSpyComponent, root)
            openWithRelayRoute()
            const payPanel = findChild(controlUnderTest, "payPanel")
            const focusInPayPanel = () => {
                let item = controlUnderTest.contentItem.Window.activeFocusItem
                while (!!item && item !== payPanel)
                    item = item.parent
                return !!item
            }
            payPanel.forceActiveFocus()
            verify(focusInPayPanel())

            findChild(controlUnderTest, "signButton").clicked()
            compare(popupSpy.count, 1)
            const approvePopup = popupSpy.signalArguments[0][0].createObject(root)
            approvePopup.open()
            tryCompare(approvePopup, "opened", true)
            approvePopup.accept()
            root.swapStore.transactionSent(root.swapAdaptor.uuid, root.swapFormData.selectedNetworkChainId, true, approvalHash, "")
            tryVerify(() => !approvePopup || !approvePopup.visible)

            // or Android's Back stops working
            const scrollView = findChild(controlUnderTest, "swapModalScrollView")
            tryVerify(() => scrollView.activeFocus)
            verify(!focusInPayPanel())

            root.swapStore.transactionSendingComplete(approvalHash, "Failed")
            tryCompare(payPanel, "enabled", true)
            verify(!focusInPayPanel())
            verify(scrollView.activeFocus)
            closeAndVerfyModal()
        }

        function test_openedLinkClosesTheModal_data() {
            return [
                { tag: "Status browser", approvalPending: false, inStatus: true, closes: true },
                { tag: "system browser", approvalPending: false, inStatus: false, closes: true },
                { tag: "Status browser, approval pending", approvalPending: true, inStatus: true, closes: true },
                { tag: "system browser, approval pending", approvalPending: true, inStatus: false, closes: false },
            ]
        }

        function test_openedLinkClosesTheModal(data) {
            if (data.approvalPending)
                openWithPendingApproval()
            else
                openWithRelayRoute()
            Global.linkOpenedExternally("https://optimistic.etherscan.io", data.inStatus)
            compare(controlUnderTest.opened, !data.closes)
            compare(root.swapAdaptor.approvalPending, data.approvalPending)
            closeAndVerfyModal()
        }

        function test_slowApprovalCanBeDropped() {
            openWithPendingApproval()
            const refreshButton = findChild(controlUnderTest, "refreshQuoteButton")
            const payPanel = findChild(controlUnderTest, "payPanel")
            verify(!refreshButton.enabled)

            controlUnderTest.approvalSlowInterval = 50
            root.swapStore.transactionSent(root.swapAdaptor.uuid, root.swapFormData.selectedNetworkChainId, true, "0xb", "")
            tryCompare(refreshButton, "enabled", true)
            verify(!payPanel.enabled)

            fetchSuggestedRoutesCalled.clear()
            refreshButton.clicked()
            verify(!root.swapAdaptor.approvalPending)
            verify(payPanel.enabled)
            verify(!findChild(controlUnderTest, "slowApprovalWarning").visible)
            fetchSuggestedRoutesCalled.wait()
            closeAndVerfyModal()
        }

        function test_slowApprovalIsExplained() {
            openWithRelayRoute()
            compare(controlUnderTest.approvalSlowInterval, 60 * 1000)
            const warning = findChild(controlUnderTest, "slowApprovalWarning")
            verify(!!warning)
            const timer = findChild(controlUnderTest, "approvalSlowTimer")
            verify(!!timer)
            const timePasses = () => {
                controlUnderTest.approvalSlowInterval = 1
                tryCompare(warning, "visible", true)
                controlUnderTest.approvalSlowInterval = 60 * 1000
            }

            root.swapAdaptor.sendApproveTx()
            verify(!timer.running, "nothing was sent yet")

            const approvalSent = () => root.swapStore.transactionSent(
                                   root.swapAdaptor.uuid, root.swapFormData.selectedNetworkChainId, true, approvalHash, "")
            approvalSent()
            verify(!warning.visible)
            timePasses()
            compare(warning.text, "Higher network fees or an earlier pending transaction may be delaying approval. You can wait here or return once it's confirmed in History")

            root.swapStore.transactionSendingComplete(approvalHash, "Failed")
            verify(!warning.visible)
            root.swapAdaptor.sendApproveTx()
            approvalSent()
            verify(!warning.visible)
            timePasses()

            root.swapStore.transactionSendingComplete(approvalHash, "Success")
            verify(!warning.visible)
            closeAndVerfyModal()
        }
    }
}
