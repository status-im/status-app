import std/[sequtils, strutils]

type
  EnsLookup* = object
    ok*: bool
    value*: string

  EnsConnectionState* = enum
    EnsConnectionUnknown
    EnsConnected
    EnsNotConnected

  EnsConnection* = object
    state*: EnsConnectionState
    reconnectAddress*: string

  EnsLookupProc* = proc(): EnsLookup {.gcsafe.}

  EnsConnectionRow* = object
    notConnected*: bool
    reconnectAddress*: string

proc checkEnsConnection*(myPublicKey: string, myAddresses: seq[string],
    publicKeyOf: EnsLookupProc, ownerOf: EnsLookupProc): EnsConnection {.gcsafe.} =
  let publicKey = publicKeyOf()
  if not publicKey.ok:
    let owner = ownerOf()
    if owner.ok and owner.value.len == 0:
      result.state = EnsNotConnected
    return
  if publicKey.value == myPublicKey:
    return EnsConnection(state: EnsConnected)
  let owner = ownerOf()
  if not owner.ok:
    return
  result.state = EnsNotConnected
  if owner.value.len > 0 and myAddresses.anyIt(cmpIgnoreCase(it, owner.value) == 0):
    result.reconnectAddress = owner.value

proc mergeConnection*(old: EnsConnectionRow, checked: EnsConnection): EnsConnectionRow =
  case checked.state
  of EnsConnectionUnknown:
    return old
  of EnsConnected:
    return EnsConnectionRow()
  of EnsNotConnected:
    return EnsConnectionRow(notConnected: true, reconnectAddress: checked.reconnectAddress)
