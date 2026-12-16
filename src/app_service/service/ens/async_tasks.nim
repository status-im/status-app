#################################################
# Delay before the saved usernames are read again
#################################################

type
  SavedNamesRetryTaskArg = ref object of QObjectTaskArg
    delayMs: int

proc savedNamesRetryTask(argEncoded: string) {.gcsafe, nimcall.} =
  let arg = decode[SavedNamesRetryTaskArg](argEncoded)
  os.sleep(arg.delayMs)
  arg.finish("")

#################################################
# Async check for ens username availability
#################################################

type
  CheckEnsAvailabilityTaskArg = ref object of QObjectTaskArg
    ensUsername*: string
    chainId*: int
    isStatus*: bool
    myPublicKey*: string
    myAddresses*: seq[string]
    ownAddresses*: seq[string]
    addedUsernames*: seq[string]
    pendingUsernames*: seq[string]

proc checkEnsAvailabilityTask(argEncoded: string) {.gcsafe, nimcall.} =
  let arg = decode[CheckEnsAvailabilityTaskArg](argEncoded)
  var desiredEnsUsername = arg.ensUsername & ens_utils.STATUS_DOMAIN
  var normalizedName = arg.ensUsername
  if not arg.isStatus:
    try:
      let normalized = ens_utils.normalizeName(arg.ensUsername)
      if normalized.len == 0:
        arg.finish(%*{"ensUsername": arg.ensUsername, "availability": ENS_AVAILABILITY_STATUS_INVALID_NAME})
        return
      desiredEnsUsername = normalized
      normalizedName = normalized
    except CatchableError as e:
      arg.finish(%*{"ensUsername": arg.ensUsername, "error": "could not check " & arg.ensUsername & ": " & e.msg})
      return
  if desiredEnsUsername in arg.pendingUsernames:
    arg.finish(%*{"ensUsername": arg.ensUsername, "normalizedName": normalizedName,
      "availability": ENS_AVAILABILITY_STATUS_PENDING})
    return
  let link = ens_utils.linkStatusLookup(arg.chainId, desiredEnsUsername, arg.myPublicKey, arg.myAddresses)
  if not link.ok:
    arg.finish(%*{
      "ensUsername": arg.ensUsername,
      "error": "could not look up the link status of " & desiredEnsUsername & ": " & link.error
    })
    return
  arg.finish(%*{
    "ensUsername": arg.ensUsername,
    "normalizedName": normalizedName,
    "availability": availabilityOf(link, desiredEnsUsername in arg.addedUsernames, arg.ownAddresses),
    "ownerAddress": link.writer
  })



#################################################
# Async load ens username details
#################################################

type
  EnsUsernamDetailsTaskArg = ref object of QObjectTaskArg
    ensUsername*: string
    isStatus*: bool
    chainId: int

proc ensUsernameDetailsTask(argEncoded: string) {.gcsafe, nimcall.} =
  let arg = decode[EnsUsernamDetailsTaskArg](argEncoded)
  try:

    let address = ens_utils.addressOf(arg.chainId, arg.ensUsername)
    let pubkey = ens_utils.publicKeyOf(arg.chainId, arg.ensUsername)

    var expirationTime = 0
    if arg.isStatus:
      expirationTime = ens_utils.getExpirationTime(arg.chainId, arg.ensUsername)

    let responseJson = %* {
      "chainId": arg.chainId,
      "ensUsername": arg.ensUsername,
      "address": address,
      "pubkey": pubkey,
      "isStatus": arg.isStatus,
      "expirationTime": expirationTime
    }
    arg.finish(responseJson)
  except Exception as e:
    arg.finish(%* {
      "chainId": arg.chainId,
      "ensUsername": arg.ensUsername,
      "isStatus": arg.isStatus,
      "error": e.msg,
    })

#################################################
# Async get ENS registered address
#################################################

type
  GetEnsRegisteredAddressTaskArg = ref object of QObjectTaskArg
    chainId*: int

proc getEnsRegisteredAddressTask(argEncoded: string) {.gcsafe, nimcall.} =
  let arg = decode[GetEnsRegisteredAddressTaskArg](argEncoded)
  try:
    let res = status_ens.getRegistrarAddress(arg.chainId)
    if res.error != nil:
      raise newException(ValueError, res.error.message)
    arg.finish(%*{
      "registeredAddress": res.result.getStr
    })
  except Exception as e:
    arg.finish(%*{
      "error": e.msg
    })

#################################################
# Async check whether saved ens usernames still point to the chat key
#################################################

type
  CheckEnsUsernamesConnectionTaskArg = ref object of QObjectTaskArg
    chainId*: int
    generation*: int
    ensUsernames*: seq[string]
    myPublicKey*: string
    myAddresses*: seq[string]

proc checkEnsUsernamesConnectionTask(argEncoded: string) {.gcsafe, nimcall.} =
  let arg = decode[CheckEnsUsernamesConnectionTaskArg](argEncoded)
  var results = newJArray()
  for name in arg.ensUsernames:
    let link = ens_utils.linkStatusLookup(arg.chainId, ens_utils.addDomain(name), arg.myPublicKey, arg.myAddresses)
    let connection = connectionOf(link)
    if connection.state == EnsConnectionUnknown:
      warn "could not check ens username connection", ensUsername = name, error = link.error
    results.add(%*{
      "ensUsername": name,
      "state": ord(connection.state),
      "reconnectAddress": connection.reconnectAddress,
      "reconnectNotOwner": connection.reconnectNotOwner
    })
  arg.finish(%*{
    "chainId": arg.chainId,
    "generation": arg.generation,
    "checked": results
  })
