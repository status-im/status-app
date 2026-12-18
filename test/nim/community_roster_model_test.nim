import std/[unittest, tables, json]

import nimqml

import app/modules/shared_models/community_roster_model
import app/modules/shared/qt_model_spy
import app_service/common/types
import app_service/service/community/dto/roster
import app_service/service/community/roster_order
import app_service/service/contacts/dto/contact_details

const
  keyA = "0x0479be667ef9dcbbac55a06295ce870b07029bfcdb2dce28d959f2815b16f81798483ada7726a3c4655da4fbfc0e1108a8fd17b448a68554199c47d08ffb10d4b8"
  keyB = "0x04c6047f9441ed7d6d3045406e95c07cd85c778e4b8cef3ca7abac09b95c709ee51ae168fea63dc339a3c58419466ceaeef7f632653266d0e1236431a950cfe52a"
  keyC = "0x04f9308a019258c31049344f85f89d5229b531c845836f99b08601f113bce036f9388f7b0f632de8140fe337e62a37f3566500a99934c2231b6cb9fd7584b8e672"
  keyD = "0x04e493dbf1c10d80f3581e4904930b1404cc6c13900ee0758474fa94abe8c4cd1351ed993ea0d455b75642e2098ea51448d967ae33bfbdfe40cfe97bdc47739922"
  compressedA = "zQ3shVc2UkAfJCdc1TR8E66J85h48P43r93q8jGPkPpjF9Ef9"
  communityId = "0x02b5bdaf5a25fcfe2ee14c501fab1836b8de57f61621080c3d52073d16de0d98d6"
  # channel ids on the wire (snapshot `channels`, `chatsModified`) are bare uuids
  gatedUuid = "8f5e8c6a-2b47-4e0c-9a1d-3c3f2b1d6e7a"
  gatedChatId = communityId & gatedUuid
  generalUuid = "3a7c9e51-6d2b-4f80-b1c4-5e9d7a2f8c06"
  generalChatId = communityId & generalUuid

proc raw(hex: string): RawPubKey =
  doAssert parseRawPubKey(hex, result)

proc member(hex: string, displayName = "", alias = "", role = MemberRole.None): RosterMember =
  RosterMember(key: raw(hex), displayName: displayName, alias: alias, role: role, colorId: 4)

type FakeSources = ref object
  contacts: Table[string, RosterContact]
  statuses: Table[string, OnlineStatus]
  contactLookups: int
  mediaPort: int

proc lookups(fake: FakeSources, myPubKey = keyC): RosterLookups =
  RosterLookups(
    myPubKey: myPubKey,
    contact: proc(pubKey: string): RosterContact =
      inc fake.contactLookups
      fake.contacts.getOrDefault(pubKey),
    onlineStatus: proc(pubKey: string): OnlineStatus =
      fake.statuses.getOrDefault(pubKey, OnlineStatus.Inactive),
    contactImageUrl: proc(pubKey: string, clock: uint64): string =
      if fake.mediaPort == 0 or clock == 0: "" else: "img:" & $fake.mediaPort & ":" & pubKey & ":" & $clock,
  )

proc roleOf(model: CommunityRosterModel, name: string): int =
  for role, roleName in model.roleNames().pairs:
    if roleName == name:
      return role
  doAssert false, "no role " & name

proc value(model: CommunityRosterModel, row: int, name: string): QVariant =
  model.data(model.createIndex(row, 0, nil), model.roleOf(name))

proc str(model: CommunityRosterModel, row: int, name: string): string =
  model.value(row, name).stringVal

proc rowOfKey(model: CommunityRosterModel, hex: string): int =
  for row in 0 ..< model.rowCount():
    if model.str(row, "pubKey") == hex:
      return row
  -1

proc num(model: CommunityRosterModel, row: int, name: string): int =
  model.value(row, name).intVal

proc flag(model: CommunityRosterModel, row: int, name: string): bool =
  model.value(row, name).boolVal

proc snapshot(clock: uint64, members: varargs[RosterMember]): RosterSnapshot =
  result.clock = clock
  for m in members:
    result.members.add m

proc loadSorted(model: CommunityRosterModel, fake: FakeSources, snap: RosterSnapshot) =
  ## Loads the snapshot sorted as the load worker would, by the fakes' current order inputs.
  var sorted = snap
  var inputs: RosterOrderInputs
  for pubKey, status in fake.statuses.pairs:
    if status == OnlineStatus.Online:
      inputs.online.add pubKey
  for pubKey, contact in fake.contacts.pairs:
    if contact.known:
      inputs.names[pubKey] = contact.names
  sortRoster(sorted, inputs)
  model.load(sorted)

suite "community roster model":
  setup:
    let spy = newQtModelSpy()
    spy.enable()
    let fake = FakeSources()
    let model = newCommunityRosterModel(fake.lookups(), communityId)

  teardown:
    spy.disable()

  test "the snapshot goes in with one reset":
    var snap = snapshot(10, member(keyA, "alice"), member(keyB, alias = "Brave Cat"), member(keyC, "me"))
    snap.channels[gatedUuid] = @[ChannelMember(key: raw(keyA), role: ChannelRole.Viewer)]
    model.loadSorted(fake, snap)
    check model.rowCount() == 3
    check model.getCount() == 3
    check model.isLoaded()
    check spy.countResets() == 1
    check spy.countInserts() == 0
    check model.hasMember(keyB)
    check not model.hasMember("0x04ff")
    check model.isGatedChannel(gatedChatId)
    check model.channelMembers(gatedChatId) == @[keyA]

  test "gated channels are addressed by their full chat id":
    var snap = snapshot(10, member(keyA), member(keyB))
    snap.channels[gatedUuid] = @[ChannelMember(key: raw(keyA))]
    var changed: seq[string]
    model.onChannelMembersChanged(proc(chatId: string) = changed.add chatId)
    model.loadSorted(fake, snap)
    check model.isGatedChannel(gatedChatId)
    check not model.isGatedChannel(communityId & "0b6f3e1c-0d55-4c38-9c7e-1f1d2a3b4c5d")
    check parseJson(model.getChannelMemberKeys(gatedChatId)) == %*[keyA]
    check changed == @[gatedChatId]
    changed = @[]
    model.applyDelta(RosterDelta(clock: 11, channels: @[
      ChannelMembersDelta(chatId: gatedUuid, added: @[ChannelMember(key: raw(keyB), role: ChannelRole.Viewer)])]))
    check changed == @[gatedChatId]
    check model.channelRole(gatedChatId, keyB) == ChannelRole.Viewer
    check model.channelMembers(gatedChatId).len == 2

  test "roles read the entry, the contacts cache and the online status table":
    fake.contacts[keyA] = RosterContact(isContact: true, localNickname: "Ali",
      icon: "https://localhost:1/contactImages?publicKey=a", trustStatus: TrustStatus.Trusted,
      contactRequest: ContactRequest.Mutual)
    fake.statuses[keyA] = OnlineStatus.Online
    model.loadSorted(fake, snapshot(10, member(keyA, "alice", role = MemberRole.Admin), member(keyB, alias = "Brave Cat"),
      member(keyC, "me")))
    check model.str(0, "pubKey") == keyA
    check model.str(0, "compressedPubKey") == compressedA
    check model.str(0, "displayName") == "alice"
    check model.str(0, "localNickname") == "Ali"
    check model.str(0, "preferredDisplayName") == "Ali"
    check not model.flag(0, "usesDefaultName")
    check model.str(0, "icon") == "https://localhost:1/contactImages?publicKey=a"
    check model.num(0, "colorId") == 4
    check model.num(0, "onlineStatus") == OnlineStatus.Online.int
    check model.flag(0, "isContact")
    check model.flag(0, "isVerified")
    check not model.flag(0, "isUntrustworthy")
    check model.num(0, "trustStatus") == TrustStatus.Trusted.int
    check model.num(0, "contactRequest") == ContactRequest.Mutual.int
    check model.num(0, "memberRole") == MemberRole.Admin.int
    check model.flag(0, "joined")
    check model.num(0, "membershipRequestState") == MembershipRequestState.Accepted.int
    check not model.flag(0, "isCurrentUser")

    check model.str(1, "alias") == "Brave Cat"
    check model.str(1, "preferredDisplayName") == "Brave Cat"
    check model.flag(1, "usesDefaultName")
    check not model.flag(1, "isContact")
    check model.num(1, "onlineStatus") == OnlineStatus.Inactive.int

    check model.flag(2, "isCurrentUser")

  test "an unverified ENS name is not preferred":
    var m = member(keyA, "alice")
    m.ensName = "alice.eth"
    model.loadSorted(fake, snapshot(1, m))
    check model.str(0, "preferredDisplayName") == "alice"
    m.ensVerified = true
    model.applyDelta(RosterDelta(clock: 2, modified: @[m]))
    check model.str(0, "preferredDisplayName") == "alice.eth"

  test "emojiHash is not a list role":
    for _, name in model.roleNames().pairs:
      check name != "emojiHash"

  test "each delta is one insert, remove or dataChanged":
    model.loadSorted(fake, snapshot(10, member(keyA, "alice"), member(keyB, "bob")))
    spy.clear()

    model.applyDelta(RosterDelta(clock: 11, added: @[member(keyC, "carol")]))
    check spy.countInserts() == 1
    check spy.getInserts()[0].first == 2
    check model.rowCount() == 3
    spy.clear()

    model.applyDelta(RosterDelta(clock: 12, modified: @[member(keyB, "bobby", role = MemberRole.TokenMaster)]))
    check spy.countDataChanged() == 1
    check spy.countInserts() == 0
    check model.str(1, "displayName") == "bobby"
    check model.num(1, "memberRole") == MemberRole.TokenMaster.int
    spy.clear()

    model.applyDelta(RosterDelta(clock: 13, removed: @[raw(keyA)]))
    check spy.countRemoves() == 1
    check model.rowCount() == 2
    check not model.hasMember(keyA)
    # rows after the removed one keep resolving
    check model.str(0, "pubKey") == keyB
    check model.str(1, "pubKey") == keyC
    check spy.countResets() == 0

  test "an added member already in the roster is updated in place":
    model.loadSorted(fake, snapshot(10, member(keyA, "alice")))
    spy.clear()
    model.applyDelta(RosterDelta(clock: 11, added: @[member(keyA, "alicia")]))
    check spy.countInserts() == 0
    check spy.countDataChanged() == 1
    check model.str(0, "displayName") == "alicia"

  test "removing an unknown member signals nothing":
    model.loadSorted(fake, snapshot(10, member(keyA, "alice")))
    spy.clear()
    model.applyDelta(RosterDelta(clock: 11, removed: @[raw(keyB)]))
    check spy.calls.len == 0

  test "gated-channel member sets follow channel deltas":
    var snap = snapshot(10, member(keyA), member(keyB))
    snap.channels[gatedUuid] = @[ChannelMember(key: raw(keyA), role: ChannelRole.Poster)]
    model.loadSorted(fake, snap)
    var changed: seq[string]
    model.onChannelMembersChanged(proc(chatId: string) = changed.add chatId)
    spy.clear()
    model.applyDelta(RosterDelta(clock: 11, channels: @[
      ChannelMembersDelta(chatId: gatedUuid, added: @[ChannelMember(key: raw(keyB), role: ChannelRole.Viewer)],
        removed: @[raw(keyA)])]))
    check model.channelMembers(gatedChatId) == @[keyB]
    check model.channelRole(gatedChatId, keyB) == ChannelRole.Viewer
    check changed == @[gatedChatId]
    check spy.calls.len == 0
    # every member leaving a gated channel keeps it gated, with nobody in it
    model.applyDelta(RosterDelta(clock: 12, channels: @[ChannelMembersDelta(chatId: gatedUuid, removed: @[raw(keyB)])]))
    check model.isGatedChannel(gatedChatId)
    check model.channelMembers(gatedChatId).len == 0
    check parseJson(model.getChannelMemberKeys(gatedChatId)) == %*[]

  test "gated channel filter includes the owner exactly once":
    var owner = member(keyA)
    owner.role = MemberRole.Owner
    var snap = snapshot(10, owner, member(keyB), member(keyC))
    snap.channels[gatedUuid] = @[ChannelMember(key: raw(keyB))]
    model.loadSorted(fake, snap)
    check parseJson(model.getChannelMemberKeys(gatedChatId)) == %*[keyB, keyA]
    check not model.isGatedChannel(generalChatId)
    check parseJson(model.getChannelMemberKeys(generalChatId)) == %*[]
    check model.rowCount() == 3

    model.applyDelta(RosterDelta(clock: 11, channels: @[
      ChannelMembersDelta(chatId: gatedUuid, added: @[ChannelMember(key: raw(keyA))])]))
    let listed = parseJson(model.getChannelMemberKeys(gatedChatId))
    check listed.len == 2
    check %keyA in listed
    check %keyB in listed

    var newOwner = member(keyC)
    newOwner.role = MemberRole.Owner
    model.applyDelta(RosterDelta(clock: 12, modified: @[member(keyA), newOwner], channels: @[
      ChannelMembersDelta(chatId: gatedUuid, removed: @[raw(keyA)])]))
    check parseJson(model.getChannelMemberKeys(gatedChatId)) == %*[keyB, keyC]

  test "a member delta on a channel the snapshot did not gate leaves it ungated":
    # status-go adds joiners and promoted members to every unpermissioned channel too
    var snap = snapshot(10, member(keyA), member(keyB))
    snap.channels[gatedUuid] = @[ChannelMember(key: raw(keyA))]
    model.loadSorted(fake, snap)
    var changed: seq[string]
    model.onChannelMembersChanged(proc(chatId: string) = changed.add chatId)
    model.applyDelta(RosterDelta(clock: 11, channels: @[
      ChannelMembersDelta(chatId: generalUuid, added: @[ChannelMember(key: raw(keyB))])]))
    check not model.isGatedChannel(generalChatId)
    check model.channelMembers(generalChatId).len == 0
    check changed.len == 0

  test "a reloaded snapshot resets the rows and regates the channels":
    var snap = snapshot(10, member(keyA, "alice"), member(keyB, "bob"))
    snap.channels[gatedUuid] = @[ChannelMember(key: raw(keyA))]
    model.loadSorted(fake, snap)
    model.setMembershipState(keyA, MembershipRequestState.Banned)
    model.setAirdropAddress(keyA, "0xa1")
    model.setMembershipState(keyB, MembershipRequestState.BannedPending)
    var changed: seq[string]
    model.onChannelMembersChanged(proc(chatId: string) = changed.add chatId)
    spy.clear()
    # the permission moved from gatedChatId to generalChatId; alice left, carol joined
    var reloaded = snapshot(20, member(keyB, "bobby"), member(keyC, "carol"))
    reloaded.channels[generalUuid] = @[ChannelMember(key: raw(keyB), role: ChannelRole.Viewer)]
    model.loadSorted(fake, reloaded)
    check spy.countResets() == 1
    check spy.countRemoves() == 0
    check spy.countInserts() == 0
    check spy.countMoves() == 0
    check model.isLoaded()
    check model.rowCount() == 2
    check not model.hasMember(keyA)
    check model.str(model.rowOfKey(keyB), "displayName") == "bobby"
    check model.num(model.rowOfKey(keyB), "membershipRequestState") == MembershipRequestState.BannedPending.int
    check model.hasMember(keyC)
    check not model.isGatedChannel(gatedChatId)
    check model.isGatedChannel(generalChatId)
    check model.channelMembers(generalChatId) == @[keyB]
    check gatedChatId in changed
    check generalChatId in changed
    # alice's overlays went with her row
    model.applyDelta(RosterDelta(clock: 21, added: @[member(keyA, "alice")]))
    check model.num(model.rowOfKey(keyA), "membershipRequestState") == MembershipRequestState.Accepted.int
    check model.str(model.rowOfKey(keyA), "airdropAddress") == ""

  test "contact and online status changes refresh only that row":
    model.loadSorted(fake, snapshot(10, member(keyA, "alice"), member(keyB, "bob")))
    spy.clear()
    fake.contacts[keyB] = RosterContact(localNickname: "B")
    model.contactChanged(keyB)
    check spy.countDataChanged() == 1
    check spy.calls[0].topLeft == 1
    check model.str(1, "preferredDisplayName") == "B"
    spy.clear()
    model.contactChanged("0x04unknown")
    check spy.calls.len == 0
    model.onlineStatusChanged(keyA)
    check spy.countDataChanged() == 1
    check spy.calls[0].topLeft == 0

  test "avatars come from the media server unless the contacts cache has one":
    fake.mediaPort = 4000
    var a = member(keyA, "alice")
    a.thumbnailImageClock = 9
    var b = member(keyB, "bob")
    b.thumbnailImageClock = 5
    model.loadSorted(fake, snapshot(10, a, b, member(keyC, "no image")))
    fake.contacts[keyB] = RosterContact(icon: "cached-b")
    check model.str(0, "icon") == "img:4000:" & keyA & ":9"
    check model.str(1, "icon") == "cached-b"
    check model.str(2, "icon") == ""

  test "a media server restart refreshes every icon with one dataChanged":
    model.loadSorted(fake, snapshot(10, member(keyA), member(keyB)))
    spy.clear()
    model.iconsChanged()
    check spy.countDataChanged() == 1
    check spy.calls[0].topLeft == 0
    check spy.calls[0].bottomRight == 1
    spy.clear()
    model.clear()
    spy.clear()
    model.iconsChanged()
    check spy.calls.len == 0

  test "admin overlays: membership state and airdrop address":
    model.loadSorted(fake, snapshot(10, member(keyA, "alice")))
    spy.clear()
    model.setMembershipState(keyA, MembershipRequestState.BannedPending)
    model.setAirdropAddress(keyA, "0xabc")
    check spy.countDataChanged() == 2
    check model.num(0, "membershipRequestState") == MembershipRequestState.BannedPending.int
    check model.str(0, "airdropAddress") == "0xabc"

  test "admin overlays set before the load apply to the loaded rows":
    spy.clear()
    model.setMembershipState(keyA, MembershipRequestState.KickedPending)
    model.setAirdropAddress(keyA, "0xabc")
    check spy.calls.len == 0
    model.loadSorted(fake, snapshot(10, member(keyA, "alice")))
    check model.num(0, "membershipRequestState") == MembershipRequestState.KickedPending.int
    check model.str(0, "airdropAddress") == "0xabc"

  test "a release keeps the admin overlays":
    model.loadSorted(fake, snapshot(10, member(keyA, "alice")))
    model.setMembershipState(keyA, MembershipRequestState.BannedPending)
    model.setAirdropAddress(keyA, "0xabc")
    model.clear()
    model.loadSorted(fake, snapshot(11, member(keyA, "alice")))
    check model.num(0, "membershipRequestState") == MembershipRequestState.BannedPending.int
    check model.str(0, "airdropAddress") == "0xabc"

  test "membership states are replaced as a set, one dataChanged per changed row":
    model.loadSorted(fake, snapshot(10, member(keyA), member(keyB), member(keyC)))
    model.setMembershipStates({keyA: MembershipRequestState.BannedPending}.toTable)
    spy.clear()
    model.setMembershipStates({keyB: MembershipRequestState.KickedPending}.toTable)
    check spy.countDataChanged() == 2
    check model.num(0, "membershipRequestState") == MembershipRequestState.Accepted.int
    check model.num(1, "membershipRequestState") == MembershipRequestState.KickedPending.int
    check model.num(2, "membershipRequestState") == MembershipRequestState.Accepted.int

  test "a requester's airdrop address goes when the request is declined or cancelled":
    model.setAirdropAddress(keyA, "0xaaa")
    model.setAirdropAddress(keyB, "0xbbb")
    model.setAirdropAddress(keyC, "0xccc")
    model.setMembershipState(keyA, MembershipRequestState.Declined)
    model.setMembershipStates({keyB: MembershipRequestState.Declined}.toTable)
    model.setMembershipState(keyC, MembershipRequestState.Canceled)
    # they join after all: an address shared then would be set again
    model.loadSorted(fake, snapshot(10, member(keyA), member(keyB), member(keyC)))
    for row in 0 ..< 3:
      check model.str(row, "airdropAddress") == ""
      check model.num(row, "membershipRequestState") == MembershipRequestState.Accepted.int

  test "a pending request keeps its airdrop address":
    model.setAirdropAddress(keyA, "0xaaa")
    model.setMembershipState(keyA, MembershipRequestState.Pending)
    model.setMembershipState(keyA, MembershipRequestState.DeclinedPending)
    model.loadSorted(fake, snapshot(10, member(keyA)))
    check model.str(0, "airdropAddress") == "0xaaa"

  test "release drops every row without a reset":
    var snap = snapshot(10, member(keyA), member(keyB))
    snap.channels[gatedUuid] = @[ChannelMember(key: raw(keyA))]
    model.loadSorted(fake, snap)
    spy.clear()
    model.clear()
    check model.rowCount() == 0
    check not model.isLoaded()
    check not model.isGatedChannel(gatedChatId)
    check spy.countRemoves() == 1
    check spy.countResets() == 0
    # clearing an empty roster signals nothing
    spy.clear()
    model.clear()
    check spy.calls.len == 0

# Canonical member order (CONTEXT.md): online first, then case-folded preferred
# display name, then key; kept with single-row inserts and moves, never resets.
suite "community roster canonical order":
  setup:
    let spy = newQtModelSpy()
    spy.enable()
    let fake = FakeSources()
    let model = newCommunityRosterModel(fake.lookups(), communityId)

  teardown:
    spy.disable()

  proc orderedKeys(model: CommunityRosterModel): seq[string] =
    for row in 0 ..< model.rowCount():
      result.add model.str(row, "pubKey")

  proc indexConsistent(model: CommunityRosterModel): bool =
    for row in 0 ..< model.rowCount():
      if model.rowOfMember(model.str(row, "pubKey")) != row:
        return false
    true

  test "a snapshot sorted on the worker goes in as it is":
    var snap = snapshot(10, member(keyA, "bob"), member(keyB, "alice"))
    var inputs: RosterOrderInputs
    inputs.online = @[keyA]
    sortRoster(snap, inputs)
    model.load(snap)
    check model.orderedKeys == @[keyA, keyB]
    check model.indexConsistent
    check spy.countResets() == 1
    check spy.countMoves() == 0

  test "an added member is inserted at its sorted position":
    model.loadSorted(fake, snapshot(10, member(keyA, "alice"), member(keyB, "charlie")))
    spy.clear()
    model.applyDelta(RosterDelta(clock: 11, added: @[member(keyC, "bob")]))
    check model.orderedKeys == @[keyA, keyC, keyB]
    check model.indexConsistent
    check spy.countInserts() == 1
    check spy.getInserts()[0].first == 1
    check spy.countResets() == 0

  test "a rename moves the row, not a reset":
    model.loadSorted(fake, snapshot(10, member(keyA, "alice"), member(keyB, "bob"), member(keyC, "carol")))
    spy.clear()
    model.applyDelta(RosterDelta(clock: 11, modified: @[member(keyA, "zoe")]))
    check model.orderedKeys == @[keyB, keyC, keyA]
    check model.indexConsistent
    check spy.countResets() == 0
    check spy.countInserts() == 0
    check spy.countRemoves() == 0
    let moves = spy.getMoves()
    check moves.len == 1
    check moves[0].sourceFirst == 0
    check moves[0].sourceLast == 0
    check moves[0].destChild == 3
    check model.str(2, "displayName") == "zoe"

  test "going online moves the row into the online group":
    model.loadSorted(fake, snapshot(10, member(keyA, "alice"), member(keyB, "bob"), member(keyC, "carol")))
    spy.clear()
    fake.statuses[keyC] = OnlineStatus.Online
    model.onlineStatusChanged(keyC)
    check model.orderedKeys == @[keyC, keyA, keyB]
    check model.indexConsistent
    let moves = spy.getMoves()
    check moves.len == 1
    check moves[0].sourceFirst == 2
    check moves[0].destChild == 0
    check spy.countResets() == 0

  test "a nickname from the contacts cache moves the row":
    model.loadSorted(fake, snapshot(10, member(keyA, "alice"), member(keyB, "bob"), member(keyC, "carol")))
    spy.clear()
    fake.contacts[keyC] = RosterContact(localNickname: "Aaron")
    model.contactChanged(keyC)
    check model.orderedKeys == @[keyC, keyA, keyB]
    check model.indexConsistent
    check spy.countMoves() == 1
    check model.str(0, "preferredDisplayName") == "Aaron"

  test "a change outside the order does not move":
    model.loadSorted(fake, snapshot(10, member(keyA, "alice"), member(keyB, "bob")))
    spy.clear()
    fake.contacts[keyB] = RosterContact(icon: "icon")
    model.contactChanged(keyB)
    model.applyDelta(RosterDelta(clock: 11, modified: @[member(keyA, "alice", role = MemberRole.Admin)]))
    check spy.countMoves() == 0
    check model.orderedKeys == @[keyA, keyB]

  test "removals keep the key to row table consistent":
    model.loadSorted(fake, snapshot(10, member(keyA, "alice"), member(keyB, "bob"), member(keyC, "carol")))
    model.applyDelta(RosterDelta(clock: 11, modified: @[member(keyA, "zoe")]))
    model.applyDelta(RosterDelta(clock: 12, removed: @[raw(keyB)]))
    check model.orderedKeys == @[keyC, keyA]
    check model.indexConsistent

  test "a reloaded snapshot resets the loaded roster to its sorted contents":
    model.loadSorted(fake, snapshot(10, member(keyA, "alice"), member(keyB, "bob"), member(keyC, "carol")))
    spy.clear()
    model.loadSorted(fake, snapshot(20, member(keyA, "zoe"), member(keyB, "bob"), member(keyD, "aaron")))
    check model.orderedKeys == @[keyD, keyB, keyA]
    check model.indexConsistent
    check model.getCount() == 3
    check not model.hasMember(keyC)
    check model.str(model.rowOfKey(keyA), "displayName") == "zoe"
    check spy.countResets() == 1
    check spy.countMoves() == 0
    check spy.countInserts() == 0
    check spy.countRemoves() == 0

  test "a status change during the load moves the row right after the load":
    # the worker sorted with the inputs captured when the load started
    model.captureOrderChanges()
    var snap = snapshot(10, member(keyA, "alice"), member(keyB, "bob"), member(keyC, "carol"))
    sortRoster(snap, RosterOrderInputs())
    fake.statuses[keyC] = OnlineStatus.Online
    model.onlineStatusChanged(keyC)
    model.load(snap)
    check model.orderedKeys == @[keyC, keyA, keyB]
    check model.indexConsistent
    check spy.countResets() == 1
    check spy.countInserts() == 0
    check spy.countMoves() == 1

  test "a nickname set during a reload moves a kept row right after the load":
    model.loadSorted(fake, snapshot(10, member(keyA, "alice"), member(keyB, "bob"), member(keyC, "carol")))
    model.captureOrderChanges()
    var snap = snapshot(20, member(keyA, "alice"), member(keyB, "bob"), member(keyC, "carol"))
    sortRoster(snap, RosterOrderInputs())
    fake.contacts[keyC] = RosterContact(localNickname: "Aaron")
    model.contactChanged(keyC)
    spy.clear()
    model.load(snap)
    check model.orderedKeys == @[keyC, keyA, keyB]
    check model.indexConsistent
    check spy.countResets() == 1
    check spy.countMoves() == 1

  test "the load ends the capture":
    model.captureOrderChanges()
    model.loadSorted(fake, snapshot(10, member(keyA, "alice"), member(keyB, "bob")))
    fake.statuses[keyC] = OnlineStatus.Online
    model.onlineStatusChanged(keyC)
    # a reload whose inputs were captured after the change would sort carol first
    var snap = snapshot(20, member(keyA, "alice"), member(keyB, "bob"), member(keyC, "carol"))
    sortRoster(snap, RosterOrderInputs())
    spy.clear()
    model.load(snap)
    check spy.countMoves() == 0
    check model.orderedKeys == @[keyA, keyB, keyC]

  test "a drop after a failed reload empties the roster and ends the capture":
    model.loadSorted(fake, snapshot(10, member(keyA, "alice"), member(keyB, "bob")))
    model.captureOrderChanges()
    fake.statuses[keyB] = OnlineStatus.Online
    model.onlineStatusChanged(keyB)
    # the reload failed and the holders dropped the roster
    model.clear()
    check model.rowCount() == 0
    var snap = snapshot(20, member(keyA, "alice"), member(keyB, "bob"))
    sortRoster(snap, RosterOrderInputs())
    spy.clear()
    model.load(snap)
    check spy.countMoves() == 0
    check model.orderedKeys == @[keyA, keyB]


  test "an own-profile rename moves the self row":
    # keyC is the logged-in user
    model.loadSorted(fake, snapshot(10, member(keyA, "alice"), member(keyB, "bob"), member(keyC, "carol")))
    spy.clear()
    fake.contacts[keyC] = RosterContact(known: true, displayName: "aaron")
    model.contactChanged(keyC)
    check model.orderedKeys == @[keyC, keyA, keyB]
    check model.indexConsistent
    check spy.countMoves() == 1
    check spy.countResets() == 0

  test "a known contact's cleared names win over the entry's":
    var bob = member(keyB, "bob", alias = "Brave Cat")
    bob.ensName = "bob.eth"
    bob.ensVerified = true
    var carol = member(keyC, "carol", alias = "Cool Cat")
    carol.ensName = "carol.eth"
    carol.ensVerified = true
    var dave = member(keyD, "dave")
    dave.ensName = "dave.eth"
    dave.ensVerified = true
    fake.contacts[keyB] = RosterContact(known: true, displayName: "bob", alias: "Brave Cat")
    # keyC is the logged-in user, who cleared their display name and ENS name
    fake.contacts[keyC] = RosterContact(known: true, alias: "Cool Cat")
    model.loadSorted(fake, snapshot(10, bob, carol, dave))
    let rowB = model.rowOfKey(keyB)
    check model.str(rowB, "ensName") == ""
    check not model.flag(rowB, "isEnsVerified")
    check model.str(rowB, "preferredDisplayName") == "bob"
    let rowC = model.rowOfKey(keyC)
    check model.str(rowC, "displayName") == ""
    check model.str(rowC, "ensName") == ""
    check model.str(rowC, "preferredDisplayName") == "Cool Cat"
    check model.flag(rowC, "usesDefaultName")
    # a member the contacts cache does not hold keeps the entry's names
    let rowD = model.rowOfKey(keyD)
    check model.str(rowD, "ensName") == "dave.eth"
    check model.str(rowD, "preferredDisplayName") == "dave.eth"
    check model.orderedKeys == @[keyB, keyC, keyD]

  # ContactsService.getContactDetails caches an uncached key as id + generated alias
  proc placeholder(hex, alias: string): RosterContact =
    toRosterContact(ContactDetails(dto: ContactsDto(id: hex, alias: alias)))

  proc fromStatusGo(dto: ContactsDto, icon = ""): RosterContact =
    toRosterContact(ContactDetails(dto: dto, icon: icon, fromStatusGo: true))

  test "a contacts-cache placeholder does not hide the entry's display name":
    fake.contacts[keyA] = placeholder(keyA, "Zany Mammoth Hare")
    model.loadSorted(fake, snapshot(10, member(keyA, "alice", alias = "Zany Mammoth Hare"),
      member(keyB, "bob", alias = "Brave Cat")))
    check model.orderedKeys == @[keyA, keyB]
    check model.str(0, "preferredDisplayName") == "alice"
    check model.str(0, "displayName") == "alice"

  test "a presence update does not move a member with a placeholder":
    fake.contacts[keyA] = placeholder(keyA, "Zany Mammoth Hare")
    model.loadSorted(fake, snapshot(10, member(keyA, "alice", alias = "Zany Mammoth Hare"),
      member(keyB, "bob", alias = "Brave Cat")))
    spy.clear()
    model.onlineStatusChanged(keyA)
    check model.orderedKeys == @[keyA, keyB]
    check spy.countMoves() == 0

  test "a non-contact's profile change from status-go shows live and moves the row":
    fake.contacts[keyA] = fromStatusGo(ContactsDto(id: keyA, displayName: "alice", alias: "Zany Mammoth Hare"))
    model.loadSorted(fake, snapshot(10, member(keyA, "alice", alias = "Zany Mammoth Hare"),
      member(keyB, "bob", alias = "Brave Cat")))
    check model.orderedKeys == @[keyA, keyB]
    fake.contacts[keyA] = fromStatusGo(ContactsDto(id: keyA, displayName: "zara", alias: "Zany Mammoth Hare"),
      icon = "img:zara")
    spy.clear()
    model.contactChanged(keyA)
    check model.orderedKeys == @[keyB, keyA]
    check spy.countMoves() == 1
    let row = model.rowOfKey(keyA)
    check model.str(row, "displayName") == "zara"
    check model.str(row, "preferredDisplayName") == "zara"
    check model.str(row, "icon") == "img:zara"

  test "a placeholder replaced by a status-go record shows the record's names":
    fake.contacts[keyA] = placeholder(keyA, "Zany Mammoth Hare")
    model.loadSorted(fake, snapshot(10, member(keyA, "alice", alias = "Zany Mammoth Hare"),
      member(keyB, "bob", alias = "Brave Cat")))
    fake.contacts[keyA] = fromStatusGo(ContactsDto(id: keyA, displayName: "zara", alias: "Zany Mammoth Hare"))
    model.contactChanged(keyA)
    check model.orderedKeys == @[keyB, keyA]
    check model.str(model.rowOfKey(keyA), "preferredDisplayName") == "zara"

  test "a status-go record's cleared display name wins over the entry's":
    fake.contacts[keyA] = fromStatusGo(ContactsDto(id: keyA, alias: "Zany Mammoth Hare", added: true, hasAddedUs: true))
    model.loadSorted(fake, snapshot(10, member(keyA, "alice", alias = "Zany Mammoth Hare"),
      member(keyB, "bob", alias = "Brave Cat")))
    check model.str(model.rowOfKey(keyA), "preferredDisplayName") == "Zany Mammoth Hare"
    check model.orderedKeys == @[keyB, keyA]
