import app/modules/shared_models/model_utils
import nimqml, tables
import app_service/service/ens/connection

type Item* = object
  ensUsername*: string
  isPending*: bool
  chainId*: int
  notConnected*: bool
  reconnectAddress*: string
  reconnectNotOwner*: bool

type
  ModelRole {.pure.} = enum
    EnsUsername = UserRole + 1
    IsPending
    ChainId
    NotConnected
    ReconnectAddress
    ReconnectNotOwner

QtObject:
  type
    Model* = ref object of QAbstractListModel
      items: seq[Item]

  proc delete(self: Model)
  proc setup(self: Model)
  proc newModel*(): Model =
    new(result, delete)
    result.setup

  proc countChanged(self: Model) {.signal.}
  proc getCount(self: Model): int {.slot.} =
    self.items.len
  QtProperty[int] count:
    read = getCount
    notify = countChanged

  method rowCount(self: Model, index: QModelIndex = nil): int =
    return self.items.len

  method roleNames(self: Model): Table[int, string] =
    {
      ModelRole.EnsUsername.int:"ensUsername",
      ModelRole.IsPending.int:"isPending",
      ModelRole.ChainId.int:"chainId",
      ModelRole.NotConnected.int:"notConnected",
      ModelRole.ReconnectAddress.int:"reconnectAddress",
      ModelRole.ReconnectNotOwner.int:"reconnectNotOwner"
    }.toTable

  method data(self: Model, index: QModelIndex, role: int): QVariant =
    guardModelData(index, self.items.len, role, ModelRole)

    let item = self.items[index.row]

    let enumRole = role.ModelRole

    case enumRole:
    of ModelRole.EnsUsername:
      result = newQVariant(item.ensUsername)
    of ModelRole.IsPending:
      result = newQVariant(item.isPending)
    of ModelRole.ChainId:
      result = newQVariant(item.chainId)
    of ModelRole.NotConnected:
      result = newQVariant(item.notConnected)
    of ModelRole.ReconnectAddress:
      result = newQVariant(item.reconnectAddress)
    of ModelRole.ReconnectNotOwner:
      result = newQVariant(item.reconnectNotOwner)

  proc findIndex(self: Model, chainId: int, ensUsername: string): int =
    for i in 0 ..< self.items.len:
      let item = self.items[i]
      if (item.chainId == chainId and 
          item.ensUsername == ensUsername):
        return i
    return -1

  proc containsEnsUsername*(self: Model, chainId: int, ensUsername: string): bool =
    return self.findIndex(chainId, ensUsername) != -1

  proc addItem*(self: Model, item: Item) =
    if(self.containsEnsUsername(item.chainId, item.ensUsername)):
      return

    let parentModelIndex = newQModelIndex()
    defer: parentModelIndex.delete

    self.beginInsertRows(parentModelIndex, self.items.len, self.items.len)
    self.items.add(item)
    self.endInsertRows()
    self.countChanged()

  proc removeItemByEnsUsername*(self: Model, chainId: int, ensUsername: string) =
    let index = self.findIndex(chainId, ensUsername)
    if(index == -1):
      return

    let parentModelIndex = newQModelIndex()
    defer: parentModelIndex.delete

    self.beginRemoveRows(parentModelIndex, index, index)
    self.items.delete(index)
    self.endRemoveRows()
    self.countChanged()

  proc updatePendingStatus*(self: Model, chainId: int, ensUsername: string, pendingStatus: bool) =
    updateItemRolesAndNotify self.findIndex(chainId, ensUsername):
      updateRoleWithValue(isPending, pendingStatus)

  proc updateConnection*(self: Model, chainId: int, ensUsername: string, row: EnsConnectionRow) =
    updateItemRolesAndNotify self.findIndex(chainId, ensUsername):
      updateRoleWithValue(notConnected, row.notConnected)
      updateRoleWithValue(reconnectAddress, row.reconnectAddress)
      updateRoleWithValue(reconnectNotOwner, row.reconnectNotOwner)

  proc connectionRow*(self: Model, chainId: int, ensUsername: string): EnsConnectionRow =
    let index = self.findIndex(chainId, ensUsername)
    if index == -1:
      return
    return EnsConnectionRow(notConnected: self.items[index].notConnected,
      reconnectAddress: self.items[index].reconnectAddress,
      reconnectNotOwner: self.items[index].reconnectNotOwner)

  proc confirmedEnsUsernames*(self: Model, chainId: int): seq[string] =
    for item in self.items:
      if item.chainId == chainId and not item.isPending:
        result.add(item.ensUsername)

  proc delete(self: Model) =
    self.QAbstractListModel.delete

  proc setup(self: Model) =
    self.QAbstractListModel.setup
