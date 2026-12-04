import std/[options, sequtils]

from app_service/service/accounts/dto/accounts import AccountDto

const ZERO_ONBOARDING_TEST_SWITCH* = "STATUS_TEST_ZERO_ONBOARDING"

proc zeroOnboardingTestSwitch*(value: string, honoured: bool): Option[bool] =
  ## An automated test's choice for this launch: "0" off, "1" on; none otherwise.
  if not honoured:
    return none(bool)
  case value
  of "0": some(false)
  of "1": some(true)
  else: none(bool)

proc zeroOnboardingBlockedBy*(flagEnabled, testEnvironment, coldStart: bool,
    profileCount: Option[int], testSwitch = none(bool)): string =
  ## Why the app may not create a zero-onboarded profile, or "" when it may.
  ## Test runs drive the Welcome screen from an empty data dir, so they never do.
  if not flagEnabled:
    return "feature flag off"
  if testSwitch == some(false):
    return "test switch off"
  if testEnvironment and testSwitch != some(true):
    return "test mode"
  if not coldStart:
    return "not at process start"
  if profileCount.isNone:
    return "profiles could not be listed"
  if profileCount.get > 0:
    return "a profile exists"
  ""

proc listedOnLoginScreen*(accounts: seq[AccountDto]): seq[AccountDto] =
  accounts.filterIt(not it.zeroOnboarded)

proc zeroOnboardedKeyUid*(accounts: seq[AccountDto]): string =
  ## The newest, should there ever be more than one.
  var newest = int64.low
  for account in accounts:
    if account.zeroOnboarded and account.timestamp >= newest:
      newest = account.timestamp
      result = account.keyUid

proc zeroOnboardedKeyUids*(accounts: seq[AccountDto]): seq[string] =
  accounts.filterIt(it.zeroOnboarded).mapIt(it.keyUid)

proc zeroOnboardedToRemoveOnLogin*(zeroOnboardedKeyUids: seq[string], loggedInKeyUid: string): seq[string] =
  ## Every zero-onboarded profile but the one just logged in.
  zeroOnboardedKeyUids.filterIt(it != loggedInKeyUid)

proc zeroOnboardedToRemoveAtStart*(accounts: seq[AccountDto], mainAppKeyUid: string): seq[string] =
  ## All go once a regular profile reached the main app; otherwise the newest stays.
  let regularReachedMain = accounts.anyIt(not it.zeroOnboarded and it.keyUid == mainAppKeyUid)
  zeroOnboardedToRemoveOnLogin(accounts.zeroOnboardedKeyUids(),
    if regularReachedMain: "" else: accounts.zeroOnboardedKeyUid())
