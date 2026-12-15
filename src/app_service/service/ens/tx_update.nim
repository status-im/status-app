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

proc makeKey*(username: string, chainId: int): string =
  return $username & "-" & $chainId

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

  for key, value in pending.pairs:
    if value.txHash == txHash:
      result.chainId = value.chainId
      result.username = value.username
      result.txType = value.txType
      pending.del(key)
      return

  result.txType = ensTxType(sendDetails)
  if result.txType == PendingTransactionTypeDto.Unknown or sendDetails.username.len == 0:
    return EnsTxUpdate(kind: EnsTxNone)
  result.chainId = chainId
  result.username = sendDetails.username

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
    let chainId = tx{"chainId"}.getInt
    result[makeKey(username, chainId)] = EnsUsernameDto(chainId: chainId, username: username,
      txHash: tx{"txHash"}.getStr, txType: txType)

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

## A reverted tx keeps its row when the name is still saved, when it was a
## release, or when the saved names could not be read.
proc revertKeepsRow*(txType: PendingTransactionTypeDto, chainId: int, username: string,
    saved: Option[seq[EnsUsernameDto]]): bool =
  if txType == ReleaseENS or saved.isNone:
    return true
  for dto in saved.get:
    if dto.chainId == chainId and dto.username == username:
      return true
  return false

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
