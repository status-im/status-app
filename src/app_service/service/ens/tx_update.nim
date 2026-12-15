import std/[json, options, tables]
import app_service/service/transaction/dto
import app_service/service/transaction/router_transactions_dto
import dto/ens_username_dto

type
  EnsTxUpdateKind* = enum
    EnsTxNone
    EnsTxConfirmed
    EnsTxReverted

  EnsTxUpdate* = object
    kind*: EnsTxUpdateKind
    chainId*: int
    username*: string
    txType*: PendingTransactionTypeDto
    ## Another transaction of the same name and chain has not settled yet.
    stillPending*: bool

proc makeKey*(username: string, chainId: int): string =
  return $username & "-" & $chainId

proc makeTxKey*(chainId: int, txHash: string): string =
  return $chainId & "-" & txHash

proc trackEnsTx*(pending: var Table[string, EnsUsernameDto], dto: EnsUsernameDto) =
  pending[makeTxKey(dto.chainId, dto.txHash)] = dto

proc isPendingName*(pending: Table[string, EnsUsernameDto], chainId: int, username: string): bool =
  for dto in pending.values:
    if dto.chainId == chainId and dto.username == username:
      return true
  return false

## One entry per name and chain, however many of its transactions are pending.
proc pendingNames*(pending: Table[string, EnsUsernameDto]): seq[EnsUsernameDto] =
  for dto in pending.values:
    var listed = false
    for name in result:
      if name.chainId == dto.chainId and name.username == dto.username:
        listed = true
        break
    if not listed:
      result.add(dto)

proc ensTxType(sendType: int): PendingTransactionTypeDto =
  if sendType == ord(SendType.ENSRegister):
    return RegisterENS
  if sendType == ord(SendType.ENSSetPubKey):
    return SetPubKey
  if sendType == ord(SendType.ENSRelease):
    return ReleaseENS
  return PendingTransactionTypeDto.Unknown

proc ensTxType(sendDetails: SendDetailsDto): PendingTransactionTypeDto =
  if sendDetails.isNil:
    return PendingTransactionTypeDto.Unknown
  return ensTxType(sendDetails.sendType)

## Takes the ENS username a finished transaction was for out of the pending
## table, or reads it from the transaction's send details when the app no
## longer tracks it, e.g. after a restart.
proc takeEnsTxUpdate*(pending: var Table[string, EnsUsernameDto], chainId: int, txHash: string,
    status: string, sendDetails: SendDetailsDto): EnsTxUpdate =
  if status == TxStatusSuccess:
    result.kind = EnsTxConfirmed
  elif status == TxStatusFailed:
    result.kind = EnsTxReverted
  else:
    return

  let key = makeTxKey(chainId, txHash)
  if pending.hasKey(key):
    let value = pending[key]
    result.chainId = value.chainId
    result.username = value.username
    result.txType = value.txType
    pending.del(key)
  else:
    result.txType = ensTxType(sendDetails)
    if result.txType == PendingTransactionTypeDto.Unknown or sendDetails.username.len == 0:
      return EnsTxUpdate(kind: EnsTxNone)
    result.chainId = chainId
    result.username = sendDetails.username
  result.stillPending = pending.isPendingName(result.chainId, result.username)

## Builds the pending table from the ENS transactions status-go still tracks.
proc restorePendingEnsUsernames*(pending: JsonNode): Table[string, EnsUsernameDto] =
  result = initTable[string, EnsUsernameDto]()
  if pending.kind != JArray:
    return
  for tx in pending:
    let txType = ensTxType(tx{"sendType"}.getInt)
    let username = tx{"username"}.getStr
    if txType == PendingTransactionTypeDto.Unknown or username.len == 0:
      continue
    result.trackEnsTx(EnsUsernameDto(chainId: tx{"chainId"}.getInt, username: username,
      txHash: tx{"txHash"}.getStr, txType: txType))

## A confirmed register or connect becomes the preferred name when none is set,
## only for a name on the app's chain.
proc takesPreferredName*(preferredName: string, txChainId, appChainId: int): bool =
  return preferredName.len == 0 and txChainId == appChainId

## The preferred name after a confirmed release, by the rule status-go applies
## to it: a copy still saved on the active chain keeps it, otherwise the next
## name on the active chain, else the next on the tx's chain, if any. The released row in `saved` is skipped, as
## status-go may not have removed it yet. A failed lookup changes nothing.
proc preferredNameAfterRelease*(preferredName, released: string, txChainId, activeChainId: int,
    saved: Option[seq[EnsUsernameDto]]): string =
  if preferredName != released or saved.isNone:
    return preferredName
  for dto in saved.get:
    if dto.username == released and dto.chainId == activeChainId and dto.chainId != txChainId:
      return preferredName
  for chainId in [activeChainId, txChainId]:
    for dto in saved.get:
      if dto.chainId == chainId and not (dto.chainId == txChainId and dto.username == released):
        return dto.username
  return ""

type RevertOutcome* = enum
  RevertKeepsRow
  RevertRemovesRow
  ## The saved names could not be read, so it is not known yet.
  RevertUnresolved

## A reverted tx keeps its row when the name is still saved or when it was a
## release.
proc revertOutcome*(txType: PendingTransactionTypeDto, chainId: int, username: string,
    saved: Option[seq[EnsUsernameDto]]): RevertOutcome =
  if txType == ReleaseENS:
    return RevertKeepsRow
  if saved.isNone:
    return RevertUnresolved
  for dto in saved.get:
    if dto.chainId == chainId and dto.username == username:
      return RevertKeepsRow
  return RevertRemovesRow

type
  UnresolvedRevert* = object
    chainId*: int
    ensUsername*: string
    txType: PendingTransactionTypeDto

  DecidedRevert* = object
    chainId*: int
    ensUsername*: string
    outcome*: RevertOutcome

  ## Reverts waiting for a saved-names lookup that succeeds.
  UnresolvedReverts* = object
    items: seq[UnresolvedRevert]

proc len*(self: UnresolvedReverts): int =
  return self.items.len

proc forget*(self: var UnresolvedReverts, chainId: int, ensUsername: string) =
  var kept: seq[UnresolvedRevert]
  for item in self.items:
    if item.chainId != chainId or item.ensUsername != ensUsername:
      kept.add(item)
  self.items = kept

proc add*(self: var UnresolvedReverts, chainId: int, ensUsername: string, txType: PendingTransactionTypeDto) =
  self.forget(chainId, ensUsername)
  self.items.add(UnresolvedRevert(chainId: chainId, ensUsername: ensUsername, txType: txType))

proc resolve*(self: var UnresolvedReverts, saved: Option[seq[EnsUsernameDto]]): seq[DecidedRevert] =
  if saved.isNone:
    return
  for item in self.items:
    result.add(DecidedRevert(chainId: item.chainId, ensUsername: item.ensUsername,
      outcome: revertOutcome(item.txType, item.chainId, item.ensUsername, saved)))
  self.items = @[]

## Tells apart connection check results that a later transaction of the same
## name has made stale.
type ConnectionCheckGuard* = object
  generation: int
  lastTx: Table[string, int]

proc startCheck*(self: var ConnectionCheckGuard): int =
  inc self.generation
  return self.generation

proc noteTx*(self: var ConnectionCheckGuard, chainId: int, ensUsername: string) =
  inc self.generation
  self.lastTx[makeKey(ensUsername, chainId)] = self.generation

proc isStale*(self: ConnectionCheckGuard, checkGeneration: int, chainId: int, ensUsername: string): bool =
  return self.lastTx.getOrDefault(makeKey(ensUsername, chainId)) > checkGeneration
