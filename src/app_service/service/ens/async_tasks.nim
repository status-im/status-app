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
    alreadyAdded*: bool

proc checkEnsAvailabilityTask(argEncoded: string) {.gcsafe, nimcall.} =
  let arg = decode[CheckEnsAvailabilityTaskArg](argEncoded)
  try:
    var desiredEnsUsername = arg.ensUsername & (if(arg.isStatus): ens_utils.STATUS_DOMAIN else: "")

    var availability = ""
    let owner = ens_utils.ownerLookup(arg.chainId, desiredEnsUsername)
    if not owner.ok:
      raise newException(CatchableError, "could not look up the owner of " & desiredEnsUsername)
    let ownerAddr = owner.value
    if ownerAddr == "" and arg.isStatus:
      availability = ENS_AVAILABILITY_STATUS_AVAILABLE
    elif ownerAddr == "" and ens_utils.addressOf(arg.chainId, desiredEnsUsername) notin ["", ZERO_ADDRESS]:
      if isEthSecondLevelName(desiredEnsUsername):
        availability = ENS_AVAILABILITY_STATUS_ENS_V2
      else:
        availability = ENS_AVAILABILITY_STATUS_UNSUPPORTED
    else:
      let ensPubkey = ens_utils.publicKeyOf(arg.chainId, arg.ensUsername)
      let ownerIsAmongMyAddresses = arg.myAddresses.filter(address => cmpIgnoreCase(address, ownerAddr) == 0).len == 1
      if ownerAddr != "":
        if ensPubkey == "" and ownerIsAmongMyAddresses:
          availability = ENS_AVAILABILITY_STATUS_OWNED # "Continuing will connect this username with your chat key."
        elif ensPubkey == arg.myPublicKey:
          availability = if arg.alreadyAdded: ENS_AVAILABILITY_STATUS_ALREADY_CONNECTED else: ENS_AVAILABILITY_STATUS_CONNECTED
        elif ownerIsAmongMyAddresses:
          availability = ENS_AVAILABILITY_STATUS_CONNECTED_DIFFERENT_KEY #  "Continuing will require a transaction to connect the username with your current chat key.",
        else:
          availability = ENS_AVAILABILITY_STATUS_TAKEN
      else:
        availability = ENS_AVAILABILITY_STATUS_TAKEN

    arg.finish(%*{
      "availability": availability,
      "ownerAddress": ownerAddr
    })
  except Exception as e:
    arg.finish(%*{
      "error": e.msg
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
    let ensUsername = name
    let chainId = arg.chainId
    let connection = checkEnsConnection(arg.myPublicKey, arg.myAddresses,
      proc(): EnsLookup = ens_utils.publicKeyLookup(chainId, ensUsername),
      proc(): EnsLookup = ens_utils.ownerLookup(chainId, ensUsername))
    if connection.state == EnsConnectionUnknown:
      warn "could not check ens username connection", ensUsername
    results.add(%*{
      "ensUsername": ensUsername,
      "state": ord(connection.state),
      "reconnectAddress": connection.reconnectAddress
    })
  arg.finish(%*{
    "chainId": arg.chainId,
    "generation": arg.generation,
    "checked": results
  })
