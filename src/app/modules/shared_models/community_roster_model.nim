## One community's member roster: a slim entry per member plus a key -> row
## table. Loaded on demand by one model reset; every delta after that is a
## single insert, remove, move or dataChanged. data() never calls the backend: it reads
## the entry, the contacts cache (through `RosterLookups.contact`) and the online
## status table. Rows keep the canonical member order (roster_order): views bind
## without sorting proxies.

import nimqml, std/[sets, tables, json, strutils]

import app_service/common/types
import app_service/service/community/dto/roster
import app_service/service/community/roster_order
import app_service/service/contacts/dto/contact_details
import user_item
import contacts_utils
import model_utils

export roster, user_item.ContactRequest

when defined(QT_MODEL_SPY):
  import ../shared/qt_model_spy

type
  ## Contacts-cache fields a member row shows; default (not known) for anyone
  ## the cache does not hold.
  RosterContact* = object
    known*: bool
    localNickname*: string
    displayName*: string
    ensName*: string
    ensVerified*: bool
    alias*: string
    icon*: string
    isContact*: bool
    isBlocked*: bool
    trustStatus*: TrustStatus
    contactRequest*: ContactRequest

  RosterLookups* = object
    myPubKey*: string
    contact*: proc(pubKey: string): RosterContact
    onlineStatus*: proc(pubKey: string): OnlineStatus
    contactImageUrl*: proc(pubKey: string, clock: uint64): string

  ModelRole {.pure.} = enum
    PubKey = UserRole + 1
    CompressedPubKey
    IsCurrentUser
    DisplayName
    PreferredDisplayName
    UsesDefaultName
    EnsName
    IsEnsVerified
    LocalNickname
    Alias
    Icon
    ColorId
    OnlineStatus
    IsContact
    IsVerified
    IsUntrustworthy
    TrustStatus
    IsBlocked
    ContactRequest
    MemberRole
    Joined
    RequestToJoinId
    RequestToJoinLoading
    DeclineRequestToJoinLoading
    AirdropAddress
    MembershipRequestState

const
  # roles whose value comes from the contacts cache
  ContactRoles = [ModelRole.DisplayName, ModelRole.PreferredDisplayName,
    ModelRole.UsesDefaultName, ModelRole.EnsName, ModelRole.IsEnsVerified,
    ModelRole.LocalNickname, ModelRole.Alias, ModelRole.Icon, ModelRole.IsContact,
    ModelRole.IsVerified, ModelRole.IsUntrustworthy, ModelRole.TrustStatus,
    ModelRole.IsBlocked, ModelRole.ContactRequest]

proc toRosterContact*(details: ContactDetails): RosterContact =
  ## Known only for a record status-go sent, contact or not: it is kept live
  ## by contact updates. A placeholder has no profile, so the entry's names apply.
  let dto = details.dto
  RosterContact(
    known: details.fromStatusGo,
    localNickname: dto.localNickname,
    displayName: dto.displayName,
    ensName: dto.name,
    ensVerified: dto.ensVerified,
    alias: dto.alias,
    icon: details.icon,
    isContact: dto.isContact,
    isBlocked: dto.isBlocked,
    trustStatus: dto.trustStatus,
    contactRequest: toContactStatus(dto.contactRequestState),
  )

proc names*(contact: RosterContact): RosterNames =
  RosterNames(known: contact.known, localNickname: contact.localNickname, displayName: contact.displayName,
    ensName: contact.ensName, ensVerified: contact.ensVerified, alias: contact.alias)

QtObject:
  type
    CommunityRosterModel* = ref object of QAbstractListModel
      lookups: RosterLookups
      communityId: string
      myKey: RawPubKey
      hasMyKey: bool
      members: seq[RosterMember]
      # one per member: its place in the canonical order
      sortKeys: seq[RosterSortKey]
      # order inputs that changed since the load worker captured them
      capturing: bool
      changedSinceCapture: HashSet[RawPubKey]
      rows: Table[RawPubKey, int]
      # keyed by channel uuid, as on the wire; the API speaks full chat ids
      channels: Table[string, Table[RawPubKey, ChannelRole]]
      # admin-only overlays, set by their owners; absent = Accepted / "". Kept
      # for members not (yet) in the roster: admin data may arrive before the load.
      membershipStates: Table[RawPubKey, MembershipRequestState]
      airdropAddresses: Table[RawPubKey, string]
      loaded: bool
      channelMembersChangedHandler: proc(chatId: string)

  proc delete(self: CommunityRosterModel)
  proc setup(self: CommunityRosterModel)
  proc newCommunityRosterModel*(lookups: RosterLookups, communityId: string): CommunityRosterModel =
    new(result, delete)
    result.lookups = lookups
    result.communityId = communityId
    result.hasMyKey = parseRawPubKey(lookups.myPubKey, result.myKey)
    result.setup

  proc countChanged*(self: CommunityRosterModel) {.signal.}
  proc loadedChanged*(self: CommunityRosterModel) {.signal.}
  proc channelMembersChanged*(self: CommunityRosterModel, chatId: string) {.signal.}
  proc ownerChanged*(self: CommunityRosterModel) {.signal.}

  proc getCount*(self: CommunityRosterModel): int {.slot.} =
    self.members.len

  QtProperty[int] count:
    read = getCount
    notify = countChanged

  proc isLoaded*(self: CommunityRosterModel): bool {.slot.} =
    self.loaded

  QtProperty[bool] loaded:
    read = isLoaded
    notify = loadedChanged

  method rowCount*(self: CommunityRosterModel, index: QModelIndex = nil): int =
    self.members.len

  method roleNames(self: CommunityRosterModel): Table[int, string] =
    {
      ModelRole.PubKey.int: "pubKey",
      ModelRole.CompressedPubKey.int: "compressedPubKey",
      ModelRole.IsCurrentUser.int: "isCurrentUser",
      ModelRole.DisplayName.int: "displayName",
      ModelRole.PreferredDisplayName.int: "preferredDisplayName",
      ModelRole.UsesDefaultName.int: "usesDefaultName",
      ModelRole.EnsName.int: "ensName",
      ModelRole.IsEnsVerified.int: "isEnsVerified",
      ModelRole.LocalNickname.int: "localNickname",
      ModelRole.Alias.int: "alias",
      ModelRole.Icon.int: "icon",
      ModelRole.ColorId.int: "colorId",
      ModelRole.OnlineStatus.int: "onlineStatus",
      ModelRole.IsContact.int: "isContact",
      ModelRole.IsVerified.int: "isVerified",
      ModelRole.IsUntrustworthy.int: "isUntrustworthy",
      ModelRole.TrustStatus.int: "trustStatus",
      ModelRole.IsBlocked.int: "isBlocked",
      ModelRole.ContactRequest.int: "contactRequest",
      ModelRole.MemberRole.int: "memberRole",
      ModelRole.Joined.int: "joined",
      ModelRole.RequestToJoinId.int: "requestToJoinId",
      ModelRole.RequestToJoinLoading.int: "requestToJoinLoading",
      ModelRole.DeclineRequestToJoinLoading.int: "declineRequestToJoinLoading",
      ModelRole.AirdropAddress.int: "airdropAddress",
      ModelRole.MembershipRequestState.int: "membershipRequestState",
    }.toTable

  method data(self: CommunityRosterModel, index: QModelIndex, role: int): QVariant =
    guardModelData(index, self.members.len, role, ModelRole)

    let enumRole = role.ModelRole
    template member: untyped = self.members[index.row]

    case enumRole
    of ModelRole.CompressedPubKey:
      return newQVariant(compressedPubKey(member.key))
    of ModelRole.IsCurrentUser:
      return newQVariant(self.hasMyKey and member.key == self.myKey)
    of ModelRole.ColorId:
      return newQVariant(member.colorId)
    of ModelRole.MemberRole:
      return newQVariant(member.role.int)
    of ModelRole.Joined:
      return newQVariant(true)
    of ModelRole.RequestToJoinId:
      return newQVariant("")
    of ModelRole.RequestToJoinLoading, ModelRole.DeclineRequestToJoinLoading:
      return newQVariant(false)
    of ModelRole.AirdropAddress:
      return newQVariant(self.airdropAddresses.getOrDefault(member.key))
    of ModelRole.MembershipRequestState:
      return newQVariant(self.membershipStates.getOrDefault(member.key,
        MembershipRequestState.Accepted).int)
    else:
      discard

    let pubKey = toPubKeyHex(member.key)
    case enumRole
    of ModelRole.PubKey:
      return newQVariant(pubKey)
    of ModelRole.OnlineStatus:
      return newQVariant(self.lookups.onlineStatus(pubKey).int)
    else:
      discard

    let contact = self.lookups.contact(pubKey)
    let isCurrentUser = self.hasMyKey and member.key == self.myKey
    let names = resolveNames(member, contact.names)

    case enumRole
    of ModelRole.DisplayName:
      newQVariant(names.displayName)
    of ModelRole.PreferredDisplayName:
      newQVariant(preferredName(names))
    of ModelRole.UsesDefaultName:
      newQVariant(resolveUsesDefaultName(names.localNickname,
        (if names.ensVerified: names.ensName else: ""), names.displayName))
    of ModelRole.EnsName:
      newQVariant(names.ensName)
    of ModelRole.IsEnsVerified:
      newQVariant(names.ensVerified)
    of ModelRole.LocalNickname:
      newQVariant(names.localNickname)
    of ModelRole.Alias:
      newQVariant(names.alias)
    of ModelRole.Icon:
      if contact.icon.len > 0 or self.lookups.contactImageUrl.isNil:
        newQVariant(contact.icon)
      else:
        newQVariant(self.lookups.contactImageUrl(pubKey, member.thumbnailImageClock))
    of ModelRole.IsContact:
      newQVariant(contact.isContact)
    of ModelRole.IsVerified:
      newQVariant(not isCurrentUser and contact.trustStatus == TrustStatus.Trusted)
    of ModelRole.IsUntrustworthy:
      newQVariant(not isCurrentUser and contact.trustStatus == TrustStatus.Untrustworthy)
    of ModelRole.TrustStatus:
      newQVariant(contact.trustStatus.int)
    of ModelRole.IsBlocked:
      newQVariant(contact.isBlocked)
    of ModelRole.ContactRequest:
      newQVariant(contact.contactRequest.int)
    else:
      nil

  proc notifyRow(self: CommunityRosterModel, row: int, roles: openArray[ModelRole]) =
    var intRoles = newSeqOfCap[int](roles.len)
    for role in roles:
      intRoles.add role.int
    when defined(QT_MODEL_SPY):
      recordDataChanged(row, row, intRoles)
    let modelIndex = self.createIndex(row, 0, nil)
    defer: modelIndex.delete
    self.dataChanged(modelIndex, modelIndex, intRoles)

  proc notifyRowAll(self: CommunityRosterModel, row: int) =
    when defined(QT_MODEL_SPY):
      recordDataChanged(row, row, @[])
    let modelIndex = self.createIndex(row, 0, nil)
    defer: modelIndex.delete
    self.dataChanged(modelIndex, modelIndex)

  proc rowOf(self: CommunityRosterModel, pubKey: string): int =
    var key: RawPubKey
    if not parseRawPubKey(pubKey, key):
      return -1
    self.rows.getOrDefault(key, -1)

  proc hasMember*(self: CommunityRosterModel, pubKey: string): bool {.slot.} =
    self.rowOf(pubKey) >= 0

  proc setLoaded(self: CommunityRosterModel, loaded: bool) =
    if self.loaded == loaded:
      return
    self.loaded = loaded
    self.loadedChanged()

  proc channelKey(self: CommunityRosterModel, chatId: string): string =
    ## A chat id is the community id followed by the channel uuid.
    if self.communityId.len > 0 and chatId.len > self.communityId.len and
        chatId.startsWith(self.communityId):
      chatId[self.communityId.len .. ^1]
    else:
      chatId

  proc emitChannelMembersChanged(self: CommunityRosterModel, channelUuid: string) =
    let chatId = self.communityId & channelUuid
    self.channelMembersChanged(chatId)
    if not self.channelMembersChangedHandler.isNil:
      self.channelMembersChangedHandler(chatId)

  proc clear*(self: CommunityRosterModel) =
    ## Drops the roster (idle or background release).
    self.capturing = false
    self.changedSinceCapture.clear()
    var droppedChannels: seq[string]
    for chatId in self.channels.keys:
      droppedChannels.add chatId
    self.channels.clear()
    if self.members.len > 0:
      let parentIndex = newQModelIndex()
      defer: parentIndex.delete
      when defined(QT_MODEL_SPY):
        recordBeginRemoveRows(0, self.members.len - 1)
      self.beginRemoveRows(parentIndex, 0, self.members.len - 1)
      self.members = @[]
      self.sortKeys = @[]
      self.rows.clear()
      self.endRemoveRows()
      when defined(QT_MODEL_SPY):
        recordEndRemoveRows()
      self.countChanged()
    for chatId in droppedChannels:
      self.emitChannelMembersChanged(chatId)
    self.setLoaded(false)

  proc sortKeyOf(self: CommunityRosterModel, member: RosterMember): RosterSortKey =
    let pubKey = toPubKeyHex(member.key)
    RosterSortKey(online: self.lookups.onlineStatus(pubKey) == OnlineStatus.Online,
      name: preferredName(member, self.lookups.contact(pubKey).names))

  proc sortedRow(self: CommunityRosterModel, key: RosterSortKey, memberKey: RawPubKey,
      skip = -1): int =
    ## Where a member goes among the other rows, which are sorted; `skip` is
    ## its own row when it already has one.
    var lo = 0
    var hi = self.members.len - (if skip >= 0: 1 else: 0)
    while lo < hi:
      let mid = (lo + hi) div 2
      let row = if skip >= 0 and mid >= skip: mid + 1 else: mid
      if cmpRosterOrder(self.sortKeys[row], self.members[row].key, key, memberKey) < 0:
        lo = mid + 1
      else:
        hi = mid
    lo

  proc reindexRows(self: CommunityRosterModel, first, last: int) =
    for row in first .. last:
      self.rows[self.members[row].key] = row

  proc reposition(self: CommunityRosterModel, row: int) =
    ## Moves a row whose sort key changed to its place, as one move.
    let dest = self.sortedRow(self.sortKeys[row], self.members[row].key, skip = row)
    if dest == row:
      return
    # Qt wants destinationChild in pre-move coordinates
    let destChild = if dest > row: dest + 1 else: dest
    let parentIndex = newQModelIndex()
    defer: parentIndex.delete
    when defined(QT_MODEL_SPY):
      recordBeginMoveRows(row, row, destChild)
    self.beginMoveRows(parentIndex, row, row, parentIndex, destChild)
    var member = move(self.members[row])
    var key = move(self.sortKeys[row])
    self.members.delete(row)
    self.sortKeys.delete(row)
    self.members.insert(move(member), dest)
    self.sortKeys.insert(move(key), dest)
    self.reindexRows(min(row, dest), max(row, dest))
    self.endMoveRows()
    when defined(QT_MODEL_SPY):
      recordEndMoveRows()

  proc resort(self: CommunityRosterModel, row: int) =
    let key = self.sortKeyOf(self.members[row])
    if key != self.sortKeys[row]:
      self.sortKeys[row] = key
      self.reposition(row)

  proc insertSorted(self: CommunityRosterModel, member: sink RosterMember, key: sink RosterSortKey) =
    let row = self.sortedRow(key, member.key)
    let parentIndex = newQModelIndex()
    defer: parentIndex.delete
    when defined(QT_MODEL_SPY):
      recordBeginInsertRows(row, row)
    self.beginInsertRows(parentIndex, row, row)
    self.members.insert(member, row)
    self.sortKeys.insert(key, row)
    self.reindexRows(row, self.members.len - 1)
    self.endInsertRows()
    when defined(QT_MODEL_SPY):
      recordEndInsertRows()
    self.countChanged()

  proc upsert(self: CommunityRosterModel, member: RosterMember) =
    let row = self.rows.getOrDefault(member.key, -1)
    if row >= 0:
      self.members[row] = member
      self.notifyRowAll(row)
      self.resort(row)
      return
    self.insertSorted(member, self.sortKeyOf(member))

  proc remove(self: CommunityRosterModel, key: RawPubKey) =
    let row = self.rows.getOrDefault(key, -1)
    if row < 0:
      return
    let parentIndex = newQModelIndex()
    defer: parentIndex.delete
    when defined(QT_MODEL_SPY):
      recordBeginRemoveRows(row, row)
    self.beginRemoveRows(parentIndex, row, row)
    self.members.delete(row)
    self.sortKeys.delete(row)
    self.rows.del(key)
    if row < self.members.len:
      self.reindexRows(row, self.members.len - 1)
    self.membershipStates.del(key)
    self.airdropAddresses.del(key)
    self.endRemoveRows()
    when defined(QT_MODEL_SPY):
      recordEndRemoveRows()
    self.countChanged()

  proc resetMembers(self: CommunityRosterModel, snapshot: var RosterSnapshot) =
    var rows = initTable[RawPubKey, int](snapshot.members.len)
    for i, member in snapshot.members:
      rows[member.key] = i
    let oldCount = self.members.len
    when defined(QT_MODEL_SPY):
      recordBeginResetModel()
    self.beginResetModel()
    for key in self.rows.keys:
      if not rows.hasKey(key):
        self.membershipStates.del(key)
        self.airdropAddresses.del(key)
    self.members = move(snapshot.members)
    self.sortKeys = move(snapshot.sortKeys)
    self.rows = move(rows)
    self.endResetModel()
    when defined(QT_MODEL_SPY):
      recordEndResetModel()
    if self.members.len != oldCount:
      self.countChanged()

  proc setChannels(self: CommunityRosterModel, channels: sink Table[string, seq[ChannelMember]]) =
    var changedChannels: seq[string]
    for chatId in self.channels.keys:
      if not channels.hasKey(chatId):
        changedChannels.add chatId
    self.channels.clear()
    for chatId, channelMembers in channels.pairs:
      var roles = initTable[RawPubKey, ChannelRole](channelMembers.len)
      for member in channelMembers:
        roles[member.key] = member.role
      self.channels[chatId] = roles
      changedChannels.add chatId
    for chatId in changedChannels:
      self.emitChannelMembersChanged(chatId)

  proc resortChangedDuringLoad(self: CommunityRosterModel) =
    # the worker sorted by inputs older than these changes
    for key in self.changedSinceCapture:
      let row = self.rows.getOrDefault(key, -1)
      if row >= 0:
        self.resort(row)
    self.capturing = false
    self.changedSinceCapture.clear()

  proc load*(self: CommunityRosterModel, snapshot: sink RosterSnapshot) =
    ## The full load, as one model reset; deltas go through applyDelta. The
    ## snapshot comes sorted by sortRoster, with sortKeys set and unique keys.
    self.resetMembers(snapshot)
    self.setChannels(move snapshot.channels)
    self.resortChangedDuringLoad()
    self.setLoaded(true)

  proc applyChannelDelta(self: CommunityRosterModel, delta: ChannelMembersDelta) =
    # gating comes from the snapshot only: status-go also adds members to
    # unpermissioned channels, and a permission change reloads the snapshot
    self.channels.withValue(delta.chatId, roles):
      for key in delta.removed:
        roles[].del(key)
      for member in delta.added:
        roles[][member.key] = member.role
      for member in delta.modified:
        roles[].withValue(member.key, role):
          role[] = member.role
    do:
      return
    self.emitChannelMembersChanged(delta.chatId)

  proc applyDelta*(self: CommunityRosterModel, delta: RosterDelta) =
    var ownerChanged = false
    for key in delta.removed:
      let row = self.rows.getOrDefault(key, -1)
      if row >= 0 and self.members[row].role == MemberRole.Owner:
        ownerChanged = true
      self.remove(key)
    for member in delta.added:
      if member.role == MemberRole.Owner:
        ownerChanged = true
      self.upsert(member)
    for member in delta.modified:
      let row = self.rows.getOrDefault(member.key, -1)
      if member.role == MemberRole.Owner or
          (row >= 0 and self.members[row].role == MemberRole.Owner):
        ownerChanged = true
      self.upsert(member)
    for channel in delta.channels:
      self.applyChannelDelta(channel)
    if ownerChanged:
      self.ownerChanged()

  proc iconsChanged*(self: CommunityRosterModel) =
    ## Media server restarted on a new port: every avatar URL changed.
    if self.members.len == 0:
      return
    let roles = @[ModelRole.Icon.int]
    when defined(QT_MODEL_SPY):
      recordDataChanged(0, self.members.len - 1, roles)
    let first = self.createIndex(0, 0, nil)
    let last = self.createIndex(self.members.len - 1, 0, nil)
    defer:
      first.delete
      last.delete
    self.dataChanged(first, last, roles)

  proc captureOrderChanges*(self: CommunityRosterModel) =
    ## The load worker is reading its order inputs now: contact and online
    ## status changes until the load are held and replayed as moves after it.
    self.capturing = true
    self.changedSinceCapture.clear()

  proc orderInputChanged(self: CommunityRosterModel, pubKey: string) =
    if not self.capturing:
      return
    var key: RawPubKey
    if parseRawPubKey(pubKey, key):
      self.changedSinceCapture.incl key

  proc contactChanged*(self: CommunityRosterModel, pubKey: string) =
    self.orderInputChanged(pubKey)
    let row = self.rowOf(pubKey)
    if row >= 0:
      self.notifyRow(row, ContactRoles)
      self.resort(row)

  proc onlineStatusChanged*(self: CommunityRosterModel, pubKey: string) =
    self.orderInputChanged(pubKey)
    let row = self.rowOf(pubKey)
    if row >= 0:
      self.notifyRow(row, [ModelRole.OnlineStatus])
      self.resort(row)

  when defined(QT_MODEL_SPY):
    proc rowOfMember*(self: CommunityRosterModel, pubKey: string): int =
      self.rowOf(pubKey)

  proc setMembershipState(self: CommunityRosterModel, key: RawPubKey, state: MembershipRequestState) =
    var roles: seq[ModelRole]
    # a requester who never joins has no row to take the address away with it
    if state in {MembershipRequestState.Declined, MembershipRequestState.Canceled} and
        self.airdropAddresses.hasKey(key):
      self.airdropAddresses.del(key)
      roles.add ModelRole.AirdropAddress
    # a closed request leaves nothing to show: a row is a member, so one declined earlier
    # has joined since
    let shown = if state in {MembershipRequestState.Declined, MembershipRequestState.Canceled}:
        MembershipRequestState.Accepted
      else:
        state
    if self.membershipStates.getOrDefault(key, MembershipRequestState.Accepted) != shown:
      if shown == MembershipRequestState.Accepted:
        self.membershipStates.del(key)
      else:
        self.membershipStates[key] = shown
      roles.add ModelRole.MembershipRequestState
    let row = self.rows.getOrDefault(key, -1)
    if row >= 0 and roles.len > 0:
      self.notifyRow(row, roles)

  proc setMembershipState*(self: CommunityRosterModel, pubKey: string, state: MembershipRequestState) =
    var key: RawPubKey
    if parseRawPubKey(pubKey, key):
      self.setMembershipState(key, state)

  proc setMembershipStates*(self: CommunityRosterModel, states: Table[string, MembershipRequestState]) =
    ## Replaces every membership state overlay; absent members are Accepted.
    var wanted = initTable[RawPubKey, MembershipRequestState](states.len)
    for pubKey, state in states.pairs:
      var key: RawPubKey
      if state != MembershipRequestState.Accepted and parseRawPubKey(pubKey, key):
        wanted[key] = state
    var stale: seq[RawPubKey]
    for key in self.membershipStates.keys:
      if not wanted.hasKey(key):
        stale.add key
    for key in stale:
      self.setMembershipState(key, MembershipRequestState.Accepted)
    for key, state in wanted.pairs:
      self.setMembershipState(key, state)

  proc setAirdropAddress*(self: CommunityRosterModel, pubKey: string, address: string) =
    var key: RawPubKey
    if not parseRawPubKey(pubKey, key):
      return
    if self.airdropAddresses.getOrDefault(key) == address:
      return
    if address.len == 0:
      self.airdropAddresses.del(key)
    else:
      self.airdropAddresses[key] = address
    let row = self.rows.getOrDefault(key, -1)
    if row >= 0:
      self.notifyRow(row, [ModelRole.AirdropAddress])

  proc onChannelMembersChanged*(self: CommunityRosterModel, handler: proc(chatId: string)) =
    ## Nim-side listener (the future key-set filter); QML uses the signal. Both get the
    ## full chat id.
    self.channelMembersChangedHandler = handler

  proc isGatedChannel*(self: CommunityRosterModel, chatId: string): bool {.slot.} =
    self.channels.hasKey(self.channelKey(chatId))

  proc channelMembers*(self: CommunityRosterModel, chatId: string): seq[string] =
    self.channels.withValue(self.channelKey(chatId), members):
      for key in members[].keys:
        result.add toPubKeyHex(key)

  proc channelRole*(self: CommunityRosterModel, chatId: string, pubKey: string): ChannelRole =
    var key: RawPubKey
    if not parseRawPubKey(pubKey, key):
      return ChannelRole.Poster
    self.channels.withValue(self.channelKey(chatId), members):
      return members[].getOrDefault(key, ChannelRole.Poster)

  proc getChannelMemberKeys*(self: CommunityRosterModel, chatId: string): string {.slot.} =
    ## Keys shown in a token-gated channel, including owners with implicit access.
    var keys: seq[string]
    self.channels.withValue(self.channelKey(chatId), members):
      keys = self.channelMembers(chatId)
      for member in self.members:
        if member.role == MemberRole.Owner and not members[].hasKey(member.key):
          keys.add toPubKeyHex(member.key)
    $(%keys)

  proc delete(self: CommunityRosterModel) =
    self.QAbstractListModel.delete

  proc setup(self: CommunityRosterModel) =
    self.QAbstractListModel.setup
