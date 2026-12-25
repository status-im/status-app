pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts

import QtModelsToolkit
import SortFilterProxyModel

import StatusQ
import StatusQ.Components
import StatusQ.Core.Theme
import StatusQ.Core
import StatusQ.Controls

import AppLayouts.Communities.panels
import AppLayouts.Communities.stores

import utils
import shared.controls
import shared.popups
import shared.stores as SharedStores

import AppLayouts.Wallet.stores

import "../../controls"

StatusScrollView {
    id: root

    contentWidth: availableWidth

    required property SharedStores.RootStore rootStore
    required property RootStore walletRootStore
    required property CommunitiesStore communitiesStore
    required property SharedStores.NetworksStore networksStore

    required property var collectible
    property bool isCollectibleLoading
    required property string addressFilters

    // Community related token props:
    readonly property bool isCommunityCollectible: !!collectible ? collectible.communityId !== "" : false
    readonly property bool isOwnerTokenType: !!collectible ? (collectible.communityPrivilegesLevel === Constants.TokenPrivilegesLevel.Owner) : false
    readonly property bool isTMasterTokenType: !!collectible ? (collectible.communityPrivilegesLevel === Constants.TokenPrivilegesLevel.TMaster) : false

    readonly property var communityDetails: isCommunityCollectible ? root.communitiesStore.getCommunityDetailsAsJson(collectible.communityId) : null

    padding: 0
    rightPadding: 16 // for the scrollbar

    QtObject {
        id: d
        readonly property string collectibleLink: !!collectible ? root.walletRootStore.getOpenSeaCollectibleUrl(collectible.networkShortName, collectible.contractAddress, collectible.tokenId): ""
        readonly property string collectionLink: !!collectible ? root.walletRootStore.getOpenSeaCollectionUrl(collectible.networkShortName, collectible.contractAddress): ""
        readonly property ModelEntry networkEntry: ModelEntry {
            sourceModel: root.networksStore.allNetworks
            key: "chainId"
            value: root.collectible?.chainId ?? -1
        }
        readonly property string blockExplorerLink: {
            const explorerUrl = networkEntry.available ? networkEntry.item.blockExplorerURL : ""
            return !!explorerUrl && !!collectible ? Utils.getCollectibleUrlFromExplorer(explorerUrl, collectible.networkShortName,
                                                                                        collectible.contractAddress, collectible.tokenId) : ""
        }
        readonly property int imageStackSpacing: 4

        readonly property bool hasTraits: (root.collectible?.traits?.count > 0 ?? false)
        readonly property bool hasLinks: !root.isCommunityCollectible &&
                                         (!!root.collectible && ((!!root.collectible.website && !!root.collectible.collectionName) || root.collectible.twitterHandle))

        property Component balanceTag: Component {
            CollectibleBalanceTag {
                balance: d.balanceAggregator.value
            }
        }
        property SortFilterProxyModel filteredBalances: SortFilterProxyModel {
            sourceModel: !!collectible ? collectible.ownership : null
            filters: [
                OneOfFilter {
                    array: root.addressFilters
                    separator: ":"
                    caseSensitivity: Qt.CaseInsensitive
                    roleName: "accountAddress"
                }
            ]
        }

        property SumAggregator balanceAggregator: SumAggregator {
            model: d.filteredBalances
            roleName: "balance"
        }
    }

    ColumnLayout {
        width: root.availableWidth
        spacing: Theme.padding

        CollectibleDetailsHeader {
            Layout.fillWidth: true
            Layout.maximumWidth: root.availableWidth

            id: collectibleHeader
            collectibleName: !!collectible && !!collectible.name ? collectible.name : qsTr("Unknown")
            collectibleId: !!collectible ? "#" + collectible.tokenId : ""
            communityName: !!communityDetails ? communityDetails.name : ""
            communityId: !!collectible ? collectible.communityId : ""
            collectionName: !!collectible ? collectible.collectionName : ""
            communityImage: !!communityDetails ? communityDetails.image : ""
            networkShortName: !!collectible ? collectible.networkShortName : ""
            networkColor: !!collectible ?collectible.networkColor : ""
            networkIconURL: !!collectible ? collectible.networkIconUrl : ""
            networkExplorerName: !!collectible ? Utils.getChainExplorerName(collectible.networkShortName): ""
            collectibleLinkEnabled: Utils.getUrlStatus(d.collectibleLink)
            collectionLinkEnabled: (!!communityDetails && communityDetails.name)  || Utils.getUrlStatus(d.collectionLink)
            explorerLinkEnabled: !!d.blockExplorerLink && Utils.getUrlStatus(d.blockExplorerLink)
            onCollectionTagClicked: {
                if (root.isCommunityCollectible) {
                    Global.switchToCommunity(collectible.communityId)
                }
                else {
                    Global.requestOpenLink(d.collectionLink)
                }
            }
            onOpenCollectibleExternally: Global.requestOpenLink(d.collectibleLink)
            onOpenCollectibleOnExplorer: Global.requestOpenLink(d.blockExplorerLink)
        }

        FlexboxLayout {
            id: collectibleImageDetails

            Layout.fillWidth: true
            Layout.maximumWidth: root.availableWidth
            Layout.preferredHeight: childrenRect.height
            gap: Theme.bigPadding
            wrap: FlexboxLayout.Wrap
            alignContent: FlexboxLayout.AlignStart
            justifyContent: FlexboxLayout.JustifyCenter

            ColumnLayout {
                id: artwork
                spacing: 0
                Repeater {
                    id: repeater
                    model: Math.min(3, d.balanceAggregator.value)
                    Item {
                        required property int index
                        Layout.preferredWidth: childrenRect.width
                        Layout.preferredHeight: childrenRect.height
                        Layout.leftMargin: index * d.imageStackSpacing
                        Layout.topMargin: index === 0 ? 0 : -Layout.preferredHeight + d.imageStackSpacing
                        opacity: index === 0 ? 1: 0.4/index
                        // so that the first item remains on top in the stack
                        z: -index
                        Loader {
                            property int modelIndex: parent.index
                            anchors.top: parent.top
                            anchors.left: parent.left
                            sourceComponent: root.isCollectibleLoading ?
                                                 collectibleimageComponent:
                                                 root.isCommunityCollectible && (root.isOwnerTokenType || root.isTMasterTokenType) ?
                                                     privilegedCollectibleImageComponent:
                                                     collectibleimageComponent
                            active: root.visible
                        }
                        Loader {
                            anchors.top: parent.top
                            anchors.left: parent.left
                            anchors.margins: Theme.padding
                            sourceComponent: d.balanceTag
                            // only show balance tag on top of the first image in stack
                            active: parent.index === 0 && d.balanceAggregator.value > 1 && root.visible
                        }
                    }
                }
            }

            ColumnLayout {
                id: collectibleNameAndDescription
                Layout.fillWidth: true
                Layout.minimumWidth: Math.min(artwork.width, collectibleImageDetails.width)
                spacing: Theme.smallPadding

                StatusBaseText {
                    Layout.fillWidth: true
                    id: collectibleName

                    text: root.isCommunityCollectible && !!communityDetails ? qsTr("Minted by %1").arg(root.communityDetails.name):
                                                                              !!collectible ? collectible.collectionName: ""
                    font.pixelSize: Theme.secondaryAdditionalTextSize
                    lineHeight: 24
                    lineHeightMode: Text.FixedHeight
                    elide: Text.ElideRight
                    wrapMode: Text.WordWrap
                }

                StatusBaseText {
                    Layout.fillWidth: true
                    id: descriptionText

                    text: !!collectible ? collectible.description : ""
                    textFormat: Text.MarkdownText
                    color: Theme.palette.directColor4
                    lineHeight: 22
                    lineHeightMode: Text.FixedHeight
                    elide: Text.ElideRight
                    wrapMode: Text.Wrap
                }
            }
        }

        StatusTabBar {
            id: collectiblesDetailsTab
            Layout.fillWidth: true
            Layout.topMargin: Theme.bigPadding

            currentIndex: d.hasTraits ? 0 : (d.hasLinks ? 1 : -1)

            StatusTabButton {
                text: root.isCommunityCollectible ? qsTr("Properties") : qsTr("Traits")
                width: visible ? implicitWidth: 0
                visible: d.hasTraits
            }

            StatusTabButton {
                text: qsTr("Links")
                width: visible ? implicitWidth: 0
                visible: d.hasLinks
            }
        }

        Loader {
            id: tabLoader
            Layout.fillWidth: true
            sourceComponent: {
                switch (collectiblesDetailsTab.currentIndex) {
                case 0: return traitsView
                case 1: return linksView
                }
            }

            Component {
                id: traitsView
                Flow {
                    spacing: 10
                    Repeater {
                        model: !!collectible ? collectible.traits: null
                        InformationTile {
                            required property var model
                            width: Math.min(implicitWidth, parent.width)
                            primaryText: model.traitType
                            secondaryText: model.value
                        }
                    }
                }
            }

            Component {
                id: linksView
                Flow {
                    spacing: 10
                    CollectibleLinksTags {
                        width: Math.min(implicitWidth, parent.width)
                        asset.name: !!collectible ? collectible.collectionImageUrl: ""
                        asset.isImage: true
                        primaryText: !!collectible ? collectible.collectionName : ""
                        secondaryText: !!collectible ? collectible.website : ""
                        visible: !!collectible && !!collectible.website && !!collectible.collectionName
                        enabled: !!collectible ? Utils.getUrlStatus(collectible.website): false
                        onClicked: Global.requestOpenLink(collectible.website)
                    }
                    CollectibleLinksTags {
                        width: Math.min(implicitWidth, parent.width)
                        asset.name: "tiny/opensea"
                        primaryText: qsTr("Opensea")
                        secondaryText: d.collectionLink
                        visible: Utils.getUrlStatus(d.collectionLink)
                        onClicked: Global.requestOpenLink(d.collectionLink)
                    }
                    CollectibleLinksTags {
                        width: Math.min(implicitWidth, parent.width)
                        asset.name: "xtwitter"
                        primaryText: qsTr("Twitter")
                        secondaryText: !!collectible ? collectible.twitterHandle : ""
                        visible: !!collectible && collectible.twitterHandle
                        onClicked: Global.requestOpenLink(root.walletRootStore.getTwitterLink(collectible.twitterHandle))
                    }
                }
            }
        }

        Component {
            id: privilegedCollectibleImageComponent
            // Special artwork representation for community `Owner and Master Token` token types:
            PrivilegedTokenArtworkPanel {
                size: PrivilegedTokenArtworkPanel.Size.Large
                artwork: collectible.imageUrl ?? ""
                color: !!root.collectible && !!root.communityDetails ? root.communityDetails.color : "transparent"
                isOwner: root.isOwnerTokenType
            }
        }

        Component {
            id: collectibleimageComponent
            CollectibleMedia {
                id: collectibleImage
                backgroundColor: collectible.backgroundColor ? collectible.backgroundColor : Theme.palette.baseColor5
                isCollectibleLoading: root.isCollectibleLoading
                // Asked for at the size it is drawn: the raw URL is the provider's
                // original, which averages 293 KB to fill 240 points. An animation
                // URL is not a Cloudinary delivery URL and comes back untouched.
                mediaUrl: Utils.resizedMediaSource(collectible.mediaUrl ?? "",
                                                   collectibleImage.manualMaxDimension)
                mediaType: !!collectible && collectible.mediaType ? ((parent?.modelIndex ?? 0) > 0 && collectible.mediaType.startsWith("video")) ? "" : collectible.mediaType: ""
                // Untransformed, so the tile degrades to today's behaviour if the CDN
                // stops honouring the hint rather than showing nothing.
                fallbackImageUrl: collectible.imageUrl
                manualMaxDimension: 240
                interactive: !isError && !isEmpty
                enabled: interactive
                onImageClicked: (image, plain) => Global.openImagePopup(image, "")
                onVideoClicked: (url) => Global.openVideoPopup(url)
                onOpenImageContextMenu: (url, isGif, x, y) => imageContextMenu.createObject(this, { imageSource: url, isGif: isGif, isVideo: false }).popup(x, y)
                onOpenVideoContextMenu: (url, x, y) => imageContextMenu.createObject(this, { imageSource: url, url: url, isVideo: true, isGif: false }).popup(x, y)
            }
        }

        Component {
            id: imageContextMenu
            ImageContextMenu {
                onClosed: destroy()
            }
        }
    }
}
