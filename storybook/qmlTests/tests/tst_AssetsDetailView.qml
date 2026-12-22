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
