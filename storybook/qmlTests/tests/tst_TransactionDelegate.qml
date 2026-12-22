import QtQuick
import QtTest

import shared.controls
import shared.stores as SharedStores

import Models
import utils

Item {
    id: root

    width: 800
    height: 200

    property bool nameRecipient: true

    readonly property string recipient: "0x3fb81384583b3910BB14Cc72582E8e8a56E83ae9"
    readonly property string sender: "0xfB8131c260749c7835a08ccBdb64728De432858E"

    QtObject {
        id: activity

        function getNameForAddress(address) {
            if (root.nameRecipient && address === root.recipient)
                return "Account 1"
            return ""
        }

        function getTransactionType(transaction) {
            if (!transaction || transaction.txType === undefined)
                return Constants.TransactionType.Send
            return transaction.txType
        }
    }

    Component {
        id: txComponent

        QtObject {
            readonly property string id: "0xdeadbeef"
            readonly property int timestamp: 1714059810
            readonly property int status: Constants.TransactionStatus.Complete
            property double amount: 1
            readonly property double inAmount: 1
            property double outAmount: 1
            readonly property string symbol: "ETH"
            readonly property string inSymbol: "ETH"
            readonly property string outSymbol: "ETH"
            property int txType: Constants.TransactionType.Send
            readonly property string sender: root.sender
            readonly property string recipient: root.recipient
            readonly property bool isNFT: false
            readonly property string communityId: ""
            readonly property string tokenAddress: "0x0000000000000000000000000000000000000000"
            readonly property string tokenInAddress: ""
            readonly property string tokenOutAddress: ""
            readonly property int chainId: 1
            property int chainIdIn: 1
            readonly property int chainIdOut: 1
            readonly property string interactedContractAddress: ""
            readonly property string approvalSpender: ""
        }
    }

    Component {
        id: delegateComponent

        TransactionDelegate {
            width: 600
            flatNetworks: NetworksModel.flatNetworks
            activityStore: activity
            currenciesStore: SharedStores.CurrenciesStore {
                readonly property string currentCurrency: "USD"

                function getFiatValue(cryptoValue, symbol) {
                    return cryptoValue
                }

                function formatCurrencyAmount(cryptoValue, symbol) {
                    return cryptoValue + " " + symbol
                }
            }
        }
    }

    TestCase {
        name: "TransactionDelegate"
        when: windowShown

        function createDelegate(txProperties = {}) {
            const tx = createTemporaryObject(txComponent, root, txProperties)
            const delegate = createTemporaryObject(delegateComponent, root, { modelData: tx })
            waitForRendering(delegate)
            return delegate
        }

        function test_toAddress_usesAccountNameOrCompactAddress() {
            root.nameRecipient = true
            const delegate = createDelegate()

            compare(delegate.toAddress, "Account 1")

            root.nameRecipient = false
            compare(delegate.toAddress, Utils.compactAddress(root.recipient, 4))
        }

        function test_sameChainSend_namesOneNetwork() {
            root.nameRecipient = true
            const delegate = createDelegate()

            compare(delegate.subTitle, "1 ETH to Account 1 on Mainnet")
        }

        function test_twoChainIdsOutsideBridge_nameOneNetwork_data() {
            return [
                { tag: "send", txType: Constants.TransactionType.Send, subTitle: "1 ETH to Account 1 on Mainnet" },
                { tag: "receive", txType: Constants.TransactionType.Receive,
                  subTitle: "1 ETH from %1 on Mainnet".arg(Utils.compactAddress(root.sender, 4)) }
            ]
        }

        function test_twoChainIdsOutsideBridge_nameOneNetwork(data) {
            root.nameRecipient = true
            const delegate = createDelegate({ txType: data.txType, chainIdIn: NetworksModel.optChainId })

            compare(delegate.subTitle, data.subTitle)
        }

        function test_bridge_showsBothNetworksAndSentAmount() {
            const delegate = createDelegate({
                txType: Constants.TransactionType.Bridge,
                amount: 0.002,
                outAmount: 0.002,
                chainIdIn: NetworksModel.optChainId
            })

            compare(delegate.subTitle, "0.002 ETH from Mainnet to Optimism")
            compare(findChild(delegate, "cryptoValueText").text, "−0.002 ETH")
            compare(findChild(delegate, "fiatValueText").text, "−0.002 USD")
        }
    }
}
