import QtQml

import StatusQ
import StatusQ.Core.Utils

import utils

import shared.stores
import AppLayouts.Wallet
import AppLayouts.Wallet.helpers
import AppLayouts.Wallet.stores as WalletStore

import QtModelsToolkit

QObject {
    id: root

    required property CurrenciesStore currencyStore
    required property WalletStore.WalletAssetsStore walletAssetsStore
    required property WalletStore.SwapStore swapStore
    required property SwapInputParamsForm swapFormData
    required property SwapOutputData swapOutputData
    required property NetworksStore networksStore

    // the below 2 properties holds the state of finding a swap proposal
    property bool validSwapProposalReceived: false
    property bool swapProposalLoading: false

    // the below 2 properties holds the state of finding a swap proposal
    property bool approvalPending: false
    property bool approvalSuccessful: false

    // the main swap tx is being built and sent, possibly for a route replaced since
    readonly property bool swapTxPending: d.sentUuid !== ""
    readonly property bool txPending: root.approvalPending || root.swapTxPending
    readonly property string pendingApprovalTxHash: root.approvalPending ? d.txHash : ""

    // nothing was sent, the route must be fetched and reviewed again
    signal routeReviewRequired()
    // the main swap tx was sent, or failed for another reason than a review or a cancel
    signal swapTxFinished()

    // the below property holds internal checks done by the SwapModal
    property bool amountEnteredGreaterThanBalance: false

    /** the chain each side holds the token groups of, -1 for none, see holdChainTokenGroups **/
    readonly property int fromCatalogChainId: d.fromCatalogChainId
    readonly property int toCatalogChainId: d.toCatalogChainId
    /** each side's held chain token groups; both sides on one chain share one model **/
    readonly property var fromChainTokenGroupsModel: fromChainHolder.model
    readonly property var toChainTokenGroupsModel: toChainHolder.model
    readonly property bool fromChainTokenGroupsLoading: fromChainHolder.loading
    readonly property bool toChainTokenGroupsLoading: toChainHolder.loading

    // To expose the selected from and to Token from the SwapModal. The entries cover
    // the wallet's tokens of interest and the lazily loaded window of each side's
    // chain catalog; a token outside both (not held, and past the first rows of a
    // chain's catalog) is looked up in the full token list, so a route to it can
    // still be converted with its decimals and named by its symbol.
    readonly property var fromToken: fromTokenEntry.available ? fromTokenEntry.item
                                                              : (fromTokenCatalogEntry.available ? fromTokenCatalogEntry.item
                                                                                                 : d.tokenFromAllTokens(root.swapFormData.fromGroupKey))
    readonly property var toToken: toTokenEntry.available ? toTokenEntry.item
                                                          : (toTokenCatalogEntry.available ? toTokenCatalogEntry.item
                                                                                           : d.tokenFromAllTokens(root.swapFormData.toGroupKey))

    onFromTokenChanged: d.ensurePriced(root.fromToken, root.swapFormData.fromGroupKey)
    onToTokenChanged: d.ensurePriced(root.toToken, root.swapFormData.toGroupKey)

    /** the user's own wallet accounts, usable as sender or recipient **/
    readonly property var accountsModel: root.swapStore.accounts

    readonly property string uuid: d.uuid
    readonly property var filteredFlatNetworksModel: root.networksStore.activeNetworks

    /** The active chain on which the account holds the token group, `preferredChainId`
        when it qualifies, else the first one found; -1 when the account holds it nowhere **/
    function chainHoldingGroup(groupKey, accountAddress, preferredChainId) {
        if (!groupKey || !accountAddress)
            return -1
        const balances = ModelUtils.getByKey(root.walletAssetsStore.groupedAccountAssetsModel, "key", groupKey, "balances")
        if (!balances)
            return -1
        const account = accountAddress.toLowerCase()
        const zero = AmountsArithmetic.fromString("0")
        let firstHeld = -1
        for (let i = 0; i < balances.rowCount(); i++) {
            const row = ModelUtils.get(balances, i)
            if (row.account.toLowerCase() !== account
                    || !ModelUtils.contains(root.filteredFlatNetworksModel, "chainId", row.chainId)
                    || AmountsArithmetic.cmp(AmountsArithmetic.fromString(row.balance), zero) <= 0)
                continue
            if (row.chainId === preferredChainId)
                return row.chainId
            if (firstHeld === -1)
                firstHeld = row.chainId
        }
        return firstHeld
    }

    readonly property string errorMessage: d.errorMessage
    readonly property bool isEthBalanceInsufficient: d.isEthBalanceInsufficient
    readonly property bool isTokenBalanceInsufficient: d.isTokenBalanceInsufficient
    readonly property bool isBalanceInsufficientForSwap: d.isBalanceInsufficientForSwap

    QtObject {
        id: d

        property string uuid

        property int fromCatalogChainId: -1
        property int toCatalogChainId: -1
        // the wallet's group keys, loaded first in each side's chain model
        property string mandatoryKeys
        // storing txHash to verify against tx completed event
        property string txHash
        // the route the main swap tx was sent for
        property string sentUuid

        readonly property string nativeTokenSymbol: Utils.getNativeTokenSymbol(root.swapFormData.selectedNetworkChainId)
        readonly property string nativeTokenKey: Utils.getNativeTokenKey(root.swapFormData.selectedNetworkChainId)

        function ensurePriced(token, groupKey) {
            if (!token || !groupKey)
                return
            if (!!token.marketDetails && !!token.marketDetails.currencyPrice
                    && token.marketDetails.currencyPrice.amount > 0)
                return
            root.walletAssetsStore.walletTokensStore.ensurePricesForGroup(groupKey)
        }

        // last resort for a token no loaded model carries: symbol and decimals only,
        // no market details (the store's lookup is a synchronous backend call)
        function tokenFromAllTokens(key) {
            if (!key)
                return null
            const token = root.walletAssetsStore.walletTokensStore.getTokenByKeyOrGroupKeyFromAllTokens(key)
            return !!token && !!token.symbol ? token : null
        }

        // Properties to handle error states
        readonly property bool isRouteEthBalanceInsufficient: root.validSwapProposalReceived && root.swapOutputData.errCode === Constants.routerErrorCodes.router.errNotEnoughNativeBalance

        readonly property bool isRouteTokenBalanceInsufficient: root.validSwapProposalReceived && root.swapOutputData.errCode === Constants.routerErrorCodes.router.errNotEnoughTokenBalance

        readonly property bool amountExceedsSafeBalance: !root.validSwapProposalReceived
                                                         && !root.swapProposalLoading
                                                         && root.amountEnteredGreaterThanBalance

        readonly property bool isTokenBalanceInsufficient: {
            if (!!root.fromToken && !!root.fromToken.symbol) {
                return (amountExceedsSafeBalance || isRouteTokenBalanceInsufficient) &&
                        root.fromToken.symbol !== nativeTokenSymbol
            }
            return false
        }

        readonly property bool isEthBalanceInsufficient: {
            if (!!root.fromToken && !!root.fromToken.symbol) {
                return (amountExceedsSafeBalance && root.fromToken.symbol === nativeTokenSymbol) ||
                        isRouteEthBalanceInsufficient
            }
            return false
        }

        readonly property bool isBalanceInsufficientForSwap: {
            if (!!root.fromToken && !!root.fromToken.symbol) {
                return (amountExceedsSafeBalance && root.fromToken.symbol === nativeTokenSymbol) ||
                        (isTokenBalanceInsufficient && root.fromToken.symbol !== nativeTokenSymbol)
            }
            return false
        }

        readonly property bool isBalanceInsufficientForFees: !isBalanceInsufficientForSwap && isEthBalanceInsufficient

        property string errorMessage: {
            if (isBalanceInsufficientForSwap) {
                return qsTr("Insufficient funds")
            } else if (isBalanceInsufficientForFees) {
                return qsTr("Not enough ETH to pay fees")
            } else if (root.swapOutputData.hasError) {
                // TOOD #15874: Unify with WalletUtils router error code handling
                switch (root.swapOutputData.errCode) {
                    case Constants.routerErrorCodes.processor.errPriceTimeout:
                        return qsTr("Getting a quote timed out. Retry ↺")
                    case Constants.routerErrorCodes.processor.errNotEnoughLiquidity:
                        return qsTr("Low liquidity. Lower amount or try later")
                    case Constants.routerErrorCodes.processor.errNoRoutesFound:
                        return qsTr("No route. Try other tokens or networks")
                    case Constants.routerErrorCodes.processor.errNoQuotesAvailable:
                        return qsTr("No quotes right now. Try later")
                    case Constants.routerErrorCodes.processor.errSlippageExceeded:
                        return qsTr("Slippage exceeded. Increase or try later")
                    case Constants.routerErrorCodes.processor.errAmountTooLow:
                        return qsTr("Amount too low. Increase amount")
                    case Constants.routerErrorCodes.processor.errAmountTooHigh:
                        return qsTr("Amount too high. Lower amount")
                    case Constants.routerErrorCodes.processor.errPriceImpactTooHigh:
                        return qsTr("High price impact. Lower amount or try later")
                    case Constants.routerErrorCodes.processor.errUnsupportedCurrency:
                        return qsTr("Unsupported token. Try others")
                    case Constants.routerErrorCodes.processor.errUnsupportedChain:
                        return qsTr("Unsupported network. Try another")
                    case Constants.routerErrorCodes.processor.errSwapParaswapCustomError:
                        // matched against the backend's (English) Paraswap error text, so not translated
                        const errMsg = "No routes found with enough liquidity"
                        if (root.swapOutputData.errDescription.indexOf(errMsg) !== -1) {
                            return qsTr("Low liquidity. Lower amount or try later")
                        }
                }
                return qsTr("Hit an issue. Change amount, token, or retry ↺")
            }
            return ""
        }
    }

    ChainTokenGroupsHolder {
        id: fromChainHolder

        tokensStore: root.walletAssetsStore.walletTokensStore
        chainId: d.fromCatalogChainId
        mandatoryKeys: d.mandatoryKeys
    }

    ChainTokenGroupsHolder {
        id: toChainHolder

        tokensStore: root.walletAssetsStore.walletTokensStore
        chainId: d.toCatalogChainId
        mandatoryKeys: d.mandatoryKeys
    }

    ModelEntry {
        id: fromTokenEntry
        sourceModel: root.walletAssetsStore.walletTokensStore.tokenGroupsModel
        key: "key"
        value: root.swapFormData.fromGroupKey
    }

    ModelEntry {
        id: toTokenEntry
        sourceModel: root.walletAssetsStore.walletTokensStore.tokenGroupsModel
        key: "key"
        value: root.swapFormData.toGroupKey
    }

    ModelEntry {
        id: fromTokenCatalogEntry
        sourceModel: root.fromChainTokenGroupsModel
        key: "key"
        value: root.swapFormData.fromGroupKey
    }

    ModelEntry {
        id: toTokenCatalogEntry
        sourceModel: root.toChainTokenGroupsModel
        key: "key"
        value: root.swapFormData.toGroupKey
    }

    Connections {
        target: root.swapStore
        function onSuggestedRoutesReady(txRoutes, errCode, errDescription) {
            if (txRoutes.uuid !== d.uuid) {
                // Suggested routes for a different fetch, ignore
                return
            }
            root.swapOutputData.reset()
            root.validSwapProposalReceived = false
            root.swapProposalLoading = false
            root.swapOutputData.rawPaths = txRoutes.rawPaths
            root.swapOutputData.errCode = errCode
            root.swapOutputData.errDescription = errDescription
            // if valid route was found
            if(txRoutes.suggestedRoutes.count > 0) {
                if (!root.toToken) {
                    root.swapOutputData.hasError = true
                    return
                }
                root.validSwapProposalReceived = true
                root.swapOutputData.toTokenAmount = AmountsArithmetic.div(AmountsArithmetic.fromString(txRoutes.amountToReceive), AmountsArithmetic.fromNumber(1, root.toToken.decimals)).toString()

                let gasTimeEstimate = txRoutes.gasTimeEstimate
                let totalTokenFeesInFiat = 0
                if (!!root.fromToken && !!root.fromToken.marketDetails && !!root.fromToken.marketDetails.currencyPrice)
                    totalTokenFeesInFiat = gasTimeEstimate.totalTokenFees * root.fromToken.marketDetails.currencyPrice.amount
                root.swapOutputData.totalFees = root.currencyStore.getFiatValue(gasTimeEstimate.totalFeesInNativeCrypto, d.nativeTokenKey) + totalTokenFeesInFiat
                let bestPath = ModelUtils.get(txRoutes.suggestedRoutes, 0, "route")

                root.swapOutputData.txFeesWei = AmountsArithmetic.sum(AmountsArithmetic.fromString(bestPath.txFeeInWei), AmountsArithmetic.fromString(bestPath.txL1FeeInWei)).toString()
                const txFeesNative = Utils.nativeTokenRawToDecimal(root.swapFormData.selectedNetworkChainId, root.swapOutputData.txFeesWei)
                root.swapOutputData.txFeesInFiat = root.currencyStore.getFiatValue(txFeesNative, d.nativeTokenKey)

                root.swapOutputData.approvalTxFeesWei = AmountsArithmetic.sum(AmountsArithmetic.fromString(bestPath.approvalFeeInWei), AmountsArithmetic.fromString(bestPath.approvalL1FeeInWei)).toString()
                const txApprovalFeesNative = Utils.nativeTokenRawToDecimal(root.swapFormData.selectedNetworkChainId, root.swapOutputData.approvalTxFeesWei)
                root.swapOutputData.approvalTxFeesFiat = root.currencyStore.getFiatValue(txApprovalFeesNative, d.nativeTokenKey)

                const totalMaxFeesInGasUnit = Math.ceil(bestPath.gasFees.maxFeePerGasM * bestPath.gasAmount)
                root.swapOutputData.maxFeesToReserveRaw = Utils.nativeTokenGasToRaw(root.swapFormData.selectedNetworkChainId, totalMaxFeesInGasUnit).toString()

                root.swapOutputData.approvalNeeded = !!bestPath ? bestPath.approvalRequired: false
                root.swapOutputData.approvalGasFees = !!bestPath ? bestPath.approvalGasFees.toString() : ""
                root.swapOutputData.approvalAmountRequired = !!bestPath ? bestPath.approvalAmountRequired: ""
                root.swapOutputData.approvalContractAddress = !!bestPath ? bestPath.approvalContractAddress: ""
                root.swapOutputData.estimatedTime = !!bestPath ? bestPath.estimatedTime: Constants.TransactionEstimatedTime.Unknown
                root.swapOutputData.estimatedTimeSeconds = !!bestPath && !!bestPath.estimatedTimeSeconds ? bestPath.estimatedTimeSeconds : 0
                root.swapOutputData.txProviderName = !!bestPath ? bestPath.bridgeName: ""
                root.swapOutputData.txProviderTool = !!bestPath ? bestPath.tool: ""
                // TODO: should approval fees be included in maxFeesToReserveRaw?
            } else {
                root.swapOutputData.hasError = true
            }
            root.swapOutputData.hasError = root.swapOutputData.hasError || root.swapOutputData.errCode !== ""
        }

        function onTransactionSent(uuid, chainId, approvalTx, txHash, error) {
            if (root.swapTxPending && uuid === d.sentUuid) {
                d.sentUuid = ""
                if (error === Constants.walletSection.routeNeedsReview)
                    root.routeReviewRequired()
                else if (error !== Constants.walletSection.authenticationCanceled)
                    root.swapTxFinished()
                return
            }
            if (uuid === d.uuid && error === Constants.walletSection.routeNeedsReview) {
                root.approvalPending = false
                root.routeReviewRequired()
                return
            }
            if(root.swapOutputData.approvalNeeded && !root.approvalSuccessful) {
                if (uuid !== d.uuid || !!error) {
                    root.approvalPending = false
                    root.approvalSuccessful = false
                    return
                }
                root.approvalPending = true
                d.txHash = txHash
            }
        }

        function onTransactionSendingComplete(txHash, status) {
            if(d.txHash === txHash && root.swapOutputData.approvalNeeded && root.approvalPending) {
                root.approvalPending = false
                root.approvalSuccessful = status == "Success" // TODO: make a all tx statuses Constants (success, pending, failed)
                d.txHash = ""

                root.swapStore.reevaluateSwap(d.uuid, root.swapOutputData.txProviderName,
                                              root.swapFormData.selectedNetworkChainId, true)
            }
        }
    }

    function reset() {
        d.uuid = ""
        root.swapFormData.resetFormData()
        root.swapOutputData.reset()
        root.validSwapProposalReceived = false
        root.swapProposalLoading = false
        root.approvalPending = false
        root.approvalSuccessful = false
        d.sentUuid = ""
        d.txHash = ""
    }

    /** Holds `chainId`'s token groups for one side, the wallet's groups loaded
        first; -1 releases the side. **/
    function holdChainTokenGroups(chainId, isToSide) {
        // read by the side's holder when it acquires the chain
        if (chainId > 0)
            d.mandatoryKeys = ModelUtils.joinModelEntries(root.walletAssetsStore.groupedAccountAssetsModel, "key", "$$")
        if (isToSide)
            d.toCatalogChainId = chainId
        else
            d.fromCatalogChainId = chainId
    }

    function invalidateSuggestedRoute() {
        d.uuid = ""
        root.validSwapProposalReceived = false
        root.approvalPending = false
        root.approvalSuccessful = false
        root.swapOutputData.resetPathInfoAndError()
    }

    function fetchSuggestedRoutes(cryptoValueInRaw) {
        root.swapFormData.toTokenAmount = ""
        if (root.swapFormData.isFormFilledCorrectly() && !!cryptoValueInRaw) {
            // Identify new swap with a different uuid
            d.uuid = Utils.uuid()

            root.swapProposalLoading = true

            let accountAddress = root.swapFormData.selectedAccountAddress
            const toAccountAddress = root.swapFormData.toAccountAddress || accountAddress
            const fromChainId = root.swapFormData.selectedNetworkChainId
            const toChainId = root.swapFormData.toNetworkChainId
            // same chain => Swap, different chain => Bridge (the router gates LI.FI on send type)
            const sendType = fromChainId === toChainId ? Constants.SendType.Swap
                                                       : Constants.SendType.Bridge

            root.swapStore.fetchSuggestedRoutes(d.uuid, accountAddress, toAccountAddress,
                                                cryptoValueInRaw, "0", root.swapFormData.fromGroupKey, root.swapFormData.toGroupKey,
                                                fromChainId, toChainId,
                                                sendType, root.swapFormData.selectedSlippage,
                                                root.swapFormData.selectedRouteOrder)
        } else {
            root.swapProposalLoading = false
            root.swapOutputData.reset()
        }
    }

    function sendApproveTx() {
        d.txHash = ""
        root.approvalPending = true
        root.swapStore.authenticateAndTransfer(d.uuid)
    }

    function sendSwapTx() {
        d.sentUuid = d.uuid
        root.swapStore.authenticateAndTransfer(d.uuid)
    }

    function resetData() {
        root.swapStore.resetData()
    }
}
