import QtQuick
import QtTest

import AppLayouts.Wallet.views

import shared.stores as SharedStores
import utils

import Mocks

Item {
    id: root

    width: 900
    height: 800

    readonly property string communityId: "0x02aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"

    ListModel {
        id: emptyModel
    }

    ListModel {
        id: networksModel

        Component.onCompleted: append([
            { chainId: 1, chainName: "Mainnet", shortName: "eth", iconUrl: "network/ethereum",
              blockExplorerURL: "https://etherscan.io/", isEnabled: true },
            { chainId: 42161, chainName: "Arbitrum", shortName: "arb1", iconUrl: "network/arbitrum",
              blockExplorerURL: "https://arbiscan.io", isEnabled: true },
            { chainId: 99999, chainName: "Custom", shortName: "cst", iconUrl: "network/ethereum",
              blockExplorerURL: "", isEnabled: true }
        ])
    }

    ListModel {
        id: tokensModel
    }

    Component {
        id: viewComponent

        AssetsDetailView {
            anchors.fill: parent

            tokensStore: TokensStoreMock {
                readonly property bool marketHistoryIsLoading: false
            }
            currencyStore: SharedStores.CurrenciesStore {}
            networkConnectionStore: SharedStores.NetworkConnectionStore {}
            networkFilters: ""
            allNetworksModel: emptyModel
        }
    }

    SignalSpy {
        id: switchSpy

        target: Global
        signalName: "switchToCommunity"
    }

    SignalSpy {
        id: openLinkSpy

        target: Global
        signalName: "requestOpenLink"
    }

    TestCase {
        name: "AssetsDetailView"
        when: windowShown

        function init() {
            // The view still reads the backend context directly.
            ignoreWarning(/walletSectionAllTokens is not defined/)
            ignoreWarning(/onTokenHistoricalDataReady/)
        }

        function cleanup() {
            switchSpy.clear()
            openLinkSpy.clear()
            tokensModel.clear()
        }

        function test_contractExplorerLink_data() {
            return [
                { tag: "explorerUrlWithSlash", chainId: 1, address: "0xabc",
                  link: "https://etherscan.io/address/0xabc", tooltip: "View on Etherscan" },
                { tag: "explorerUrlWithoutSlash", chainId: 42161, address: "0xdef",
                  link: "https://arbiscan.io/address/0xdef", tooltip: "View on Arbiscan" },
                { tag: "nativeToken", chainId: 1, address: Constants.zeroAddress, link: "" },
                { tag: "noExplorer", chainId: 99999, address: "0xabc", link: "" }
            ]
        }

        function test_contractExplorerLink(data) {
            tokensModel.append({ key: data.chainId + "-" + data.address, chainId: data.chainId, address: data.address })
            const view = createTemporaryObject(viewComponent, root, {
                allNetworksModel: networksModel,
                networkFilters: "1:42161:99999",
                tokenGroup: {
                    marketDetailsLoading: false, detailsLoading: false,
                    key: "SNT", symbol: "SNT", name: "Status", websiteUrl: "", description: "",
                    balance: 1, balanceText: "1 SNT", marketPrice: 0, tokens: tokensModel
                }
            })
            verify(!!view)
            tryVerify(() => !!findChild(view, "contractTag_" + data.chainId))
            waitForRendering(view)

            const button = findChild(view, "contractExplorerButton_" + data.chainId)
            compare(!!button, !!data.link)
            if (!button)
                return

            compare(button.tooltipText, data.tooltip)
            mouseClick(button)
            compare(openLinkSpy.count, 1)
            compare(openLinkSpy.signalArguments[0][0], data.link)
        }

        function test_mintedBy_data() {
            return [
                { tag: "known", name: "Kitties", label: "Kitties", clicks: 1 },
                { tag: "unknown", name: "", label: "Unknown community", clicks: 0 },
                { tag: "nameIsTheId", name: root.communityId, label: "Unknown community", clicks: 0 }
            ]
        }

        function test_mintedBy(data) {
            const view = createTemporaryObject(viewComponent, root, {
                tokenGroup: {
                    marketDetailsLoading: false, detailsLoading: false,
                    key: "1-0xa", symbol: "CA", name: "Community asset", websiteUrl: "", description: "",
                    balance: 1, balanceText: "1 CA", marketPrice: 0, addressPerChain: emptyModel,
                    communityId: root.communityId, communityName: data.name, communityImage: ""
                }
            })
            verify(!!view)
            const mintedBy = findChild(view, "mintedByTag")
            verify(!!mintedBy)
            compare(mintedBy.tagPrimaryLabel.text, data.label)
            waitForRendering(view)
            mouseClick(mintedBy)
            compare(switchSpy.count, data.clicks)
        }
    }
}
