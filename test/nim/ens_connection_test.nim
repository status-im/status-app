import std/[unittest, strutils]
import app_service/service/ens/connection

const
  Owner = "0xAbC0000000000000000000000000000000000001"
  Other = "0xAbC0000000000000000000000000000000000002"

proc link(state: string, owner = "", writer = ""): EnsLinkStatus =
  EnsLinkStatus(ok: true, state: state, owner: owner, writer: writer)

suite "ENS username availability":
  test "an unregistered Status username is available":
    check availabilityOf(link("available"), false) == ENS_AVAILABILITY_STATUS_AVAILABLE

  test "a linked name is connected, or already connected once added":
    check availabilityOf(link("linked", Owner), false) == ENS_AVAILABILITY_STATUS_CONNECTED
    check availabilityOf(link("linked", Owner), true) == ENS_AVAILABILITY_STATUS_ALREADY_CONNECTED

  test "a name the owner can link":
    check availabilityOf(link("linkable", Owner, Owner), false) == ENS_AVAILABILITY_STATUS_OWNED
    check availabilityOf(link("linkedOtherKey", Owner, Owner), false) == ENS_AVAILABILITY_STATUS_CONNECTED_DIFFERENT_KEY

  test "a name only a non-owner can link warns":
    check availabilityOf(link("linkable", Owner, Other), false) == ENS_AVAILABILITY_STATUS_NOT_OWNER
    check availabilityOf(link("linkedOtherKey", Owner, Other), false) == ENS_AVAILABILITY_STATUS_NOT_OWNER

  test "a name without known owner that one of my accounts can link":
    check availabilityOf(link("linkable", "", Other), false) == ENS_AVAILABILITY_STATUS_OWNED

  test "names that cannot be linked":
    check availabilityOf(link("notWritable", Other), false) == ENS_AVAILABILITY_STATUS_TAKEN
    check availabilityOf(link("notWritable", Other), false, [Owner]) == ENS_AVAILABILITY_STATUS_TAKEN
    check availabilityOf(link("notWritable", Owner), false, [Owner.toLowerAscii]) == ENS_AVAILABILITY_STATUS_OWNED_CANNOT_SIGN
    check availabilityOf(link("notFound"), false) == ENS_AVAILABILITY_STATUS_NOT_REGISTERED
    check availabilityOf(link("invalidName"), false) == ENS_AVAILABILITY_STATUS_INVALID_NAME

  test "Status usernames the registrar would slash":
    for (reason, want) in [("tooShort", ENS_AVAILABILITY_STATUS_TOO_SHORT),
        ("invalidCharacters", ENS_AVAILABILITY_STATUS_INVALID_CHARACTERS),
        ("addressLike", ENS_AVAILABILITY_STATUS_ADDRESS_LIKE)]:
      check availabilityOf(EnsLinkStatus(ok: true, state: "notRegistrable", reason: reason), false) == want
    check availabilityOf(link("noResolver", Owner), false) == ENS_AVAILABILITY_STATUS_NO_RESOLVER
    check availabilityOf(link("unsupportedResolver", Owner), false) == ENS_AVAILABILITY_STATUS_UNSUPPORTED

suite "ENS username connection":
  test "a linked name is connected":
    check connectionOf(link("linked", Owner)).state == EnsConnected

  test "a name one of my accounts can relink offers that account":
    let connection = connectionOf(link("linkedOtherKey", Owner, Other))
    check connection.state == EnsNotConnected
    check connection.reconnectAddress == Other
    check connection.reconnectNotOwner

  test "the owner relinking is not warned":
    check not connectionOf(link("linkedOtherKey", Owner, Owner)).reconnectNotOwner

  test "a name none of my accounts can link is not connected, without reconnect":
    let connection = connectionOf(link("notWritable", Other))
    check connection.state == EnsNotConnected
    check connection.reconnectAddress == ""

  test "a failed lookup stays unknown":
    check connectionOf(EnsLinkStatus(ok: false)).state == EnsConnectionUnknown

suite "ENS username connection merge":
  let old = EnsConnectionRow(notConnected: true, reconnectAddress: Owner)

  test "a connected name clears its flag":
    let row = mergeConnection(old, EnsConnection(state: EnsConnected))
    check not row.notConnected
    check row.reconnectAddress == ""

  test "a name not connected takes the new reconnect address":
    let row = mergeConnection(EnsConnectionRow(), EnsConnection(state: EnsNotConnected, reconnectAddress: Owner,
      reconnectNotOwner: true))
    check row.notConnected
    check row.reconnectAddress == Owner
    check row.reconnectNotOwner

  test "an unknown name keeps its previous state":
    check mergeConnection(old, EnsConnection(state: EnsConnectionUnknown)) == old

suite "ENS accounts a name can be linked from":
  test "accounts this device can sign with":
    check canLinkFrom("generated", "fully")
    check canLinkFrom("seed", "partially")
    check canLinkFrom("key", "fully")

  test "watch-only accounts and accounts without keys here":
    check not canLinkFrom("watch", "fully")
    check not canLinkFrom("generated", "no")
