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
  loggedIn: OnboardingFlow

# A plain login creates nothing, whatever flow was picked before it.
proc loginRequested*(self: var SessionFlow) =
  self.requested = OnboardingFlow.Unknown

proc nodeLoggedIn*(self: var SessionFlow) =
  self.loggedIn = self.requested

proc marksProfileFresh*(self: SessionFlow): bool =
  self.loggedIn.createsFreshProfile()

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
