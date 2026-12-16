import QtQuick
import QtTest

import StatusQ.Core.Utils as SQUtils

import Models
import Mocks
import utils

import mainui.Handlers
import shared.stores as SharedStores
import shared.stores.send
import AppLayouts.Wallet
import AppLayouts.Wallet.stores as WalletStores

Item {
    id: root

    width: 800
    height: 900

    readonly property string account: "0x7F47C2e18a4BBf5487E6fb082eC2D9Ab0E6d7240"

    property var signModal: null

    Connections {
        target: Global
        function onOpenPopupRequested(popupComponent, params) {
            root.signModal = popupComponent.createObject(root, params)
            root.signModal.open()
        }
    }

    ListModel {
        id: routeModel

        function fill(overrides = {}) {
            clear()
            append(Object.assign({
                index: 0, processorName: "Transfer", fromChain: 10, toChain: 10,
                fromChainEIP1559Compliant: true, fromChainNoBaseFee: false, fromChainNoPriorityFee: false,
                suggestedNonEIP1559GasPrice: "0", suggestedNonEIP1559EstimatedTime: 0,
                suggestedMaxFeesPerGasLowLevel: "98685", suggestedPriorityFeePerGasLowLevel: "1080",
                suggestedEstimatedTimeLowLevel: 12,
                suggestedMaxFeesPerGasMediumLevel: "391910", suggestedPriorityFeePerGasMediumLevel: "1100",
                suggestedEstimatedTimeMediumLevel: 2,
                suggestedMaxFeesPerGasHighLevel: "5977025", suggestedPriorityFeePerGasHighLevel: "5000000",
                suggestedEstimatedTimeHighLevel: 2,
                suggestedMinPriorityFee: "1080", suggestedMaxPriorityFee: "5000000", currentBaseFee: "95322",
                suggestedTxNonce: "178", suggestedTxGasAmount: "22050", estimatedTxGasAmount: "21000",
                suggestedApprovalTxNonce: "0", suggestedApprovalGasAmount: "0", estimatedApprovalGasAmount: "0",
                recipientIsNewAccount: false,
                txNonce: "178", txGasPrice: "0", txGasFeeMode: Constants.FeePriorityModeType.Normal,
                txMaxFeesPerGas: "98685", txBaseFee: "95322", txPriorityFee: "1080", txGasAmount: "22050",
                txEstimatedTime: 12, estimatedTime: 12, txFee: "2176004250", txL1Fee: "0", txTotalFee: "2176004250",
                approvalRequired: false, approvalTxNonce: "0", approvalGasPrice: "0", approvalGasFeeMode: 0,
                approvalMaxFeesPerGas: "0", approvalBaseFee: "0", approvalPriorityFee: "0", approvalGasAmount: "0",
                approvalEstimatedTime: 0, approvalFee: "0", approvalL1Fee: "0"
            }, overrides))
        }
    }

    Component {
        id: handlerComponent

        SendModalHandler {
            id: handler

            readonly property var accounts: WalletAccountsModel {}
            readonly property var networks: NetworksModel.flatNetworks

            popupParent: root
            transactionStore: TransactionStore {}
            walletCollectiblesStore: WalletStores.CollectiblesStore {
                function createCollectiblesSelectorModel() { return { model: null, id: 0 } }
                function releaseCollectiblesSelectorModel(id) {}
            }
            transactionStoreNew: WalletStores.TransactionStoreNew {
                id: store

                property string uuid
                property var customTxDetails: []
                property int transfers: 0

                function fetchSuggestedRoutes(uuid) { store.uuid = uuid }
                function resetData() {}
                function getEstimatedTime() { return 12 }
                function setFeeMode() {}
                function setCustomTxDetails(nonce, gasAmount, gasPrice, maxFeesPerGas, priorityFee) {
                    customTxDetails.push({ nonce, gasAmount, gasPrice, maxFeesPerGas, priorityFee })
                }
                function authenticateAndTransfer() { transfers++ }
            }
            networksStore: SharedStores.NetworksStore {}
            networkConnectionStore: SharedStores.NetworkConnectionStore {
                readonly property var networkConnectionModuleInst: ({ marketValuesNetworkConnection: { completelyDown: false } })
            }
            myPublicKey: ""
            ensRegisteredAddress: ""
            stickersMarketAddress: ""
            stickersNetworkId: ""
            walletAccountsModel: accounts
            groupedAccountAssetsModel: GroupedAccountsAssetsModel {}
            tokenGroupsModel: TokenGroupsModel {}
            collectiblesBySymbolModel: ListModel {}
            flatNetworksModel: networks
            filteredFlatNetworksModel: networks
            areTestNetworksEnabled: false
            showCommunityAssetsInSend: false
            savedAddressesModel: ListModel {}
            recentRecipientsModel: ListModel {}
            fnResolveENS: () => {}
            fnGetEnsnameResolverAddress: () => ""
            currentCurrency: "USD"
            fnFormatCurrencyAmount: (amount, symbol) => "%1 %2".arg(amount).arg(symbol)
            fnFormatCurrencyAmountFromBigInt: (balance, symbol) => "%1 %2".arg(balance).arg(symbol)
            detailedCollectible: ({ contractAddress: "", tokenId: "", name: "", backgroundColor: "", mediaUrl: "", mediaType: "", imageUrl: "" })
            isDetailedCollectibleLoading: false
            fnGetDetailedCollectible: () => {}
            fnResetDetailedCollectible: () => {}
            fnGetOpenSeaUrl: () => ""
        }
    }

    Component {
        id: tokensStoreComponent

        QtObject {
            property Component selector: TokenSelectorModelMock { sourceModel: TokenGroupsModel {} }

            function createTokenSelectorModel(kind) { return { model: selector.createObject(root), id: 0 } }
            function releaseTokenSelectorModel(id) {}
            function getTokenByKeyOrGroupKeyFromAllTokens(key) { return {} }
        }
    }

    TestCase {
        name: "SendModalHandler"
        when: windowShown

        property var handler
        property var store
        property var sendModal

        function init() {
            WalletStores.RootStore.tokensStore = createTemporaryObject(tokensStoreComponent, root)
            handler = createTemporaryObject(handlerComponent, root)
            store = handler.transactionStoreNew
            handler.openSend({
                interactive: false,
                sendType: Constants.SendType.Transfer,
                selectedAccountAddress: root.account,
                selectedChainId: 10,
                selectedGroupKey: Constants.ethGroupKey,
                selectedRawAmount: "73219306466729",
                selectedRecipientAddress: "0xA858DDc0445d8131daC4d1DE01f834ffcbA52Ef1"
            })
            sendModal = handler.simpleSendModalComponent.instance
            tryCompare(sendModal, "opened", true)
            tryVerify(() => store.uuid !== "")
            routeReceived()
        }

        function cleanup() {
            closeReview()
            sendModal.close()
            tryVerify(() => !handler.simpleSendModalComponent.instance)
            WalletStores.RootStore.tokensStore = undefined
        }

        function routeReceived(overrides = {}, errorCode = "") {
            routeModel.fill(overrides)
            store.suggestedRoutesReady(store.uuid, routeModel, errorCode, "")
        }

        function routeFailed(errorCode) {
            routeModel.clear()
            store.suggestedRoutesReady(store.uuid, routeModel, errorCode, "")
        }

        function openReview() {
            sendModal.reviewSendClicked()
            tryCompare(root.signModal, "opened", true)
            return root.signModal
        }

        function closeReview() {
            if (!root.signModal)
                return
            root.signModal.reject()
            tryVerify(() => !root.signModal)
        }

        function confirmCustomSettings(edits = {}) {
            root.signModal.internalPopupActive = true
            tryVerify(() => !!findChild(root.signModal, "transactionSettings"))
            const settings = findChild(root.signModal, "transactionSettings")
            settings.selectedFeeMode = Constants.FeePriorityModeType.Custom
            for (const input in edits)
                findChild(settings, input).text = edits[input]
            const confirmButton = findChild(settings, "transactionSettingsConfirmButton")
            tryCompare(confirmButton, "enabled", true)
            const baseFeeInput = findChild(settings, "customBaseFeeOrGasPriceInput")
            tryVerify(() => !!baseFeeInput.bottomLabelMessageRightCmp.text, undefined, "price is calculated")
            confirmButton.clicked()
            tryCompare(root.signModal, "internalPopupActive", false)
            return store.customTxDetails[store.customTxDetails.length - 1]
        }

        function signButton() {
            return findChild(root.signModal.footer, "signButton")
        }

        function test_signAfterCustomSettings_data() {
            return [
                { tag: "displayed values", edits: {}, gas: "22050" },
                { tag: "gas amount + 1", edits: { customGasAmountInput: "22051" }, gas: "22051" },
            ]
        }

        function test_signAfterCustomSettings(data) {
            openReview()
            const sent = confirmCustomSettings(data.edits)
            compare(sent.gasAmount, data.gas)
            compare(sent.maxFeesPerGas, "98685")
            compare(sent.priorityFee, "1080")

            routeReceived({ txGasFeeMode: Constants.FeePriorityModeType.Custom, txGasAmount: data.gas })
            signButton().clicked()
            compare(store.transfers, 1)
        }

        function test_cannotSignUnusableRoute_data() {
            const errors = Constants.routerErrorCodes
            return [
                { tag: "no route, no reason given", hasRoute: false, code: "", shownFor: errors.errInternal },
                { tag: "no route", hasRoute: false, code: errors.errInternal, shownFor: errors.errInternal },
                { tag: "no route, generic error", hasRoute: false, code: errors.errGeneric, shownFor: errors.errGeneric },
                { tag: "route the account can't pay for", hasRoute: true, code: errors.router.errNotEnoughNativeBalance,
                  shownFor: errors.router.errNotEnoughNativeBalance },
            ]
        }

        function test_cannotSignUnusableRoute(data) {
            openReview()
            if (data.hasRoute)
                routeReceived({}, data.code)
            else
                routeFailed(data.code)
            tryCompare(signButton(), "interactive", false)
            compare(findChild(root.signModal.footer, "footerSignErrorText").text,
                    WalletUtils.getRouterErrorBasedOnCode(data.shownFor))

            routeReceived()
            tryCompare(signButton(), "interactive", true)
            signButton().clicked()
            compare(store.transfers, 1)
        }

        function test_reviewClosesWhenTheFormIsNoLongerValid() {
            const review = openReview()
            const errors = []
            review.routeErrorChanged.connect(() => errors.push(review.routeError))
            sendModal.selectedRawAmount = ""
            tryVerify(() => !root.signModal)
            compare(errors.length, 0, "no error flashes while it closes")
            compare(store.transfers, 0)

            sendModal.selectedRawAmount = "73219306466729"
            tryCompare(sendModal, "routesLoading", true)
            routeReceived()
            openReview()
            tryCompare(signButton(), "interactive", true)
            signButton().clicked()
            compare(store.transfers, 1)
        }

        function test_failedRefreshKeepsTheRouteSignable() {
            openReview()
            routeReceived({}, Constants.routerErrorCodes.errGeneric)
            compare(findChild(root.signModal.footer, "footerSignErrorText").text, "")
            verify(signButton().interactive)
        }

        function test_failedRefreshKeepsTheRouteError() {
            const notEnoughEth = Constants.routerErrorCodes.router.errNotEnoughNativeBalance
            openReview()
            routeReceived({}, notEnoughEth)
            routeReceived({}, Constants.routerErrorCodes.errGeneric)
            compare(findChild(root.signModal.footer, "footerSignErrorText").text, WalletUtils.getRouterErrorBasedOnCode(notEnoughEth))
            verify(!signButton().interactive)
        }

        function test_onlyAnEditedNonceIsSent_data() {
            return [
                { tag: "not edited", edits: {}, nonce: -1 },
                { tag: "only the fee edited", edits: { customBaseFeeOrGasPriceInput: "1" }, nonce: -1 },
                { tag: "edited", edits: { customNonceInput: "177" }, nonce: 177 },
            ]
        }

        function test_onlyAnEditedNonceIsSent(data) {
            openReview()
            compare(confirmCustomSettings(data.edits).nonce, data.nonce)
        }

        function test_openReviewFollowsANewRoute() {
            openReview()
            const oldUuid = store.uuid
            sendModal.formChanged()
            const errorText = findChild(root.signModal.footer, "footerSignErrorText")
            verify(!signButton().interactive)
            compare(errorText.text, "", "loading is not an error")

            store.suggestedRoutesReady(oldUuid, routeModel, "", "")
            verify(!signButton().interactive, "that route is outdated")
            compare(errorText.text, "")

            routeReceived()
            tryCompare(signButton(), "interactive", true)
            signButton().clicked()
            compare(store.transfers, 1)
        }

        function test_reviewOpensAgainAfterANewRoute() {
            openReview()
            sendModal.formChanged()
            routeReceived()
            closeReview()
            openReview()
            tryCompare(signButton(), "interactive", true)
            signButton().clicked()
            compare(store.transfers, 1)
        }

        function test_reviewStartsOverAfterSigning() {
            openReview()
            signButton().clicked()
            tryVerify(() => !root.signModal)
            sendModal.formChanged()
            routeReceived()
            openReview()
            tryCompare(signButton(), "interactive", true)
            signButton().clicked()
            compare(store.transfers, 2)
        }

        function test_canceledReviewShowsNoError() {
            const review = openReview()
            review.reject()
            compare(review.routeError, "")
        }

        function test_refusedRouteIsFetchedAndReviewedAgain() {
            openReview()
            signButton().clicked()
            tryVerify(() => !root.signModal)
            const refusedUuid = store.uuid
            store.transactionSent(refusedUuid, 10, false, "", Constants.walletSection.routeNeedsReview)
            verify(store.uuid !== refusedUuid)
            routeReceived()
            openReview()
            tryCompare(signButton(), "interactive", true)
            signButton().clicked()
            compare(store.transfers, 2)
        }

        function test_closedReviewIgnoresRefreshes() {
            failOnWarning(/refreshTxSettings|updateCustomFields/)
            openReview()
            confirmCustomSettings()
            closeReview()
            openReview()
            routeReceived()
        }
    }
}
