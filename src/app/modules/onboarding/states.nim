# NOTE: Keep in sync with OnboardingFlow in ui/StatusQ/src/onboarding/enums.h
type OnboardingFlow* {.pure} = enum
  Unknown = 0,

  CreateProfileWithPassword,
  CreateProfileWithSeedphrase,
  CreateProfileWithKeycardNewSeedphrase,
  CreateProfileWithKeycardExistingSeedphrase,

  LoginWithSeedphrase,
  LoginWithSyncing,
  LoginWithKeycard,
  LoginWithLostKeycardSeedphrase,
  LoginWithRestoredKeycard,

  OnboardingLoginWithKeycard,
  OnboardingImportNewKeyPair,
  OnboardingImportSeedPhrase

proc createsFreshProfile*(flow: OnboardingFlow): bool =
  case flow:
  of OnboardingFlow.CreateProfileWithPassword,
     OnboardingFlow.CreateProfileWithSeedphrase,
     OnboardingFlow.CreateProfileWithKeycardNewSeedphrase,
     OnboardingFlow.CreateProfileWithKeycardExistingSeedphrase:
    true
  else:
    false

# The flow of the latest login request, and of the session that logged in: taken at
# node.login, so a flow picked while that session's messenger start retries never
# applies to it.
type SessionFlow* = object
  requested*: OnboardingFlow
  accepted: OnboardingFlow
  loggedIn: OnboardingFlow

# A plain login creates nothing, whatever flow was picked before it.
proc loginRequested*(self: var SessionFlow) =
  self.requested = OnboardingFlow.Unknown

# The flow of the UI's own login: a request rejected later never changes it.
proc requestAccepted*(self: var SessionFlow) =
  self.accepted = self.requested

proc nodeLoggedIn*(self: var SessionFlow) =
  self.loggedIn = self.requested

proc marksProfileFresh*(self: SessionFlow): bool =
  self.loggedIn.createsFreshProfile()

# A session adopted directly, with no node.login for the UI: like nodeLoggedIn.
# own: the flow's own login's session; zeroOnboarded: the zero-onboarded creation's.
proc sessionAdopted*(self: var SessionFlow, own: bool, zeroOnboarded: bool) =
  if zeroOnboarded:
    self.requested = OnboardingFlow.CreateProfileWithPassword
  elif own:
    self.requested = self.accepted
  else:
    self.loginRequested()
  self.nodeLoggedIn()

type LoginMethod* {.pure} = enum
  Unknown = 0,
  Password,
  Keycard,
  Mnemonic,

type ProgressState* {.pure.} = enum
  Idle,
  InProgress,
  Success,
  Failed,
