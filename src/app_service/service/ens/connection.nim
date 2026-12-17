import std/[sequtils, strutils]
from app_service/service/wallet_account/dto/account_dto import WalletTypeWatch, AccountFullyOperable,
  AccountPartiallyOperable

type
  EnsLinkStatus* = object
    ok*: bool
    state*: string
    name*: string
    reason*: string
    minLength*: int
    owner*: string
    writer*: string
    error*: string

  EnsConnectionState* = enum
    EnsConnectionUnknown
    EnsConnected
    EnsNotConnected

  EnsConnection* = object
    state*: EnsConnectionState
    reconnectAddress*: string
    reconnectNotOwner*: bool

  EnsConnectionRow* = object
    notConnected*: bool
    reconnectAddress*: string
    reconnectNotOwner*: bool

const
  ENS_LINK_AVAILABLE* = "available"
  ENS_LINK_LINKED* = "linked"
  ENS_LINK_LINKABLE* = "linkable"
  ENS_LINK_LINKED_OTHER_KEY* = "linkedOtherKey"
  ENS_LINK_NO_RESOLVER* = "noResolver"
  ENS_LINK_UNSUPPORTED_RESOLVER* = "unsupportedResolver"
  ENS_LINK_NOT_FOUND* = "notFound"
  ENS_LINK_NOT_WRITABLE* = "notWritable"
  ENS_LINK_INVALID_NAME* = "invalidName"
  ENS_LINK_NOT_REGISTRABLE* = "notRegistrable"

  ENS_AVAILABILITY_STATUS_ALREADY_CONNECTED* = "already-connected"
  ENS_AVAILABILITY_STATUS_AVAILABLE* = "available"
  ENS_AVAILABILITY_STATUS_OWNED* = "owned"
  ENS_AVAILABILITY_STATUS_NOT_OWNER* = "writable-not-owner"
  ENS_AVAILABILITY_STATUS_CONNECTED* = "connected"
  ENS_AVAILABILITY_STATUS_CONNECTED_DIFFERENT_KEY* = "connected-different-key"
  ENS_AVAILABILITY_STATUS_TAKEN* = "taken"
  ENS_AVAILABILITY_STATUS_NO_RESOLVER* = "no-resolver"
  ENS_AVAILABILITY_STATUS_UNSUPPORTED* = "unsupported"
  ENS_AVAILABILITY_STATUS_PENDING* = "pending"
  ENS_AVAILABILITY_STATUS_CHECK_FAILED* = "check-failed"
  ENS_AVAILABILITY_STATUS_NOT_REGISTERED* = "not-registered"
  ENS_AVAILABILITY_STATUS_OWNED_CANNOT_SIGN* = "owned-cannot-sign"
  ENS_AVAILABILITY_STATUS_INVALID_NAME* = "invalid-name"
  ENS_AVAILABILITY_STATUS_TOO_SHORT* = "too-short"
  ENS_AVAILABILITY_STATUS_INVALID_CHARACTERS* = "invalid-characters"
  ENS_AVAILABILITY_STATUS_ADDRESS_LIKE* = "address-like"

proc canLinkFrom*(walletType, operable: string): bool =
  walletType != WalletTypeWatch and operable in [AccountFullyOperable, AccountPartiallyOperable]

proc writerIsNotOwner(link: EnsLinkStatus): bool =
  link.owner.len > 0 and link.writer.len > 0 and link.owner != link.writer

proc ownedBy(link: EnsLinkStatus, addresses: openArray[string]): bool =
  link.owner.len > 0 and addresses.anyIt(cmpIgnoreCase(it, link.owner) == 0)

proc availabilityOf*(link: EnsLinkStatus, alreadyAdded: bool, ownAddresses: openArray[string] = []): string =
  case link.state
  of ENS_LINK_AVAILABLE:
    ENS_AVAILABILITY_STATUS_AVAILABLE
  of ENS_LINK_LINKED:
    if alreadyAdded: ENS_AVAILABILITY_STATUS_ALREADY_CONNECTED else: ENS_AVAILABILITY_STATUS_CONNECTED
  of ENS_LINK_LINKABLE, ENS_LINK_LINKED_OTHER_KEY:
    if link.writerIsNotOwner:
      ENS_AVAILABILITY_STATUS_NOT_OWNER
    elif link.state == ENS_LINK_LINKABLE:
      ENS_AVAILABILITY_STATUS_OWNED
    else:
      ENS_AVAILABILITY_STATUS_CONNECTED_DIFFERENT_KEY
  of ENS_LINK_NO_RESOLVER:
    ENS_AVAILABILITY_STATUS_NO_RESOLVER
  of ENS_LINK_UNSUPPORTED_RESOLVER:
    ENS_AVAILABILITY_STATUS_UNSUPPORTED
  of ENS_LINK_NOT_FOUND:
    ENS_AVAILABILITY_STATUS_NOT_REGISTERED
  of ENS_LINK_INVALID_NAME:
    ENS_AVAILABILITY_STATUS_INVALID_NAME
  of ENS_LINK_NOT_REGISTRABLE:
    case link.reason
    of "tooShort": ENS_AVAILABILITY_STATUS_TOO_SHORT
    of "addressLike": ENS_AVAILABILITY_STATUS_ADDRESS_LIKE
    else: ENS_AVAILABILITY_STATUS_INVALID_CHARACTERS
  of ENS_LINK_NOT_WRITABLE:
    if link.ownedBy(ownAddresses): ENS_AVAILABILITY_STATUS_OWNED_CANNOT_SIGN else: ENS_AVAILABILITY_STATUS_TAKEN
  else:
    ENS_AVAILABILITY_STATUS_TAKEN

proc connectionOf*(link: EnsLinkStatus): EnsConnection =
  if not link.ok:
    return EnsConnection(state: EnsConnectionUnknown)
  if link.state == ENS_LINK_LINKED:
    return EnsConnection(state: EnsConnected)
  EnsConnection(state: EnsNotConnected, reconnectAddress: link.writer, reconnectNotOwner: link.writerIsNotOwner)

proc mergeConnection*(old: EnsConnectionRow, checked: EnsConnection): EnsConnectionRow =
  case checked.state
  of EnsConnectionUnknown:
    return old
  of EnsConnected:
    return EnsConnectionRow()
  of EnsNotConnected:
    return EnsConnectionRow(notConnected: true, reconnectAddress: checked.reconnectAddress,
      reconnectNotOwner: checked.reconnectNotOwner)
