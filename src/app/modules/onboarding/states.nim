import std/tables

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

# The flow of the latest login request, and of each accepted login by its seq. A session
# takes the flow of its own login only, at node.login: a flow picked later (a request
# rejected meanwhile, a messenger start retry) never applies to it.
type SessionFlow* = object
  requested*: OnboardingFlow
  bySeq: Table[uint64, OnboardingFlow]
  loggedIn: OnboardingFlow

# A plain login creates nothing, whatever flow was picked before it.
proc loginRequested*(self: var SessionFlow) =
  self.requested = OnboardingFlow.Unknown

proc requestAccepted*(self: var SessionFlow, seq: uint64) =
  self.bySeq[seq] = self.requested

# own: the node.login of the UI's own accepted login. A login the UI adopted creates nothing.
proc nodeLoggedIn*(self: var SessionFlow, seq: uint64, own: bool) =
  self.loggedIn = if own: self.bySeq.getOrDefault(seq, OnboardingFlow.Unknown) else: OnboardingFlow.Unknown

# A session adopted directly, with no node.login for the UI: like nodeLoggedIn. own: the
# session of the UI's own login (its seq).
proc sessionAdopted*(self: var SessionFlow, seq: uint64, own: bool) =
  self.nodeLoggedIn(seq, own)

proc nodeLoginFailed*(self: var SessionFlow, seq: uint64) =
  self.bySeq.del(seq)

proc loggedOut*(self: var SessionFlow) =
  self.bySeq.clear()
  self.loggedIn = OnboardingFlow.Unknown

proc marksProfileFresh*(self: SessionFlow): bool =
  self.loggedIn.createsFreshProfile()

# A session adopted directly, with no node.login for the UI: like nodeLoggedIn.
# own: the flow's own login's session; zeroOnboarded: the zero-onboarded creation's.
proc sessionAdopted*(self: var SessionFlow, own: bool, zeroOnboarded: bool) =
  if zeroOnboarded:
    self.requested = OnboardingFlow.CreateProfileWithPassword
  elif not own:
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
