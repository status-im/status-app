import std/[json, options, strutils]
from states import LoginMethod, SessionFlow, loginRequested
from app_service/service/accounts/dto/accounts import LoginState, LoginStateDto, readFailed,
  LOGIN_IN_PROGRESS_ERROR, ALREADY_LOGGED_IN_ERROR

type
  StartupAction* {.pure.} = enum
    ShowOnboarding  # none: the login screen or the silent "Stay logged in" login
    WaitForLogin    # in progress: a login the UI didn't start, its node.login decides
    AdoptSession    # logged in: take the resume path

  LoginAdoption* {.pure.} = enum
    NotAdopted      # report the rejection as a login error
    Adopted         # in progress: its node.login is still to come
    AdoptedReplay   # its failed node.login was ignored before: replay it
    OwnLoginRunning # the UI's own accepted login runs: its node.login decides, nothing to report
    AdoptedSession  # logged in, not by the flow: adopt the session directly, the flow is abandoned
    OwnSession      # logged in by the flow's own login or pairing: adopt it directly, the flow goes on
    ReadFailed      # the login state can't be read: report it

  # A re-read of the login state while a login the UI didn't start is waited for.
  LoginRecheck* {.pure.} = enum
    NotWaiting
    KeepWaiting     # still in progress
    AdoptedSession  # logged in without its node.login: adopt the session directly
    OwnSession      # the same, by the UI's own login
    LoginEnded      # none: it ended unseen, back to the login screen without a retry
    EndedReplay     # none: it ended, its failed node.login was ignored before: replay it

  NodeLoginOwner* {.pure.} = enum
    NotTheUIs
    Own             # of the UI's own login request
    Adopted         # of a login the UI didn't start: in progress at startup or adopted later

  Expecting {.pure.} = enum
    Nothing
    Own
    Adopted

  # Which node.login belongs to the UI: only the one of the login the UI requested (seq
  # from its accepted request) or adopted (seq from the login state). Seqs are per
  # status-go process and start at 1.
  StartupLogin* = object
    state: LoginState             # read at startup
    knownSeq: uint64              # the latest login seq the UI knows of
    expecting: Expecting
    expectedSeq: uint64
    ignoredSeq: Option[uint64]    # the last node.login that wasn't the UI's
    ignoredFailed: bool
    ownSeq: uint64                # of the UI's last accepted login request, 0: none
    silentRequest: bool           # the last request is the silent "Stay logged in" one
    adoptedByRequest: bool        # the waited login was adopted by a rejected request the user made
    admitted: bool                # a node.login was the UI's, or its session adopted directly
    lastLoginState: LoginStateDto # read on the last rejection or re-check

proc initStartupLogin*(state: LoginState, seq: uint64): StartupLogin =
  result = StartupLogin(state: state, knownSeq: seq)
  if state == LoginState.InProgress:
    result.expecting = Expecting.Adopted
    result.expectedSeq = seq

proc action*(self: StartupLogin): StartupAction =
  case self.state
  of LoginState.None: StartupAction.ShowOnboarding
  of LoginState.InProgress: StartupAction.WaitForLogin
  of LoginState.LoggedIn: StartupAction.AdoptSession

proc lastLoginState*(self: StartupLogin): LoginStateDto =
  self.lastLoginState

proc waitingForAdoptedLogin*(self: StartupLogin): bool =
  self.expecting == Expecting.Adopted

# The waited login was adopted by a rejected login request the user made: its failure
# is shown, the typed credential was never tested. Not for the silent "Stay logged in"
# request: the user typed nothing.
proc adoptedByRequest*(self: StartupLogin): bool =
  self.adoptedByRequest

# The login screen marks its auto-login request "autoLogin". A DEK from a biometric
# prompt is the user's request.
proc isSilentLoginRequest*(data: JsonNode): bool =
  data{"autoLogin"}.getBool(false)

proc requestSent*(self: var StartupLogin, silent: bool) =
  self.silentRequest = silent

# Only the password method's auto-login is silent.
proc loginRequestSent*(self: var StartupLogin, loginMethod: LoginMethod, data: JsonNode) =
  self.requestSent(silent = loginMethod == LoginMethod.Password and isSilentLoginRequest(data))

proc requestAccepted*(self: var StartupLogin, seq: uint64) =
  self.adoptedByRequest = false
  self.expecting = Expecting.Own
  self.expectedSeq = seq
  self.ownSeq = seq
  self.knownSeq = max(self.knownSeq, seq)

# failed: it reports an error.
proc classifyNodeLogin*(self: var StartupLogin, seq: uint64, failed = false): NodeLoginOwner =
  if self.expecting == Expecting.Nothing or self.expectedSeq != seq:
    self.ignoredSeq = some(seq)
    self.ignoredFailed = failed
    return NodeLoginOwner.NotTheUIs
  result = if self.expecting == Expecting.Adopted: NodeLoginOwner.Adopted else: NodeLoginOwner.Own
  self.expecting = Expecting.Nothing
  self.admitted = true

# An admitted node.login's session takes the request's flow only for the UI's own login:
# a login the UI adopted creates nothing, whatever the rejected request was.
proc nodeLoginAdmitted*(flow: var SessionFlow, owner: NodeLoginOwner) =
  if owner != NodeLoginOwner.Own:
    flow.loginRequested()

# The messenger start that follows an admitted node.login is the onboarding flow's. A
# session adopted at startup is attached by the app controller, which starts it itself.
proc ownsMessengerStart*(self: StartupLogin): bool =
  self.admitted

# The hint for a login adopted by the user's request that ended without its node.login.
const ADOPTED_LOGIN_ENDED_ERROR* = "the login already running ended, please try again"

proc isLoginBusyError*(error: string): bool =
  error == LOGIN_IN_PROGRESS_ERROR or error == ALREADY_LOGGED_IN_ERROR

# The busy error of a rejected login request, also as the onboarding requests report it
# ("<request> failed: <error>"). Empty: not a busy rejection.
proc loginRequestBusyError*(error: string): string =
  let bare = if error.contains(": "): error.split(": ", maxsplit = 1)[1] else: error
  if isLoginBusyError(bare): bare else: ""

# Logged in: the session is adopted directly, its node.login (if any is still to come)
# is not the UI's. Its own: by the UI's own accepted login or the pairing the flow
# completed (the pairing's profile, only for the pairing's login request).
proc adoptSession(self: var StartupLogin, loginState: LoginStateDto, pairingKeyUid = ""): bool =
  self.adoptedByRequest = false
  self.knownSeq = max(self.knownSeq, loginState.seq)
  self.expecting = Expecting.Nothing
  self.ignoredSeq = none(uint64)
  self.admitted = true
  self.ownSeq == loginState.seq or
    (pairingKeyUid.len > 0 and loginState.account.keyUid == pairingKeyUid)

proc waitFor(self: var StartupLogin, seq: uint64) =
  self.knownSeq = max(self.knownSeq, seq)
  self.expecting = Expecting.Adopted
  self.expectedSeq = seq

# The UI's login request was rejected with a login busy error. Logged in (any seq): the
# session is adopted directly. In progress: that login is adopted, its node.login
# decides. None after a login the UI didn't know of (it failed since): its node.login
# decides, a newer one still to come or the ignored one replayed if it failed. Anything else
# has no node.login to come and is not adopted. A pairing's own login finished before its login
# request: only a logged-in session can be the pairing's, a login to come is another's.
proc adoptRunningLogin*(self: var StartupLogin, loginState: LoginStateDto,
    pairingKeyUid = ""): LoginAdoption =
  self.lastLoginState = loginState
  if loginState.readFailed:
    return LoginAdoption.ReadFailed
  let seq = loginState.seq
  case loginState.state
  of LoginState.LoggedIn:
    if self.adoptSession(loginState, pairingKeyUid): LoginAdoption.OwnSession
    else: LoginAdoption.AdoptedSession
  of LoginState.InProgress:
    if self.ownSeq == seq:
      return LoginAdoption.OwnLoginRunning
    self.waitFor(seq)
    self.adoptedByRequest = not self.silentRequest
    LoginAdoption.Adopted
  of LoginState.None:
    if self.ignoredSeq == some(seq):
      self.ignoredSeq = none(uint64)
      if not self.ignoredFailed:
        # It logged in, then out: no node.login to come.
        self.knownSeq = max(self.knownSeq, seq)
        return LoginAdoption.NotAdopted
      self.waitFor(seq)
      self.adoptedByRequest = not self.silentRequest
      return LoginAdoption.AdoptedReplay
    if seq <= self.knownSeq:
      return LoginAdoption.NotAdopted
    self.waitFor(seq)
    self.adoptedByRequest = not self.silentRequest
    LoginAdoption.Adopted

proc adoptRunningLogin*(self: var StartupLogin, state: LoginState, seq: uint64): LoginAdoption =
  self.adoptRunningLogin(LoginStateDto(state: state, seq: seq))

# Only a busy rejection reads the login state (once) and may adopt the login it reports.
# pairingKeyUid: the request is the login of a completed local pairing, for that profile.
proc loginRequestFailed*(self: var StartupLogin, error: string,
    readLoginState: proc(): LoginStateDto, pairingKeyUid = ""): LoginAdoption =
  if not isLoginBusyError(error):
    return LoginAdoption.NotAdopted
  self.adoptRunningLogin(readLoginState(), pairingKeyUid)

# A busy rejection reported as a login error never tested the credential: e.g. the
# "Stay logged in" one of a silent login must not be dropped for it.
proc credentialUnverified*(error: string, adoption: LoginAdoption): bool =
  isLoginBusyError(error) and adoption in {LoginAdoption.NotAdopted, LoginAdoption.ReadFailed}

# While a login the UI didn't start is waited for, the login state is read again
# (periodically and on node.stopped): its node.login may never come, e.g. a pairing
# login or one logged out mid-flight. A failed read decides nothing: the node.login, a
# node.stopped or a later read does.
proc recheckWaitingLogin*(self: var StartupLogin, loginState: LoginStateDto): LoginRecheck =
  if not self.waitingForAdoptedLogin:
    return LoginRecheck.NotWaiting
  self.lastLoginState = loginState
  if loginState.readFailed:
    return LoginRecheck.KeepWaiting
  case loginState.state
  of LoginState.InProgress:
    self.waitFor(loginState.seq)
    LoginRecheck.KeepWaiting
  of LoginState.LoggedIn:
    if self.adoptSession(loginState): LoginRecheck.OwnSession else: LoginRecheck.AdoptedSession
  of LoginState.None:
    self.knownSeq = max(self.knownSeq, loginState.seq)
    self.expecting = Expecting.Nothing
    if self.ignoredSeq == some(loginState.seq) and self.ignoredFailed:
      # Its node.login failed before the re-check: that error, not "ended".
      self.ignoredSeq = none(uint64)
      self.waitFor(loginState.seq)
      return LoginRecheck.EndedReplay
    LoginRecheck.LoginEnded
