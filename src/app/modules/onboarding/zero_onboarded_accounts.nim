import std/[options, sequtils]

from app_service/service/accounts/dto/accounts import AccountDto

proc zeroOnboardingBlockedBy*(coldStart: bool, profileCount: Option[int]): string =
  ## Why the app may not create a zero-onboarded profile, or "" when it may.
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
