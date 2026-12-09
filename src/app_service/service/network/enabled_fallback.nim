import std/sequtils

proc chainIdsToReEnable*[T](networks: seq[T], isTest: bool): seq[int] =
  let active = networks.filterIt(it.isTest == isTest and it.isActive)
  if active.anyIt(it.isEnabled):
    return @[]
  return active.mapIt(it.chainId)
