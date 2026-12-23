import std/[importutils, tables, unittest]
import nimqml
import stint

import app/core/eventemitter
import app/modules/main/wallet_section/assets_view/module as assets_view_module
import app/modules/main/wallet_section/assets_view/view as assets_view_view
import app/modules/shared_models/assets_adaptor_model
import app_service/service/chat/dto/chat as chat_dto
import app_service/service/community/dto/community
import app_service/service/community/service as community_service
import app_service/service/network/service as network_service
import app_service/service/settings/service as settings_service
import app_service/service/token/dto/token as token_dto
import app_service/service/token/items/token as token_item
import app_service/service/token/items/token_group
import app_service/service/token/service as token_service
import app_service/service/wallet_account/dto/asset_group_item
import app_service/service/wallet_account/service as wallet_account_service
import ./support/qt_app

privateAccess(token_service.Service)
privateAccess(wallet_account_service.Service)
privateAccess(community_service.Service)
privateAccess(assets_view_module.Module)
privateAccess(assets_view_view.View)

ensureQtCoreApp()

const
  Account = "0xacc1"
  ChainId = 1
  CommunityId = "comm-held"
  GroupKey = "held-ct"

type Fixture = object
  events: EventEmitter
  tokens: token_service.Service
  wallet: wallet_account_service.Service
  communities: community_service.Service
  module: assets_view_module.Module

proc newFixture(): Fixture =
  let events = createEventEmitter()
  let settings = settings_service.newService(events)
  let network = network_service.newService(events, settings)
  let tokens = token_service.newService(events, nil, network, settings)
  let wallet = wallet_account_service.newService(events, nil, settings, nil, tokens, network, nil)
  let communities = community_service.newService(events, nil, nil, nil, nil)
  let module = assets_view_module.newModule(events, tokens, wallet, network, settings, communities)
  module.load()
  module.filterChanged(@[Account], @[ChainId])
  Fixture(events: events, tokens: tokens, wallet: wallet, communities: communities, module: module)

proc model(f: Fixture): AssetsAdaptorModel =
  f.module.view.assetsModel

proc heldCommunityToken(): TokenItem =
  createTokenItem(TokenDto(
    chainId: ChainId,
    address: "0xcommunitytoken",
    crossChainId: GroupKey,
    name: "Held Asset",
    symbol: "HAST",
    decimals: 18,
    communityData: CommunityDataDto(id: CommunityId)))

proc injectHeldToken(f: Fixture, token: TokenItem) =
  let group = TokenGroupItem(
    key: token.groupKey,
    name: token.name,
    symbol: token.symbol,
    decimals: token.decimals,
    logoUri: token.logoUri,
    tokens: @[token])
  f.tokens.groupsOfInterestByKey[group.key] = group
  f.tokens.groupsOfInterest = @[group]
  f.wallet.groupedAssets = @[AssetGroupItem(
    key: group.key,
    balancesPerAccount: @[BalanceItem(
      account: Account,
      groupKey: group.key,
      tokenKey: token.key,
      chainId: ChainId,
      tokenAddress: token.address,
      balance: parse("1000000000000000000", UInt256),
      loading: false)])]

proc itemByKey(m: AssetsAdaptorModel, key: string): AssetItem =
  for i in 0 ..< m.keysInOrder().len:
    let item = m.itemAtForTest(i)
    if item.key == key:
      return item
  raise newException(KeyError, "no asset " & key)

suite "assets view rebuilds held community tokens":
  test "a held community token stays off the list until tokensListUpdated":
    let f = newFixture()
    defer: f.module.delete()
    check f.model().keysInOrder().len == 0

    f.injectHeldToken(heldCommunityToken())
    check f.model().keysInOrder().len == 0

    f.events.emit(SIGNAL_TOKENS_LIST_UPDATED, Args())
    check GroupKey in f.model().keysInOrder()
    let unknown = f.model().itemByKey(GroupKey)
    check unknown.name == "Held Asset"
    check unknown.communityId == CommunityId
    check unknown.communityName == ""
    check unknown.visible

  test "tokensListUpdated fills the community name and image":
    let f = newFixture()
    defer: f.module.delete()
    f.injectHeldToken(heldCommunityToken())
    f.events.emit(SIGNAL_TOKENS_LIST_UPDATED, Args())
    check f.model().itemByKey(GroupKey).communityName == ""

    f.communities.communities[CommunityId] = CommunityDto(
      id: CommunityId,
      name: "Kitties",
      images: chat_dto.Images(thumbnail: "img://kitties"))
    f.events.emit(SIGNAL_TOKENS_LIST_UPDATED, Args())

    let named = f.model().itemByKey(GroupKey)
    check named.communityName == "Kitties"
    check named.communityImage == "img://kitties"
    check named.visible
