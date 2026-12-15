import std/[strutils, unittest]
import app_service/service/ens/connection

const
  MyKey = "0x04aa"
  MyAddress = "0xAbC0000000000000000000000000000000000001"

var ownerLookedUp = false

proc answer(value: string): EnsLookupProc =
  return proc(): EnsLookup = EnsLookup(ok: true, value: value)

proc failure(): EnsLookup {.gcsafe.} = EnsLookup(ok: false)

proc unexpected(): EnsLookup {.gcsafe.} =
  {.cast(gcsafe).}:
    ownerLookedUp = true

suite "ENS username connection":
  setup:
    ownerLookedUp = false

  teardown:
    check not ownerLookedUp

  test "a name with my chat key is connected":
    let connection = checkEnsConnection(MyKey, @[MyAddress], answer(MyKey), unexpected)
    check connection.state == EnsConnected

  test "a name with another chat key owned by me can be reconnected":
    let connection = checkEnsConnection(MyKey, @[MyAddress], answer("0x04bb"), answer(MyAddress.toLowerAscii()))
    check connection.state == EnsNotConnected
    check connection.reconnectAddress == MyAddress.toLowerAscii()

  test "a name without chat key owned by someone else is not connected, without reconnect":
    let connection = checkEnsConnection(MyKey, @[MyAddress], answer(""), answer("0x0000000000000000000000000000000000000002"))
    check connection.state == EnsNotConnected
    check connection.reconnectAddress == ""

  test "a name whose chat key lookup fails and that has no owner is not connected":
    let connection = checkEnsConnection(MyKey, @[MyAddress], failure, answer(""))
    check connection.state == EnsNotConnected
    check connection.reconnectAddress == ""

  test "a name whose chat key lookup fails and that has an owner stays unknown":
    check checkEnsConnection(MyKey, @[MyAddress], failure, answer(MyAddress)).state == EnsConnectionUnknown

  test "a name whose lookups both fail stays unknown":
    check checkEnsConnection(MyKey, @[MyAddress], failure, failure).state == EnsConnectionUnknown

  test "a failed owner lookup leaves the name unknown":
    check checkEnsConnection(MyKey, @[MyAddress], answer("0x04bb"), failure).state == EnsConnectionUnknown

suite "ENS username connection merge":
  let old = EnsConnectionRow(notConnected: true, reconnectAddress: MyAddress)

  test "a connected name clears its flag":
    let row = mergeConnection(old, EnsConnection(state: EnsConnected))
    check not row.notConnected
    check row.reconnectAddress == ""

  test "a name not connected takes the new reconnect address":
    let row = mergeConnection(EnsConnectionRow(), EnsConnection(state: EnsNotConnected, reconnectAddress: MyAddress))
    check row.notConnected
    check row.reconnectAddress == MyAddress

  test "an unknown name keeps its previous state":
    check mergeConnection(old, EnsConnection(state: EnsConnectionUnknown)) == old
