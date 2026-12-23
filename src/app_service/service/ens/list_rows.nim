import std/sequtils
import app_service/service/ens/dto/ens_username_dto
import app_service/service/ens/tx_update
import app_service/service/ens/utils
import app_service/service/transaction/dto

type EnsListRow* = object
  chainId*: int
  ensUsername*: string
  isPending*: bool

proc ensNameIsPending*(chainId: int, username: string, pending: seq[EnsUsernameDto]): bool {.gcsafe.} =
  let full = username.addDomain()
  pending.anyIt(it.chainId == chainId and it.username.addDomain() == full)

## Rows shown when ENS usernames open. A pending transaction marks its name
## pending, including a name that is already saved. Pending names gain the
## Status domain when they were stored without one.
proc rowsOnLoad*(saved, pending: seq[EnsUsernameDto]): seq[EnsListRow] =
  for dto in saved:
    result.add(EnsListRow(chainId: dto.chainId, ensUsername: dto.username, isPending: false))
  for dto in pending:
    let name = addDomain(dto.username)
    var updated = false
    for i in 0 ..< result.len:
      if result[i].chainId == dto.chainId and result[i].ensUsername == name:
        result[i].isPending = true
        updated = true
        break
    if not updated:
      result.add(EnsListRow(chainId: dto.chainId, ensUsername: name, isPending: true))

type
  EnsRowChangeKind* = enum
    EnsRowUnchanged
    EnsRowAddPending
    EnsRowMarkPending
    EnsRowRemove
    EnsRowUpdatePendingAndClearConnection
    EnsRowAdd
    EnsRowClearPendingAndRecheck

  EnsRowChange* = object
    kind*: EnsRowChangeKind
    isPending*: bool

## How the username row changes when a transaction is sent.
## A failed send and an unknown action leave the row alone.
proc rowChangeOnSent*(txType: PendingTransactionTypeDto, sendFailed: bool): EnsRowChange =
  if sendFailed:
    return
  case txType
  of RegisterENS, SetPubKey:
    return EnsRowChange(kind: EnsRowAddPending, isPending: true)
  of ReleaseENS:
    return EnsRowChange(kind: EnsRowMarkPending, isPending: true)
  else:
    return

## How the username row changes when a transaction confirms.
## A release removes the row. A register or connect clears the pending and
## not-connected marks, or adds the row when the list does not have it yet.
proc rowChangeOnConfirmed*(txType: PendingTransactionTypeDto, nameInList, stillPending: bool): EnsRowChange =
  if txType == ReleaseENS:
    return EnsRowChange(kind: EnsRowRemove)
  if nameInList:
    return EnsRowChange(kind: EnsRowUpdatePendingAndClearConnection, isPending: stillPending)
  return EnsRowChange(kind: EnsRowAdd, isPending: stillPending)

## How the username row changes when a transaction reverts.
## Another live transaction of the name leaves the row pending. An unresolved
## lookup waits. A kept name drops the pending mark and is checked again.
proc rowChangeOnReverted*(stillPending: bool, outcome: RevertOutcome): EnsRowChange =
  if stillPending:
    return
  case outcome
  of RevertKeepsRow:
    return EnsRowChange(kind: EnsRowClearPendingAndRecheck)
  of RevertRemovesRow:
    return EnsRowChange(kind: EnsRowRemove)
  of RevertUnresolved:
    return

## A connection result is shown only for a saved name, and only when the check
## started after the latest transaction of that name.
proc connectionResultApplies*(nameIsConfirmed, checkIsStale: bool): bool =
  nameIsConfirmed and not checkIsStale
