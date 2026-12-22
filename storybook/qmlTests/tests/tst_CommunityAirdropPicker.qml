import QtQuick
import QtTest

import StatusQ.Core.Utils
import AppLayouts.Chat.stores as ChatStores
import AppLayouts.Communities.stores
import AppLayouts.Communities.views
import AppLayouts.Profile.stores as ProfileStores
import AppLayouts.Wallet.stores as WalletStores
import shared.stores as SharedStores
import shared.stores.send as SendStores
import utils

Item {
    id: root
    width: 1200
    height: 800

    ListModel { id: tokens }

    Component {
        id: settingsComponent

        CommunitySettingsView {
            anchors.fill: parent
            rootStore: ChatStores.RootStore {
                property string communityTags: "[]"
                property string overviewChartData: "[]"
                signal permissionSavedSuccessfully

                communityTokensStore: SharedStores.CommunityTokensStore {
                    property QtObject communityTokensModuleInst: null
                }
            }
            communitiesStore: CommunitiesStore {}
            advancedStore: ProfileStores.AdvancedStore {}
            tokensStore: WalletStores.TokensStore {}
            transactionStore: SendStores.TransactionStore {}
            activeNetworks: ListModel {}
            enabledChainIds: "560048"
            walletAccountsModel: ListModel {}
            isPendingOwnershipRequest: false

            community: QtObject {
                readonly property string id: "test-community"
                readonly property string name: "Test community"
                readonly property string color: "blue"
                readonly property string image: ""
                readonly property string bannerImageData: ""
                readonly property string description: ""
                readonly property string introMessage: ""
                readonly property string outroMessage: ""
                readonly property bool isControlNode: true
                readonly property bool historyArchiveSupportEnabled: false
                readonly property bool pinMessageAllMembersEnabled: false
                readonly property bool tokensLoading: false
                readonly property int memberRole: Constants.memberRole.owner
                readonly property var communityTokens: tokens
            }
        }
    }

    TestCase {
        name: "CommunityAirdropPicker"
        when: windowShown

        function addToken(symbol, type, state, privileges) {
            const index = tokens.count
            tokens.append({
                symbol: symbol,
                name: symbol,
                image: "",
                tokenType: type,
                deployState: state,
                privilegesLevel: privileges,
                chainId: 560048,
                chainName: "Hoodi",
                chainIcon: "network/ethereum",
                remainingSupply: "1",
                multiplierIndex: 0,
                infiniteSupply: false,
                contractUniqueKey: "560048_" + symbol
            })
            return index
        }

        function test_onlyCompletedTokensAreAvailable() {
            const types = Constants.TokenType
            const states = Constants.ContractTransactionStatus
            const privileges = Constants.TokenPrivilegesLevel

            addToken("OWNER", types.ERC721, states.Completed, privileges.Owner)
            addToken("MASTER", types.ERC721, states.Completed, privileges.TMaster)
            const assetIndex = addToken("ASSET", types.ERC20, states.InProgress, privileges.Community)
            const collectibleIndex = addToken("COLLECTIBLE", types.ERC721, states.InProgress, privileges.Community)
            addToken("FAILED_ASSET", types.ERC20, states.Failed, privileges.Community)
            addToken("FAILED_COLLECTIBLE", types.ERC721, states.Failed, privileges.Community)

            const settings = createTemporaryObject(settingsComponent, root)
            verify(!!settings)
            settings.goTo(Constants.CommunitySettingsSections.Airdrops, 0)

            const newAirdropButton = findChild(settings, "addNewItemButton")
            verify(!!newAirdropButton)
            tryCompare(newAirdropButton, "interactive", true)
            mouseClick(newAirdropButton)

            const addTokenButton = findChild(settings, "addItemButton_What")
            verify(!!addTokenButton)
            mouseClick(addTokenButton)

            const picker = findChild(settings, "holdingsListPanel")
            verify(!!picker)
            tryCompare(picker, "visible", true)
            const assets = picker.assetsModel
            const collectibles = picker.collectiblesModel
            compare(assets.count, 0)
            compare(collectibles.count, 1)
            compare(ModelUtils.get(collectibles, 0, "key"), "MASTER")

            tokens.setProperty(assetIndex, "deployState", states.Completed)
            tokens.setProperty(collectibleIndex, "deployState", states.Completed)

            tryCompare(assets, "count", 1)
            tryCompare(collectibles, "count", 2)
            verify(picker.visible)
            compare(ModelUtils.get(assets, 0, "key"), "ASSET")
            verify(ModelUtils.indexOf(collectibles, "key", "COLLECTIBLE") >= 0)
        }
    }
}
