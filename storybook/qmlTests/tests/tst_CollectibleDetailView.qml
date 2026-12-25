import QtQuick
import QtTest

import AppLayouts.Communities.stores as CommunitiesStores
import AppLayouts.Wallet.stores as WalletStores
import AppLayouts.Wallet.views.collectibles

import StatusQ.Core.Utils

import shared.stores as SharedStores
import Models
import utils

Item {
    id: root
    width: 400
    height: 700

    QtObject {
        id: mockGlobalUtils
        function isValidURL(url) {
            return true
        }
        Component.onCompleted: Utils.globalUtilsInst = mockGlobalUtils
        Component.onDestruction: Utils.globalUtilsInst = {}
    }

    ManageCollectiblesModel {
        id: collectiblesModel
    }

    SharedStores.RootStore {
        id: mockRootStore
        readonly property string currentCurrency: "EUR"
        function getFiatValue(cryptoValue, symbol) { return cryptoValue * 0.1 }
        function formatCurrencyAmount(cryptoValue, symbol) { return "%L1 %2".arg(cryptoValue).arg(symbol) }
    }

    SharedStores.NetworksStore {
        id: mockNetworksStore
    }

    CommunitiesStores.CommunitiesStore {
        id: mockCommunitiesStore
        function getCommunityDetailsAsJson(communityId) {
            return { name: "Mock Community", image: "", color: "orchid" }
        }
    }

    Component {
        id: viewComponent

        CollectibleDetailView {
            collectible: ModelUtils.get(collectiblesModel, 0)
            isCollectibleLoading: false
            addressFilters: "0x7F47C2e18a4BBf5487E6fb082eC2D9Ab0E6d7240:"
            rootStore: mockRootStore
            walletRootStore: WalletStores.RootStore
            networksStore: mockNetworksStore
            communitiesStore: mockCommunitiesStore
        }
    }

    SignalSpy {
        id: openLinkSpy
        target: Global
        signalName: "requestOpenLink"
    }

    TestCase {
        name: "CollectibleDetailView"
        when: windowShown

        function findDirectChildByTypeName(parent, typePrefix) {
            if (!parent) return null
            for (let i = 0; i < parent.children.length; ++i) {
                const c = parent.children[i]
                if (c && c.toString().startsWith(typePrefix))
                    return c
            }
            return null
        }

        function maxVisibleChildBottom(item) {
            let maxBottom = 0
            for (let i = 0; i < item.children.length; ++i) {
                const c = item.children[i]
                if (c.visible)
                    maxBottom = Math.max(maxBottom, c.y + c.height)
            }
            return maxBottom
        }

        function verifyNoOverlap(view, flex, tabBar) {
            const maxFlexChildBottom = maxVisibleChildBottom(flex)
            compare(view.contentWidth, view.availableWidth)
            verify(flex.height >= maxFlexChildBottom,
                   "FlexboxLayout height (" + flex.height + ") < children bottom (" + maxFlexChildBottom + ")")
            const flexBottomInCol = flex.y + maxFlexChildBottom
            verify(tabBar.y >= flexBottomInCol,
                   "StatusTabBar y (" + tabBar.y + ") overlaps FlexboxLayout children bottom (" + flexBottomInCol + ")")
            const col = view.contentChildren[0]
            verify(col !== null)
            verify(view.contentHeight >= col.implicitHeight,
                   "ScrollView contentHeight (" + view.contentHeight + ") < column.implicitHeight (" + col.implicitHeight + ")")
        }

        function test_explorerLink_data() {
            return [
                { tag: "mainnet", chainId: NetworksModel.mainnetChainId, shortName: "eth", link: "https://etherscan.io/nft/0x1/7" },
                { tag: "sepolia", chainId: NetworksModel.sepMainnetChainId, shortName: "eth", link: "https://sepolia.etherscan.io/nft/0x1/7" },
                { tag: "optimism", chainId: NetworksModel.optChainId, shortName: "oeth", link: "https://optimistic.etherscan.io/token/0x1?a=7" },
                { tag: "unknown chain", chainId: 99999, shortName: "xyz", link: "" }
            ]
        }

        function test_explorerLink(data) {
            openLinkSpy.clear()
            const collectible = Object.assign({}, ModelUtils.get(collectiblesModel, 0), {
                chainId: data.chainId, networkShortName: data.shortName, contractAddress: "0x1", tokenId: "7"
            })
            const view = createTemporaryObject(viewComponent, root, { width: 900, height: 600, collectible: collectible })
            const header = findDirectChildByTypeName(view.contentChildren[0], "CollectibleDetailsHeader")
            verify(!!header)
            compare(header.explorerLinkEnabled, !!data.link)
            if (!data.link)
                return
            header.openCollectibleOnExplorer()
            compare(openLinkSpy.count, 1)
            compare(openLinkSpy.signalArguments[0][0], data.link)
        }

        function test_narrowPortraitNoOverlapAndScrolls() {
            const view = createTemporaryObject(viewComponent, root, {
                width: 360,
                height: 600
            })
            verify(view !== null)
            waitForRendering(view)

            const col = view.contentChildren[0]
            const flex = findDirectChildByTypeName(col, "QQuickFlexboxLayout")
            const tabBar = findDirectChildByTypeName(col, "StatusTabBar")
            verify(flex !== null)
            verify(tabBar !== null)

            // Artwork and description must be wrapped onto separate rows at 360px
            const artwork = flex.children[0]
            const details = flex.children[1]
            tryCompare(details, "y", artwork.height + flex.rowGap)

            verifyNoOverlap(view, flex, tabBar)

            // ScrollView should actually need vertical scrolling in 360x600
            verify(view.contentHeight > view.availableHeight,
                   "Expected vertical scrollability: contentHeight=" + view.contentHeight + " availableHeight=" + view.availableHeight)
        }

        function test_wideLandscapeSideBySideNoOverlap() {
            const view = createTemporaryObject(viewComponent, root, {
                width: 900,
                height: 600
            })
            verify(view !== null)
            waitForRendering(view)

            const col = view.contentChildren[0]
            const flex = findDirectChildByTypeName(col, "QQuickFlexboxLayout")
            const tabBar = findDirectChildByTypeName(col, "StatusTabBar")
            verify(flex !== null)
            verify(tabBar !== null)

            // Artwork and description must sit side-by-side at 900px
            const artwork = flex.children[0]
            const details = flex.children[1]
            tryCompare(details, "y", 0)
            verify(details.x >= artwork.x + artwork.width + flex.columnGap)

            verifyNoOverlap(view, flex, tabBar)
        }

        function test_dynamicResizeWideNarrowWide() {
            const view = createTemporaryObject(viewComponent, root, {
                width: 900,
                height: 600
            })
            verify(view !== null)
            waitForRendering(view)

            const col = view.contentChildren[0]
            const flex = findDirectChildByTypeName(col, "QQuickFlexboxLayout")
            const tabBar = findDirectChildByTypeName(col, "StatusTabBar")
            verify(flex !== null)
            verify(tabBar !== null)

            const artwork = flex.children[0]
            const details = flex.children[1]
            tryCompare(details, "y", 0)
            verifyNoOverlap(view, flex, tabBar)
            const wideFlexHeight = flex.height
            const wideContentHeight = view.contentHeight

            // Resize to narrow portrait
            view.width = 360
            waitForRendering(view)
            tryVerify(() => details.y > artwork.height)
            verifyNoOverlap(view, flex, tabBar)
            verify(flex.height > wideFlexHeight,
                   "Expected wrapped flex height (" + flex.height + ") > wide flex height (" + wideFlexHeight + ")")
            const narrowContentHeight = view.contentHeight
            verify(narrowContentHeight > wideContentHeight)

            // Resize back to wide landscape: height must shrink back cleanly
            view.width = 900
            waitForRendering(view)
            tryCompare(details, "y", 0)
            verifyNoOverlap(view, flex, tabBar)
            tryCompare(flex, "height", Math.max(artwork.height, details.height))
            verify(view.contentHeight < narrowContentHeight)
        }

        function test_headerWrappingWideNarrowWide() {
            const view = createTemporaryObject(viewComponent, root, {
                width: 900,
                height: 600
            })
            verify(view !== null)
            waitForRendering(view)

            const col = view.contentChildren[0]
            const header = col.children[0]
            const flex = findDirectChildByTypeName(col, "QQuickFlexboxLayout")
            verify(header !== null)
            verify(flex !== null)

            // Ensure a long title so buttons definitely wrap in narrow width
            header.collectibleName = "Very Long Collectible Title Name"
            header.collectibleId = "#12345"
            header.networkExplorerName = "Etherscan"
            header.explorerLinkEnabled = true
            header.collectibleLinkEnabled = true
            waitForRendering(view)

            const topRow = header.contentItem.children[0]
            const tagsRow = header.contentItem.children[1]
            const titleRow = topRow.children[0]
            const buttonsRow = topRow.children[1]
            const explorerButton = buttonsRow.children[0]
            const openSeaButton = buttonsRow.children[1]
            const collectionTag = tagsRow.children[0]
            const networkTag = tagsRow.children[1]

            // Wide: title and both buttons on same line, tags below, no overlap with artwork section
            tryVerify(() => buttonsRow.x >= titleRow.x + titleRow.width)
            tryVerify(() => openSeaButton.x >= explorerButton.x + explorerButton.width)
            verify(tagsRow.y >= topRow.y + maxVisibleChildBottom(topRow))
            verify(flex.y >= header.y + header.height)
            const wideHeaderHeight = header.height

            // Intermediate (450px): buttons must NEVER split across row 1 and row 2; both wrap together
            view.width = 450
            waitForRendering(view)
            tryVerify(() => buttonsRow.y >= titleRow.y + titleRow.height)
            compare(openSeaButton.y, explorerButton.y)
            verify(topRow.height >= maxVisibleChildBottom(topRow))
            verify(tagsRow.y >= topRow.y + maxVisibleChildBottom(topRow))

            // Narrow (360px): buttons wrap together to second line side-by-side, tags stay on one row within header
            view.width = 360
            waitForRendering(view)
            tryVerify(() => buttonsRow.y >= titleRow.y + titleRow.height)
            compare(openSeaButton.y, explorerButton.y)
            verify(topRow.height >= maxVisibleChildBottom(topRow))
            verify(tagsRow.y >= topRow.y + maxVisibleChildBottom(topRow))
            verify(header.height > wideHeaderHeight)
            verify(flex.y >= header.y + header.height)
            compare(collectionTag.y, networkTag.y)
            verify(networkTag.x + networkTag.width <= view.availableWidth,
                   "networkTag overflows availableWidth at 360px: " + (networkTag.x + networkTag.width) + " > " + view.availableWidth)

            // Ultra-narrow (230px): openSeaButton wraps below explorerButton, tags fit without clipping
            view.width = 230
            waitForRendering(view)
            tryVerify(() => openSeaButton.y >= explorerButton.y + explorerButton.height)
            verify(buttonsRow.height >= maxVisibleChildBottom(buttonsRow))
            verify(topRow.height >= maxVisibleChildBottom(topRow))
            verify(tagsRow.y >= topRow.y + maxVisibleChildBottom(topRow))
            verify(tagsRow.height >= maxVisibleChildBottom(tagsRow))
            verify(header.width <= view.availableWidth,
                   "header overflows availableWidth at 230px: " + header.width + " > " + view.availableWidth)
            verify(explorerButton.x + explorerButton.width <= view.availableWidth)
            verify(openSeaButton.x + openSeaButton.width <= view.availableWidth)
            verify(collectionTag.width >= tagsRow.width / 2)
            verify(collectionTag.width <= view.availableWidth)
            verify(networkTag.x + networkTag.width <= view.availableWidth,
                   "networkTag overflows availableWidth at 230px: " + (networkTag.x + networkTag.width) + " > " + view.availableWidth)
            verify(flex.y >= header.y + header.height)

            // Extremely narrow (160px): networkTag wraps below collectionTag so collectionTag is never crushed
            view.width = 160
            waitForRendering(view)
            tryVerify(() => networkTag.y >= collectionTag.y + collectionTag.height)
            verify(tagsRow.height >= maxVisibleChildBottom(tagsRow))
            verify(collectionTag.width >= tagsRow.width / 2)
            verify(collectionTag.width <= view.availableWidth)
            verify(networkTag.x + networkTag.width <= view.availableWidth)
            verify(explorerButton.width <= view.availableWidth)
            verify(openSeaButton.width <= view.availableWidth)
            verify(flex.y >= header.y + header.height)

            // Back to wide: buttons unwrap and header height shrinks back
            view.width = 900
            waitForRendering(view)
            tryVerify(() => buttonsRow.x >= titleRow.x + titleRow.width)
            tryVerify(() => openSeaButton.x >= explorerButton.x + explorerButton.width)
            tryCompare(header, "height", wideHeaderHeight)
            verify(flex.y >= header.y + header.height)
        }

        function test_tabsAreTraitsOrPropertiesAndLinks() {
            const view = createTemporaryObject(viewComponent, root, {
                width: 900,
                height: 600
            })
            verify(view !== null)
            waitForRendering(view)

            const col = view.contentChildren[0]
            const tabBar = findDirectChildByTypeName(col, "StatusTabBar")
            verify(tabBar !== null)
            compare(tabBar.count, 2)

            const labels = [tabBar.itemAt(0).text, tabBar.itemAt(1).text]
            verify(labels[0] === "Traits" || labels[0] === "Properties",
                   "First tab was " + labels[0])
            compare(labels[1], "Links")
            compare(labels.indexOf("Activity"), -1)
        }
    }
}
