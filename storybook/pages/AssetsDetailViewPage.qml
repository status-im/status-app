import QtQuick
import QtQuick.Layouts

import AppLayouts.Wallet.views
import AppLayouts.Wallet.stores as WalletStores

import shared.stores as SharedStores

import utils

import Models
import Mocks

Item {
    id: root


    AssetsDetailView {
        anchors.fill: parent

        tokensStore: TokensStoreMock {}
        currencyStore: SharedStores.CurrenciesStore {}
        networkConnectionStore: SharedStores.NetworkConnectionStore {}

        networkFilters: NetworksModel.mainnetChainId + ":" +
                        NetworksModel.sepMainnetChainId

        ListModel {
            id: tokensModel

            Component.onCompleted: {
                append([
                    {
                        key: "1-0x744d70fdbe2ba4cf95131626614a1763df805b9e",
                        chainId: NetworksModel.mainnetChainId,
                        address: "0x744d70fdbe2ba4cf95131626614a1763df805b9e"
                    },
                    {
                        key: "11155111-0xe452027cdef746c7cd3db31cb700428b16cd8e51",
                        chainId: NetworksModel.sepMainnetChainId,
                        address: "0xe452027cdef746c7cd3db31cb700428b16cd8e51"
                    }
                ])
            }
        }

        allNetworksModel: NetworksModel.flatNetworks

        tokenGroup: ({
            key: Constants.sntGroupKey,
            websiteUrl: "https://status.im",
            symbol: "SNT",
            name: "Status",
            balanceText: "123 SNT",
            balance: 123,
            marketPrice: 2.3,
            description: "Some token description",
            tokens: tokensModel,
           // communityId: "1",
            communityName: "Some community",
            communityImage: ModelsData.icons.rarible
        })
    }
}

// category: Views
// status: good
