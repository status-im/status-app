import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

import QtModelsToolkit

import utils

import StatusQ
import StatusQ.Controls
import StatusQ.Components
import StatusQ.Core
import StatusQ.Core.Backpressure
import StatusQ.Core.Theme
import StatusQ.Core.Utils as SQUtils
import StatusQ.Popups.Dialog

import shared.popups.send.controls
import shared.controls
import shared.panels

import AppLayouts.Wallet
import AppLayouts.Wallet.controls
import AppLayouts.Wallet.panels
import AppLayouts.Wallet.popups.buy
import AppLayouts.Wallet.adaptors

StatusDialog {
    id: root

    required property SwapInputParamsForm swapInputParamsForm
    required property SwapModalAdaptor swapAdaptor

    /** input property to indicate if buy action is enabled **/
    property bool buyEnabled
    /** input property to indicate if the user can select the route (best return / fastest / cheapest), Li.Fi supports this **/
    required property bool routeOrderEnabled

    /** ms after which a pending approval counts as slow **/
    property int approvalSlowInterval: 60 * 1000

    /** recipient source models for the "Send to" (receive) account selector **/
    property var savedAddressesModel
    property var recentRecipientsModel
    /** resolve an ENS name typed into the receive-side recipient input **/
    property var fnResolveENS: function(ensName, uuid) {}
    property bool addressRevealNeedsPassword: false
    signal ensNameResolved(string resolvedPubKey, string resolvedAddress, string uuid)

    objectName: "swapModal"

    Component.onDestruction: {
        const store = root.swapAdaptor.walletAssetsStore.walletTokensStore
        const ids = [d.payTokenSelector, d.receiveTokenSelector]
        .filter(sel => !!sel).map(sel => sel.id)

        d.payTokenSelector = null
        d.receiveTokenSelector = null

        ids.forEach(id => store.releaseTokenSelectorModel(id))
    }

    implicitWidth: 556
    fullScreenSheet: true
    padding: Theme.smallPadding
    topPadding: Theme.bigPadding + (bottomSheet ? (parent?.SafeArea.margins.top ?? 0) : 0)
    bottomPadding: Theme.bigPadding + (bottomSheet ? (parent?.SafeArea.margins.bottom ?? 0) : 0)
    backgroundColor: Theme.palette.baseColor3
    footer: null

    QtObject {
        id: d

        readonly property int panelMargin: 2 // so the card's shape stroke isn't clipped

        // closePolicy only covers Key_Escape (verified on Qt 6.11), so Android's Back would
        // otherwise bubble to AppMain.tryGoBack(), which knows nothing about open popups, and
        // minimise the app.
        function handleBackKey(event) {
            if (event.key !== Qt.Key_Back)
                return
            event.accepted = true
            root.closeHandler()
        }

        property var payTokenSelector: null
        property var receiveTokenSelector: null

        // the receive picker lists the receive chain's shared model
        readonly property int receiveCatalogChainId: !!d.receiveTokenSelector ? root.swapAdaptor.toCatalogChainId : -1
        onReceiveCatalogChainIdChanged: {
            if (!!d.receiveTokenSelector)
                root.swapAdaptor.walletAssetsStore.walletTokensStore.setTokenSelectorCatalogChain(
                    d.receiveTokenSelector.id, d.receiveCatalogChainId)
        }

        function createPickers() {
            const store = root.swapAdaptor.walletAssetsStore.walletTokensStore
            if (!d.payTokenSelector) {
                // The pay side lists what the account holds, the receive side the
                // destination chain's catalog. The pickers are created without an
                // account (the handler fills the form after the open); each panel
                // scopes its picker to its account and reads nothing off it before.
                d.payTokenSelector = store.createTokenSelectorModel(0)
                d.receiveTokenSelector = store.createTokenSelectorModel(3)
            }
            payPanel.reset()
            receivePanel.reset()
        }

        function snugTextWidth(text) {
            return text.truncated ? Number.POSITIVE_INFINITY : Math.ceil(text.contentWidth) + 2
        }

        readonly property real invertButtonRoom: invertQuoteButton.visible ? invertQuoteButton.width + quoteRow.spacing : 0

        property var debounceFetchSuggestedRoutes: Backpressure.debounce(root, 1000, function() {
            root.swapAdaptor.fetchSuggestedRoutes(payPanel.rawValue)
        })

        function fetchSuggestedRoutes() {
            root.swapAdaptor.invalidateSuggestedRoute()
            if (root.swapInputParamsForm.isFormFilledCorrectly()) {
                root.swapAdaptor.swapProposalLoading = true
                debounceFetchSuggestedRoutes()
            } else {
                root.swapAdaptor.swapProposalLoading = false
            }
        }

        function tapLandedOn(item, point) {
            const local = contentScrollView.mapToItem(item, point.x, point.y)
            return local.x >= 0 && local.y >= 0 && local.x < item.width && local.y < item.height
        }

        function dismissKeyboard() {
            if (!Qt.inputMethod.visible)
                return
            contentScrollView.forceActiveFocus()
            Qt.inputMethod.hide()
        }

        property var activeChildPopup: null

        readonly property bool isError: root.swapAdaptor.errorMessage !== ""

        readonly property BuyCryptoParamsForm buyFormData: BuyCryptoParamsForm {
            selectedWalletAddress: root.swapInputParamsForm.selectedAccountAddress
            selectedNetworkChainId: root.swapInputParamsForm.selectedNetworkChainId
            selectedTokenGroupKey: root.swapInputParamsForm.fromGroupKey
        }

        readonly property WalletAccountsSelectorAdaptor accountsSelectorAdaptor : WalletAccountsSelectorAdaptor {
            accounts: root.swapAdaptor.accountsModel
            assetsModel: root.swapAdaptor.walletAssetsStore.baseGroupedAccountAssetModel
            tokenGroupsModel: root.swapAdaptor.walletAssetsStore.walletTokensStore.tokenGroupsModel
            filteredFlatNetworksModel: root.swapAdaptor.networksStore.activeNetworks

            selectedGroupKey: root.swapInputParamsForm.fromGroupKey
            selectedNetworkChainId: root.swapInputParamsForm.selectedNetworkChainId

            fnFormatCurrencyAmountFromBigInt: function(balance, symbol, decimals, options = null) {
                return root.swapAdaptor.currencyStore.formatCurrencyAmountFromBigInt(balance, symbol, decimals, options)
            }
        }

        readonly property var selectedAccount: selectedAccountEntry.item
        readonly property var toAccount: toAccountEntry.available ? toAccountEntry.item
                                                                  : toSavedAddressEntry.available ? toSavedAddressEntry.item
                                                                                                  : null

        readonly property string nativeTokenSymbol: Utils.getNativeTokenSymbol(root.swapInputParamsForm.selectedNetworkChainId)

        readonly property string pendingApprovalTxHash: root.swapAdaptor.pendingApprovalTxHash
        property bool approvalSlow: false
        onPendingApprovalTxHashChanged: {
            d.approvalSlow = false
            if (!!d.pendingApprovalTxHash)
                approvalSlowTimer.restart()
            else
                approvalSlowTimer.stop()
        }

        readonly property int effectiveToChainId: root.swapInputParamsForm.toNetworkChainId !== -1
                                                  ? root.swapInputParamsForm.toNetworkChainId
                                                  : root.swapInputParamsForm.selectedNetworkChainId

        readonly property bool isSameChainSwap: root.swapInputParamsForm.selectedNetworkChainId === root.swapInputParamsForm.toNetworkChainId
        readonly property bool isBridge: root.swapInputParamsForm.toNetworkChainId !== -1 && !isSameChainSwap

        readonly property string modalTitle: {
            const fromKey = root.swapInputParamsForm.fromGroupKey
            const toKey = root.swapInputParamsForm.toGroupKey
            if (!fromKey || !toKey)
                return qsTr("Swap + Bridge")
            if (!d.isBridge)
                return qsTr("Swap")
            return fromKey === toKey ? qsTr("Bridge") : qsTr("Swap + Bridge")
        }

        readonly property string routeOrderName: {
            switch (root.swapInputParamsForm.selectedRouteOrder) {
            case Constants.swap.routeOrderFastest: return qsTr("Fastest")
            case Constants.swap.routeOrderLowestFee: return qsTr("Lowest fee")
            default: return qsTr("Best return")
            }
        }

        readonly property bool swapViaRelay: root.swapAdaptor.swapOutputData.txProviderName === Constants.swap.relayProcessorName
        readonly property var serviceProvider: Utils.getSwapProviderDetails(root.swapAdaptor.swapOutputData.txProviderName)
                                               ?? Utils.getSwapProviderDetails(Constants.swap.paraswapProcessorName)
        readonly property string serviceProviderName: d.serviceProvider.name
        readonly property string serviceProviderUrl: d.serviceProvider.url
        readonly property string serviceProviderHostname: d.serviceProvider.hostname
        readonly property string serviceProviderIconName: d.serviceProvider.icon

        function rebuildGroupsForChain(chainId, isToSide = false) {
            if (chainId <= 0) {
                return
            }

            // Skip the redundant harvest + async fetch when this side's chain hasn't
            // changed (Component.onCompleted + the chain-changed handler both fire for
            // the same chain on open). Tracked per side; reset on close.
            if (chainId === (isToSide ? root.swapAdaptor.toCatalogChainId : root.swapAdaptor.fromCatalogChainId))
                return

            const walletTokensStore = root.swapAdaptor.walletAssetsStore.walletTokensStore
            const chainAvailableForSwap = walletTokensStore.isChainSupportedForSwap(chainId)
            if (!chainAvailableForSwap) {
                console.warn("swap not supported for chain", chainId)
                const networkName = Utils.getNetworkName(chainId)
                Global.openInfoPopup(qsTr("Info"), qsTr("Swaps on %1 are coming soon.").arg(networkName))

                const isSideChain = chainId === (isToSide ? root.swapInputParamsForm.toNetworkChainId
                                                          : root.swapInputParamsForm.selectedNetworkChainId)
                if (isSideChain)
                    Qt.callLater(() => {
                                     if (isToSide) {
                                         root.swapInputParamsForm.toNetworkChainId = root.swapInputParamsForm.selectedNetworkChainId
                                         return
                                     }
                                     root.swapInputParamsForm.selectedNetworkChainId = Utils.isChainIDTestnet(chainId)
                                         ? Constants.chains.sepoliaChainId
                                         : Constants.chains.mainnetChainId
                                 })
                return
            }

            root.swapAdaptor.holdChainTokenGroups(chainId, isToSide)
        }
    }

    Timer {
        id: approvalSlowTimer
        objectName: "approvalSlowTimer"
        interval: root.approvalSlowInterval
        onTriggered: d.approvalSlow = true
    }

    ModelEntry {
        id: selectedAccountEntry
        sourceModel: d.accountsSelectorAdaptor.processedWalletAccounts
        key: "address"
        value: root.swapInputParamsForm.selectedAccountAddress
    }

    ModelEntry {
        id: toAccountEntry
        sourceModel: d.accountsSelectorAdaptor.processedWalletAccounts
        key: "address"
        value: root.swapInputParamsForm.toAccountAddress || root.swapInputParamsForm.selectedAccountAddress
    }

    ModelEntry {
        id: toSavedAddressEntry
        sourceModel: root.savedAddressesModel
        key: "address"
        value: root.swapInputParamsForm.toAccountAddress
    }

    ModelEntry {
        id: fromNetworkEntry
        sourceModel: root.swapAdaptor.networksStore.activeNetworks
        key: "chainId"
        value: root.swapInputParamsForm.selectedNetworkChainId
    }

    ModelEntry {
        id: toNetworkEntry
        sourceModel: root.swapAdaptor.networksStore.activeNetworks
        key: "chainId"
        value: d.effectiveToChainId
    }

    Connections {
        target: Global
        function onLinkOpenedExternally(link, inStatus) {
            // closing would forget the pending approval
            if (!inStatus && !!d.pendingApprovalTxHash)
                return
            if (!!d.activeChildPopup)
                d.activeChildPopup.close()
            root.close()
        }
    }

    Connections {
        target: root.swapAdaptor
        function onRouteReviewRequired() {
            d.fetchSuggestedRoutes()
        }
        // kept open until then, so a refused build can fetch the route again
        function onSwapTxFinished() {
            root.close()
        }
        // or the amount gets the focus back later, and the keyboard reopens on mobile
        function onTxPendingChanged() {
            if (root.swapAdaptor.txPending)
                contentLayout.forceActiveFocus()
        }
    }

    Connections {
        target: root.swapInputParamsForm
        function onFormValuesChanged() {
            d.fetchSuggestedRoutes()
        }


        function onFromGroupKeyChanged() {
            payPanel.groupKey = root.swapInputParamsForm.fromGroupKey
        }

        function onToGroupKeyChanged() {
            receivePanel.groupKey = root.swapInputParamsForm.toGroupKey
        }
    }

    // needed as the first time the value not loaded correctly without this Binding
    Binding {
        target: root.swapAdaptor
        property: "amountEnteredGreaterThanBalance"
        value: payPanel.amountEnteredGreaterThanBalance
    }

    Component.onCompleted: {
        d.rebuildGroupsForChain(payPanel.listCatalogChainId)
        d.rebuildGroupsForChain(receivePanel.listCatalogChainId, true)
    }

    onOpened: {
        // Defer the terminal picker model creation + seed off the open critical
        pickerInitTimer.start()
        payPanel.forceActiveFocus()
    }

    Timer {
        id: pickerInitTimer
        interval: 0
        onTriggered: d.createPickers()
    }
    onClosed: {
        root.swapAdaptor.holdChainTokenGroups(-1, false)
        root.swapAdaptor.holdChainTokenGroups(-1, true)
        root.swapAdaptor.resetData()
    }

    Component {
        id: fromAccountPopupComponent
        SwapFromAccountPopup {
            model: d.accountsSelectorAdaptor.processedWalletAccounts
            selectedAddress: root.swapInputParamsForm.selectedAccountAddress
            onAccountSelected: function(address) {
                root.swapInputParamsForm.selectedAccountAddress = address
            }
            onClosed: payPanel.forceActiveFocus()
        }
    }

    Component {
        id: toAccountPopupComponent
        SwapToAccountPopup {
            id: toAccountPopup
            savedAddressesModel: root.savedAddressesModel
            accountsModel: root.swapAdaptor.accountsModel
            recentRecipientsModel: root.recentRecipientsModel
            fnResolveENS: root.fnResolveENS
            addressRevealNeedsPassword: root.addressRevealNeedsPassword
            onRecipientSelected: function(address) {
                root.swapInputParamsForm.toAccountAddress = address
            }
            onClosed: payPanel.forceActiveFocus()

            readonly property Connections resolvedEnsConnection: Connections {
                target: root
                function onEnsNameResolved(resolvedPubKey, resolvedAddress, uuid) {
                    toAccountPopup.ensNameResolved(resolvedPubKey, resolvedAddress, uuid)
                }
            }
        }
    }

    StatusScrollView {
        id: contentScrollView

        objectName: "swapModalScrollView"

        anchors.fill: parent
        contentWidth: availableWidth
        topPadding: 0
        bottomPadding: 0

        focus: true

        TapHandler {
            enabled: Qt.inputMethod.visible
            onTapped: (eventPoint) => {
                if (d.tapLandedOn(payPanel.amountInputItem, eventPoint.position))
                    return
                d.dismissKeyboard()
            }
        }

        Connections {
            target: contentScrollView.flickable
            function onMovementStarted() { d.dismissKeyboard() }
        }
        Keys.onPressed: event => d.handleBackKey(event)

        ColumnLayout {
            id: contentLayout

            anchors.left: parent.left
            anchors.right: parent.right
            spacing: Theme.padding
            clip: true

            RowLayout {
                Layout.fillWidth: true
                spacing: Theme.padding

                HeaderTitleText {
                    Layout.fillWidth: true
                    Layout.alignment: Qt.AlignLeft | Qt.AlignVCenter
                    text: d.modalTitle
                }

                StatusFlatRoundButton {
                    objectName: "closeButton"
                    Layout.alignment: Qt.AlignVCenter
                    Layout.preferredWidth: 32
                    Layout.preferredHeight: 32
                    icon.name: "close"
                    icon.color: Theme.palette.directColor1
                    icon.width: 24
                    icon.height: 24
                    type: StatusFlatRoundButton.Type.Secondary
                    onClicked: root.closeHandler()
                }
            }

            Item {
                Layout.fillWidth: true
                Layout.margins: d.panelMargin
                Layout.preferredHeight: payPanel.height + receivePanel.height + Theme.halfPadding
                // an edit would forget the pending transaction
                enabled: !root.swapAdaptor.txPending

                SwapInputPanel {
                    id: payPanel
                    objectName: "payPanel"

                    anchors {
                        left: parent.left
                        right: parent.right
                        top: parent.top
                    }

                    currencyStore: root.swapAdaptor.currencyStore
                    flatNetworksModel: root.swapAdaptor.networksStore.activeNetworks
                    // null until the deferred createPickers runs post-open
                    tokenSelectorModel: d.payTokenSelector ? d.payTokenSelector.model : null
                    ownedTokensOnly: true

                    groupKey: root.swapInputParamsForm.fromGroupKey
                    defaultGroupKey: root.swapInputParamsForm.defaultFromGroupKey
                    oppositeSideGroupKey: root.swapInputParamsForm.toGroupKey
                    tokenAmount: root.swapInputParamsForm.fromTokenAmount

                    cryptoFeesToReserve: root.swapAdaptor.swapOutputData.maxFeesToReserveRaw
                    balanceInsufficientError: root.swapAdaptor.isBalanceInsufficientForSwap

                    selectedNetworkChainId: root.swapInputParamsForm.selectedNetworkChainId
                    onNetworkSelected: function(chainId) {
                        root.swapInputParamsForm.selectedNetworkChainId = chainId
                        payPanel.forceActiveFocus()
                    }

                    onListCatalogChainIdChanged: d.rebuildGroupsForChain(listCatalogChainId)
                    catalogChainId: root.swapAdaptor.fromCatalogChainId

                    selectedAccountAddress: root.swapInputParamsForm.selectedAccountAddress
                    nonInteractiveGroupKey: receivePanel.selectedHoldingId
                    nonInteractiveChainId: d.effectiveToChainId

                    accountName: !!d.selectedAccount ? d.selectedAccount.name : ""
                    accountEmoji: !!d.selectedAccount ? d.selectedAccount.emoji : ""
                    accountColorId: !!d.selectedAccount ? d.selectedAccount.colorId : ""
                    onAccountPillClicked: fromAccountPopupComponent.createObject(root).open()

                    swapSide: SwapInputPanel.SwapSide.Pay
                    swapExchangeButtonWidth: swapExchangeButton.width

                    tokenSelectorLoading: root.swapAdaptor.fromChainTokenGroupsLoading
                    bottomTextLoading: root.swapAdaptor.swapProposalLoading

                    onSelectedHoldingIdChanged: root.swapInputParamsForm.fromGroupKey = selectedHoldingId

                    onRawValueChanged: {
                        if(root.swapInputParamsForm.fromGroupKey === selectedHoldingId) {
                            const zero = SQUtils.AmountsArithmetic.fromString("0")
                            const bigIntRawValue = SQUtils.AmountsArithmetic.fromString(rawValue)
                            const amount = !tokenAmount && SQUtils.AmountsArithmetic.cmp(bigIntRawValue, zero) === 0 ? "" :
                                                                                                                       SQUtils.AmountsArithmetic.div(bigIntRawValue,
                                                                                                                                                     SQUtils.AmountsArithmetic.fromNumber(1, rawValueMultiplierIndex)).toString()
                            root.swapInputParamsForm.fromTokenAmount = amount
                        }
                    }

                    onFiatModeChanged: receivePanel.setFiatMode(fiatMode)
                }

                SwapInputPanel {
                    id: receivePanel
                    objectName: "receivePanel"

                    anchors {
                        left: parent.left
                        right: parent.right
                        bottom: parent.bottom
                    }

                    currencyStore: root.swapAdaptor.currencyStore
                    flatNetworksModel: root.swapAdaptor.networksStore.activeNetworks
                    tokenSelectorModel: d.receiveTokenSelector ? d.receiveTokenSelector.model : null

                    groupKey: root.swapInputParamsForm.toGroupKey
                    defaultGroupKey: root.swapInputParamsForm.defaultToGroupKey
                    oppositeSideGroupKey: root.swapInputParamsForm.fromGroupKey
                    tokenAmount: root.swapAdaptor.validSwapProposalReceived && root.swapAdaptor.toToken ? root.swapAdaptor.swapOutputData.toTokenAmount: root.swapInputParamsForm.toTokenAmount

                    selectedNetworkChainId: d.effectiveToChainId
                    onNetworkSelected: function(chainId) {
                        root.swapInputParamsForm.toNetworkChainId = chainId
                        payPanel.forceActiveFocus()
                    }

                    catalogChainId: root.swapAdaptor.toCatalogChainId
                    onListCatalogChainIdChanged: d.rebuildGroupsForChain(listCatalogChainId, true)

                    selectedAccountAddress: root.swapInputParamsForm.toAccountAddress || root.swapInputParamsForm.selectedAccountAddress
                    accountBalanceVisible: toAccountEntry.available
                    nonInteractiveGroupKey: payPanel.selectedHoldingId
                    nonInteractiveChainId: root.swapInputParamsForm.selectedNetworkChainId

                    // saved addresses carry no emoji role, hence the extra fallbacks
                    accountName: !!d.toAccount ? d.toAccount.name ?? "" : ""
                    accountEmoji: !!d.toAccount ? d.toAccount.emoji ?? "" : ""
                    accountColorId: !!d.toAccount ? d.toAccount.colorId ?? "" : ""
                    onAccountPillClicked: toAccountPopupComponent.createObject(root).open()

                    swapSide: SwapInputPanel.SwapSide.Receive
                    swapExchangeButtonWidth: swapExchangeButton.width

                    tokenSelectorLoading: root.swapAdaptor.toChainTokenGroupsLoading
                    mainInputLoading: root.swapAdaptor.swapProposalLoading
                    bottomTextLoading: root.swapAdaptor.swapProposalLoading

                    onSelectedHoldingIdChanged: root.swapInputParamsForm.toGroupKey = selectedHoldingId

                    /* TODO: keep this input as disabled until the work for adding a param to handle to
                    and from tokens inputed is supported by backend under
                    https://github.com/status-im/status-app/issues/15095 */
                    interactive: false
                    fiatInputInteractive: false // read-only
                }

                SwapExchangeButton {
                    id: swapExchangeButton
                    objectName: "swapExchangeButton"
                    anchors.centerIn: parent
                    enabled: !!root.swapInputParamsForm.fromGroupKey || !!root.swapInputParamsForm.toGroupKey
                    onClicked: {
                        const tempPayToken = root.swapInputParamsForm.fromGroupKey
                        const tempFromChain = root.swapInputParamsForm.selectedNetworkChainId
                        root.swapInputParamsForm.selectedNetworkChainId = d.effectiveToChainId
                        root.swapInputParamsForm.toNetworkChainId = tempFromChain
                        // accounts deliberately stay put — the exchange swaps only chains and tokens
                        root.swapInputParamsForm.fromGroupKey = root.swapInputParamsForm.toGroupKey
                        root.swapInputParamsForm.toGroupKey = tempPayToken
                        root.swapInputParamsForm.toTokenAmount = ""
                        d.rebuildGroupsForChain(payPanel.listCatalogChainId)
                        d.rebuildGroupsForChain(receivePanel.listCatalogChainId, true)
                        payPanel.forceActiveFocus()
                    }
                }
            }

            ErrorTag {
                objectName: "errorTag"
                visible: d.isError
                Layout.maximumWidth: parent.width
                Layout.alignment: Qt.AlignHCenter
                Layout.topMargin: Theme.smallPadding
                text: root.swapAdaptor.errorMessage
                buttonText: root.swapAdaptor.isTokenBalanceInsufficient ? qsTr("Add assets") : qsTr("Add %1").arg(d.nativeTokenSymbol)
                buttonVisible: visible && (root.swapAdaptor.isTokenBalanceInsufficient || root.swapAdaptor.isEthBalanceInsufficient) && root.buyEnabled
                onButtonClicked: {
                    // value dont update correctly if not done from here
                    d.buyFormData.selectedWalletAddress = root.swapInputParamsForm.selectedAccountAddress
                    d.buyFormData.selectedNetworkChainId = root.swapInputParamsForm.selectedNetworkChainId
                    d.buyFormData.selectedTokenGroupKey = root.swapAdaptor.isTokenBalanceInsufficient ?
                                root.swapInputParamsForm.fromGroupKey :
                                Utils.getNativeTokenGroupKey(root.swapInputParamsForm.selectedNetworkChainId)
                    Global.openBuyCryptoModalRequested(d.buyFormData)
                }
            }

            StatusWarningBox {
                objectName: "slowApprovalWarning"
                visible: d.approvalSlow
                Layout.fillWidth: true
                Layout.leftMargin: d.panelMargin
                Layout.rightMargin: d.panelMargin
                padding: Theme.halfPadding
                icon: "warning"
                iconColor: Theme.palette.warningColor1
                iconAlignment: Qt.AlignVCenter
                borderColor: StatusColors.transparent
                textSize: Theme.additionalTextSize
                text: qsTr("Higher network fees or an earlier pending transaction may be delaying approval. You can wait here or return once it's confirmed in History")
            }

            Control {
                id: swapFooter
                objectName: "swapFooter"

                Layout.fillWidth: true
                // align with the panels' edges
                Layout.leftMargin: d.panelMargin
                Layout.rightMargin: d.panelMargin
                padding: 0
                background: null

                readonly property bool hasProposal: root.swapAdaptor.validSwapProposalReceived
                readonly property bool loading: root.swapAdaptor.swapProposalLoading

                readonly property int refreshSeconds: Math.max(1, Math.round(root.swapInputParamsForm.autoRefreshTime / 1000))
                property int secondsLeft: refreshSeconds
                // The router re-emits suggestedRoutesReady for a uuid it has already answered, which
                // would otherwise restart the window on a quote that hasn't changed.
                property string countdownUuid: ""
                onCountdownUuidChanged: secondsLeft = refreshSeconds

                property bool quoteInverted: false
                readonly property string fromSym: !!root.swapAdaptor.fromToken ? (root.swapAdaptor.fromToken.symbol ?? "") : ""
                readonly property string toSym: !!root.swapAdaptor.toToken ? (root.swapAdaptor.toToken.symbol ?? "") : ""
                readonly property double fromAmt: parseFloat(root.swapInputParamsForm.fromTokenAmount) || 0
                readonly property double toAmt: parseFloat(root.swapAdaptor.swapOutputData.toTokenAmount) || 0
                readonly property double fromPrice: !!root.swapAdaptor.fromToken && !!root.swapAdaptor.fromToken.marketDetails
                                                    && !!root.swapAdaptor.fromToken.marketDetails.currencyPrice
                                                    ? (root.swapAdaptor.fromToken.marketDetails.currencyPrice.amount ?? 0) : 0
                readonly property double toPrice: !!root.swapAdaptor.toToken && !!root.swapAdaptor.toToken.marketDetails
                                                  && !!root.swapAdaptor.toToken.marketDetails.currencyPrice
                                                  ? (root.swapAdaptor.toToken.marketDetails.currencyPrice.amount ?? 0) : 0

                function formatQuote(rate) {
                    const cs = root.swapAdaptor.currencyStore
                    const baseSym = quoteInverted ? toSym : fromSym
                    const quoteSym = quoteInverted ? fromSym : toSym
                    return "1 %1 ≈ %2".arg(baseSym).arg(cs.formatCurrencyAmount(rate, quoteSym))
                }
                readonly property string routeQuoteText: !fromAmt || !toAmt || !fromSym || !toSym
                                                         ? "" : formatQuote(quoteInverted ? fromAmt / toAmt : toAmt / fromAmt)
                // no market rate for the same token on both sides (e.g. bridging ETH to ETH): it is 1:1 by definition
                readonly property bool sameToken: root.swapInputParamsForm.fromGroupKey === root.swapInputParamsForm.toGroupKey
                readonly property string marketQuoteText: sameToken || !(fromPrice > 0) || !(toPrice > 0) || !fromSym || !toSym
                                                          ? "" : formatQuote(quoteInverted ? toPrice / fromPrice : fromPrice / toPrice)
                // the route's own rate once it is in; otherwise the market rate, which needs no
                // route at all, so the row never shows a stale route rate nor stays empty
                readonly property string quoteText: hasProposal && !loading ? (routeQuoteText || marketQuoteText)
                                                                            : marketQuoteText
                // a rate is expected once both tokens are chosen (a same-token bridge is 1:1, nothing to show)
                readonly property bool bothTokensChosen: !!root.swapInputParamsForm.fromGroupKey
                                                         && !!root.swapInputParamsForm.toGroupKey && !sameToken
                // a rate is only on its way while a route request is in flight; without an amount
                // nothing is requested, so a token with no market price would otherwise load forever
                readonly property bool ratePending: !quoteText && bothTokensChosen && loading
                // nothing in flight and neither the route nor the market gave a rate
                readonly property bool rateUnavailable: !quoteText && bothTokensChosen && !loading
                // never visible, the text is transparent while loading
                readonly property string ratePlaceholder: "1 XXX ≈ 0.0000 XXXX"

                function refresh() {
                    secondsLeft = refreshSeconds
                    d.fetchSuggestedRoutes()
                }

                Timer {
                    interval: 1000
                    repeat: true
                    running: swapFooter.hasProposal && !swapFooter.loading && root.visible
                             && !root.swapAdaptor.txPending
                    onTriggered: {
                        if (swapFooter.secondsLeft <= 1)
                            swapFooter.refresh()
                        else
                            swapFooter.secondsLeft--
                    }
                }

                Connections {
                    target: root.swapAdaptor
                    function onValidSwapProposalReceivedChanged() {
                        if (root.swapAdaptor.validSwapProposalReceived)
                            swapFooter.countdownUuid = root.swapAdaptor.uuid
                    }
                }

                contentItem: ColumnLayout {
                    spacing: Theme.padding

                    RowLayout {
                        id: quoteRow
                        objectName: "quoteRow"

                        Layout.fillWidth: true
                        Layout.minimumWidth: 0
                        spacing: Theme.halfPadding

                        Item {
                            objectName: "quoteCountdown"
                            Layout.preferredWidth: 28
                            Layout.preferredHeight: 28
                            visible: swapFooter.hasProposal && !swapFooter.loading

                            StatusCircularProgressBar {
                                anchors.fill: parent
                                size: 28
                                lineWidth: 2
                                animationDuration: 0
                                value: swapFooter.secondsLeft / swapFooter.refreshSeconds
                            }
                            StatusBaseText {
                                anchors.centerIn: parent
                                text: qsTr("%1s", "short for seconds").arg(swapFooter.secondsLeft)
                                font.pixelSize: 10
                                font.weight: Font.Medium
                                color: Theme.palette.primaryColor1
                            }
                        }

                        Item {
                            id: quoteArea
                            objectName: "quoteArea"
                            Layout.fillWidth: true
                            Layout.minimumWidth: 0
                            implicitWidth: swapQuoteText.implicitWidth + d.invertButtonRoom
                            implicitHeight: invertQuoteButton.height

                            StatusTextWithLoadingState {
                                id: swapQuoteText
                                objectName: "swapQuoteText"
                                anchors.verticalCenter: parent.verticalCenter
                                width: loading ? parent.width
                                               : Math.max(0, Math.min(Math.ceil(implicitWidth), parent.width - d.invertButtonRoom))
                                elide: Text.ElideRight
                                text: swapFooter.quoteText || (loading ? swapFooter.ratePlaceholder
                                                                : (swapFooter.rateUnavailable ? qsTr("Rate unavailable") : ""))
                                customColor: swapFooter.rateUnavailable ? Theme.palette.baseColor1 : Theme.palette.directColor1
                                font.weight: Font.Medium
                                font.pixelSize: Theme.additionalTextSize
                                loading: swapFooter.ratePending
                                maximumLoadingStateWidth: Math.round(width)
                            }

                            StatusFlatRoundButton {
                                id: invertQuoteButton
                                objectName: "invertQuoteButton"
                                anchors.left: swapQuoteText.right
                                anchors.leftMargin: quoteRow.spacing
                                anchors.verticalCenter: parent.verticalCenter
                                width: 28
                                height: 28
                                icon.name: "swap"
                                icon.width: 20
                                icon.height: 20
                                type: StatusFlatRoundButton.Type.Tertiary
                                visible: !!swapFooter.quoteText
                                onClicked: swapFooter.quoteInverted = !swapFooter.quoteInverted
                            }
                        }

                        StatusFlatButton {
                            id: slippageButton
                            objectName: "slippageButton"
                            icon.name: "filter"
                            size: StatusBaseButton.Size.Small
                            rightPadding: 0
                            horizontalPadding: 0
                            text: "%1%".arg(LocaleUtils.numberToLocaleString(root.swapInputParamsForm.selectedSlippage))
                            textColor: Theme.palette.directColor1
                            hoverColor: StatusColors.transparent
                            enabled: !root.swapAdaptor.txPending
                            onClicked: swapSlippagePopupComponent.createObject(root).open()
                        }
                    }

                    RowLayout {
                        objectName: "routeMetricsRow"
                        Layout.fillWidth: true
                        Layout.minimumWidth: 0
                        spacing: Theme.padding
                        // a route can come back with an error (e.g. insufficient funds): its
                        // fees and time mean nothing next to the error tag
                        visible: swapFooter.hasProposal && !root.swapAdaptor.swapOutputData.hasError

                        component MetricRow: Row {
                            spacing: Theme.halfPadding
                            Layout.minimumWidth: implicitWidth
                        }

                        RowLayout {
                            Layout.fillWidth: true
                            Layout.minimumWidth: 0
                            spacing: Theme.halfPadding

                            StatusIcon {
                                Layout.alignment: Qt.AlignVCenter
                                Layout.preferredWidth: 16
                                Layout.preferredHeight: 16
                                icon: "filter"
                                color: Theme.palette.directColor1
                                visible: root.routeOrderEnabled
                            }
                            StatusBaseText {
                                objectName: "routeOrderButton"
                                visible: root.routeOrderEnabled
                                Layout.alignment: Qt.AlignVCenter
                                text: d.routeOrderName
                                font.weight: Font.Medium
                                color: Theme.palette.directColor1

                                StatusToolTip {
                                    visible: routeOrderMouseArea.containsMouse
                                    text: qsTr("Choose route")
                                }

                                StatusMouseArea {
                                    id: routeOrderMouseArea
                                    objectName: "routeOrderMouseArea"
                                    anchors.fill: parent
                                    enabled: !root.swapAdaptor.txPending
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: swapRoutePopupComponent.createObject(root).open()
                                }
                            }
                            StatusBaseText {
                                id: routeProviderText
                                objectName: "routeProviderText"
                                Layout.alignment: Qt.AlignVCenter
                                Layout.fillWidth: true
                                Layout.minimumWidth: 0
                                Layout.maximumWidth: d.snugTextWidth(routeProviderText)
                                elide: Text.ElideRight
                                visible: d.swapViaRelay
                                text: !!root.swapAdaptor.swapOutputData.txProviderTool
                                      ? qsTr("%1 → %2").arg(d.serviceProviderName)
                                        .arg(root.swapAdaptor.swapOutputData.txProviderTool)
                                      : qsTr("%1").arg(d.serviceProviderName)
                                font.weight: Font.Medium
                                color: Theme.palette.directColor1

                                StatusToolTip {
                                    visible: routeProviderMouseArea.containsMouse
                                    text: !!root.swapAdaptor.swapOutputData.txProviderTool
                                          ? qsTr("By %1 via %2").arg(d.serviceProviderName)
                                            .arg(root.swapAdaptor.swapOutputData.txProviderTool)
                                          : qsTr("By %1").arg(d.serviceProviderName)
                                }

                                StatusMouseArea {
                                    id: routeProviderMouseArea
                                    objectName: "routeProviderMouseArea"
                                    anchors.fill: parent
                                    hoverEnabled: true
                                }

                            }
                            StatusFlatRoundButton {
                                objectName: "routeProviderInfoIcon"
                                Layout.alignment: Qt.AlignVCenter
                                Layout.preferredWidth: 20
                                Layout.preferredHeight: 20
                                visible: !d.swapViaRelay
                                radius: width/2
                                type: StatusFlatRoundButton.Type.Tertiary
                                icon.name: "info"
                                icon.width: 16
                                icon.height: 16
                                icon.color: Theme.palette.directColor1
                                tooltip.text: !!root.swapAdaptor.swapOutputData.txProviderTool
                                              ? qsTr("by %1 via %2").arg(d.serviceProviderName)
                                                .arg(root.swapAdaptor.swapOutputData.txProviderTool)
                                              : qsTr("by %1").arg(d.serviceProviderName)
                            }
                        }

                        Item { objectName: "routeMetricsSpacer"; Layout.fillWidth: !routeProviderText.truncated }

                        MetricRow {
                            StatusIcon {
                                anchors.verticalCenter: parent.verticalCenter
                                width: 16; height: 16
                                icon: "gas"
                                color: Theme.palette.directColor1
                            }
                            StatusBaseText {
                                objectName: "strategyFees"
                                text: root.swapAdaptor.currencyStore.formatCurrencyAmount(
                                          root.swapAdaptor.swapOutputData.txFeesInFiat, root.swapAdaptor.currencyStore.currentCurrency)
                                color: Theme.palette.directColor1
                            }
                        }

                        MetricRow {
                            StatusIcon {
                                anchors.verticalCenter: parent.verticalCenter
                                width: 16; height: 16
                                icon: "time"
                                color: Theme.palette.directColor1
                            }
                            StatusBaseText {
                                objectName: "strategyTime"
                                text: WalletUtils.formatEstimatedTimeInSeconds(root.swapAdaptor.swapOutputData.estimatedTimeSeconds)
                                color: Theme.palette.directColor1
                            }
                        }
                    }

                    RowLayout {
                        objectName: "amountSliderRow"
                        Layout.fillWidth: true
                        Layout.minimumWidth: 0
                        spacing: Theme.padding
                        visible: !!root.swapInputParamsForm.fromGroupKey // stays on errors: it is how the amount gets corrected

                        StatusSlider {
                            id: amountSlider
                            objectName: "amountSlider"
                            Layout.fillWidth: true
                            enabled: payPanel.maxCryptoBalance > 0 && !root.swapAdaptor.txPending
                            from: 0
                            to: payPanel.maxSafeCryptoValue
                            stepSize: payPanel.maxSafeCryptoValue > 0
                                      ? Math.pow(10, Math.floor(Math.log10(payPanel.maxSafeCryptoValue)) - 2)
                                      : 1
                            snapMode: Slider.SnapAlways
                            onMoved: payPanel.setAmount(value)

                            Binding {
                                target: amountSlider
                                property: "value"
                                value: Math.min(payPanel.value, amountSlider.to)
                                when: !amountSlider.pressed
                                restoreMode: Binding.RestoreBindingOrValue
                            }
                        }

                        StatusBaseText {
                            objectName: "amountPercent"
                            Layout.preferredWidth: 44
                            horizontalAlignment: Text.AlignRight
                            text: "%1%".arg(LocaleUtils.numberToLocaleString(
                                                payPanel.maxSafeCryptoValue > 0
                                                ? Math.round(amountSlider.value / payPanel.maxSafeCryptoValue * 100) : 0, 0))
                            font.weight: Font.Medium
                            color: Theme.palette.directColor1
                        }
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        Layout.minimumWidth: 0
                        spacing: Theme.bigPadding
                        visible: !!root.swapInputParamsForm.fromTokenAmount

                        StatusButton {
                            id: signButton
                            objectName: "signButton"
                            Layout.fillWidth: true
                            readonly property string fromTokenSymbol: !!root.swapAdaptor.fromToken ? root.swapAdaptor.fromToken.symbol ?? "" : ""
                            loadingWithText: root.swapAdaptor.txPending
                            icon.name: Utils.resolveAuthSignIcon(!!d.selectedAccount ? d.selectedAccount.keyUid : "",
                                                                 !!d.selectedAccount && d.selectedAccount.migratedToColdWallet,
                                                                 Constants.AuthSignPurpose.General)
                            text: {
                                if(root.swapAdaptor.validSwapProposalReceived) {
                                    if(root.swapAdaptor.swapOutputData.approvalNeeded) {
                                        if (root.swapAdaptor.approvalPending) {
                                            return qsTr("Approving %1").arg(fromTokenSymbol)
                                        } else if(!root.swapAdaptor.approvalSuccessful) {
                                            return qsTr("Approve %1").arg(fromTokenSymbol)
                                        }
                                    }
                                }
                                if (swapFooter.loading)
                                    return qsTr("Fetching quote...")
                                return qsTr("Confirm %1").arg(d.modalTitle)
                            }
                            tooltip.text: {
                                if(root.swapAdaptor.validSwapProposalReceived) {
                                    if(root.swapAdaptor.swapOutputData.approvalNeeded) {
                                        if (root.swapAdaptor.approvalPending) {
                                            return qsTr("Approving %1 spending cap to Swap").arg(fromTokenSymbol)
                                        } else if(!root.swapAdaptor.approvalSuccessful) {
                                            return qsTr("Approve %1 spending cap to Swap").arg(fromTokenSymbol)
                                        }
                                    }
                                }
                                return ""
                            }
                            disabledColor: Theme.palette.directColor8
                            interactive: root.swapAdaptor.validSwapProposalReceived &&
                                         !d.isError &&
                                         !root.swapAdaptor.txPending
                            onClicked: {
                                if (root.swapAdaptor.validSwapProposalReceived) {
                                    if (root.swapAdaptor.swapOutputData.approvalNeeded && !root.swapAdaptor.approvalSuccessful)
                                        Global.openPopup(swapApproveModalComponent)
                                    else
                                        Global.openPopup(swapSignModalComponent)
                                }
                            }
                        }

                        StatusButton {
                            objectName: "refreshQuoteButton"
                            Layout.preferredWidth: signButton.height
                            Layout.preferredHeight: signButton.height
                            icon.name: "refresh"
                            type: StatusBaseButton.Type.Normal
                            enabled: (swapFooter.hasProposal || root.swapAdaptor.swapOutputData.hasError)
                                     && !swapFooter.loading
                                     // an approval replaced elsewhere never completes
                                     && (!root.swapAdaptor.txPending || d.approvalSlow)
                            onClicked: swapFooter.refresh()
                        }
                    }
                }
            }
        }
    }

    Component {
        id: swapRoutePopupComponent
        SwapRoutePopup {
            destroyOnClose: true
            routeOrder: root.swapInputParamsForm.selectedRouteOrder
            onRouteOrderSelected: order => root.swapInputParamsForm.selectedRouteOrder = order
        }
    }

    Component {
        id: swapSlippagePopupComponent
        SwapSlippagePopup {
            destroyOnClose: true
            slippageValue: root.swapInputParamsForm.selectedSlippage
            onSlippageSelected: value => root.swapInputParamsForm.selectedSlippage = value
        }
    }

    Component {
        id: swapApproveModalComponent
        SwapApproveCapModal {
            destroyOnClose: true

            onOpened: d.activeChildPopup = this
            onClosed: {
                if (d.activeChildPopup === this)
                    d.activeChildPopup = null
            }

            formatBigNumber: (number, symbol, noSymbolOption) => root.swapAdaptor.currencyStore.formatBigNumber(number, symbol, noSymbolOption)

            keyUid: !!d.selectedAccount ? d.selectedAccount.keyUid : ""
            migratedToColdWallet: !!d.selectedAccount && d.selectedAccount.migratedToColdWallet
            feesLoading: root.swapAdaptor.swapProposalLoading

            fromTokenSymbol: root.swapAdaptor.fromToken.symbol
            fromTokenAmount: root.swapInputParamsForm.fromTokenAmount
            fromTokenContractAddress: {
                let details = Utils.getChainAndAddressFromTokenKey(payPanel.selectedHoldingTokenKey)
                return details.address
            }

            accountName: d.selectedAccount.name
            accountAddress: d.selectedAccount.address
            accountEmoji: d.selectedAccount.emoji
            accountColor: Utils.getColorForId(Theme.palette, d.selectedAccount.colorId)
            accountBalanceFormatted: d.selectedAccount.accountBalance.formattedBalance

            networkShortName: fromNetworkEntry.item.shortName
            networkName: fromNetworkEntry.item.chainName
            networkIconPath: Assets.svg(fromNetworkEntry.item.iconUrl)
            networkBlockExplorerUrl: fromNetworkEntry.item.blockExplorerURL
            networkChainId: fromNetworkEntry.item.chainId

            fiatFees: root.swapAdaptor.currencyStore.formatCurrencyAmount(root.swapAdaptor.swapOutputData.approvalTxFeesFiat, root.swapAdaptor.currencyStore.currentCurrency)

            cryptoFees: {
                const cryptoValue = Utils.nativeTokenRawToDecimal(root.swapInputParamsForm.selectedNetworkChainId, root.swapAdaptor.swapOutputData.approvalTxFeesWei).toString()
                return root.swapAdaptor.currencyStore.formatCurrencyAmount(cryptoValue, d.nativeTokenSymbol)
            }

            estimatedTime: root.swapAdaptor.swapOutputData.estimatedTime

            serviceProviderName: d.serviceProviderName
            serviceProviderURL: d.serviceProviderUrl // TODO https://github.com/status-im/status-app/issues/15329
            txProviderTool: root.swapAdaptor.swapOutputData.txProviderTool
            serviceProviderIcon: Assets.png("swap/%1".arg(d.serviceProviderIconName)) // FIXME svg
            serviceProviderContractAddress: root.swapAdaptor.swapOutputData.approvalContractAddress
            serviceProviderHostname: d.serviceProviderHostname

            onAccepted: {
                root.swapAdaptor.sendApproveTx()
            }
        }
    }

    Component {
        id: swapSignModalComponent
        SwapSignModal {
            destroyOnClose: true

            onOpened: d.activeChildPopup = this
            onClosed: {
                if (d.activeChildPopup === this)
                    d.activeChildPopup = null
            }

            title: root.swapAdaptor.swapOutputData.approvalNeeded && root.swapAdaptor.approvalSuccessful
                   ? d.modalTitle : qsTr("Sign %1").arg(d.modalTitle)
            signButtonText: root.swapAdaptor.swapOutputData.approvalNeeded && root.swapAdaptor.approvalSuccessful
                            ? d.modalTitle : qsTr("Sign")

            formatBigNumber: (number, symbol, noSymbolOption) => root.swapAdaptor.currencyStore.formatBigNumber(number, symbol, noSymbolOption)

            keyUid: !!d.selectedAccount ? d.selectedAccount.keyUid : ""
            migratedToColdWallet: !!d.selectedAccount && d.selectedAccount.migratedToColdWallet
            feesLoading: root.swapAdaptor.swapProposalLoading

            fromTokenSymbol: root.swapAdaptor.fromToken.symbol
            fromTokenAmount: root.swapInputParamsForm.fromTokenAmount
            fromTokenContractAddress: {
                let details = Utils.getChainAndAddressFromTokenKey(payPanel.selectedHoldingTokenKey)
                return details.address
            }

            toTokenSymbol: root.swapAdaptor.toToken.symbol
            toTokenAmount: root.swapAdaptor.swapOutputData.toTokenAmount
            toTokenContractAddress: {
                let details = Utils.getChainAndAddressFromTokenKey(receivePanel.selectedHoldingTokenKey)
                return details.address
            }

            accountName: d.selectedAccount.name
            accountAddress: d.selectedAccount.address
            accountEmoji: d.selectedAccount.emoji
            accountColor: Utils.getColorForId(Theme.palette, d.selectedAccount.colorId)

            // a pasted address resolves to no account/saved entry — show it elided
            toAccountName: !!d.toAccount && !!d.toAccount.name
                           ? d.toAccount.name
                           : SQUtils.Utils.elideAndFormatWalletAddress(toAccountAddress)
            toAccountAddress: root.swapInputParamsForm.toAccountAddress || root.swapInputParamsForm.selectedAccountAddress
            toAccountEmoji: !!d.toAccount ? d.toAccount.emoji ?? "" : ""
            toAccountColor: Utils.getColorForId(Theme.palette, !!d.toAccount ? d.toAccount.colorId ?? "" : "")

            networkShortName: fromNetworkEntry.item.shortName
            networkName: fromNetworkEntry.item.chainName
            networkIconPath: Assets.svg(fromNetworkEntry.item.iconUrl)
            networkBlockExplorerUrl: fromNetworkEntry.item.blockExplorerURL
            networkChainId: root.swapInputParamsForm.selectedNetworkChainId

            toNetworkName: !!toNetworkEntry.item ? toNetworkEntry.item.chainName : ""
            toNetworkShortName: !!toNetworkEntry.item ? toNetworkEntry.item.shortName : ""
            toNetworkIconPath: !!toNetworkEntry.item ? Assets.svg(toNetworkEntry.item.iconUrl) : ""
            toNetworkBlockExplorerUrl: !!toNetworkEntry.item ? toNetworkEntry.item.blockExplorerURL : ""
            toNetworkChainId: d.effectiveToChainId

            fiatFees: {
                let fees = root.swapAdaptor.swapOutputData.txFeesInFiat
                if(root.swapAdaptor.swapOutputData.approvalNeeded && !root.swapAdaptor.approvalSuccessful) {
                    fees = root.swapAdaptor.swapOutputData.approvalTxFeesFiat
                }
                return root.swapAdaptor.currencyStore.formatCurrencyAmount(fees, root.swapAdaptor.currencyStore.currentCurrency)
            }

            cryptoFees: {
                let cryptoValue = Utils.nativeTokenRawToDecimal(root.swapInputParamsForm.selectedNetworkChainId, root.swapAdaptor.swapOutputData.txFeesWei)
                if(root.swapAdaptor.swapOutputData.approvalNeeded && !root.swapAdaptor.approvalSuccessful) {
                    cryptoValue = Utils.nativeTokenRawToDecimal(root.swapInputParamsForm.selectedNetworkChainId, root.swapAdaptor.swapOutputData.approvalTxFeesWei).toString()
                }
                return root.swapAdaptor.currencyStore.formatCurrencyAmount(cryptoValue, d.nativeTokenSymbol)
            }

            slippage: root.swapInputParamsForm.selectedSlippage

            serviceProviderName: d.serviceProviderName
            serviceProviderURL: d.serviceProviderUrl // TODO https://github.com/status-im/status-app/issues/15329
            txProviderTool: root.swapAdaptor.swapOutputData.txProviderTool

            onAccepted: {
                root.swapAdaptor.sendSwapTx()
            }
        }
    }
}
