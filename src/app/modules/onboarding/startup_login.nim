import std/[json, monotimes, options, strutils, times]
from states import LoginMethod
import chronicles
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
    DeclinedSession # logged in, not by the flow, by a profile with automatic login suppressed: log it out
    ReadFailed      # the login state can't be read: report it
    WaitForGate     # none: a logged-out login still tears down, the request is re-sent once it ended
    TryAgain        # the re-sent request was refused again: "Please try again"

  # A re-read of the login state while a login the UI didn't start is waited for.
  LoginRecheck* {.pure.} = enum
    NotWaiting
    KeepWaiting     # still in progress
    AdoptedSession  # logged in without its node.login: adopt the session directly
    OwnSession      # the same, by the UI's own login
    DeclinedSession # logged in by a profile with automatic login suppressed: log it out, back to the login screen
    LoginEnded      # none: it ended unseen, back to the login screen without a retry
    EndedReplay     # none: it ended, its failed node.login was ignored before: replay it
    ResendRequest   # the logged-out login's teardown ended: re-send the held login request, once
    AdoptedLogin    # the teardown ended, another login runs: adopt it
    TryAgain        # the teardown didn't end within GATE_RECHECK_LIMIT re-checks: "Please try again"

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
    adopted: bool                 # the UI's login is one it didn't start (most likely the boot login)
    ignoredSeq: Option[uint64]    # the last node.login that wasn't the UI's
    ignoredFailed: bool
    ownSeq: uint64                # of the UI's last accepted login request, 0: none
    silentRequest: bool           # the last request is the silent "Stay logged in" one
    adoptedByRequest: bool        # the waited login was adopted by a rejected request the user made
    admitted: bool                # a node.login was the UI's, or its session adopted directly
    lastLoginState: LoginStateDto # read on the last rejection or re-check
    # A busy rejection while status-go reads none: a logged-out login still tears down and
    # refuses every login. The rejected request is held and re-sent once it ended.
    atGate: bool
    resendPending: bool           # the next request is the held one, re-sent
    resent: bool                  # the last request is the re-sent one: refused again, give up
    holdable: bool                # the last request may be held and re-sent (not a keycard one)
    requestHeld: bool             # the last request is kept to be re-sent: sent, not settled yet
    gateRechecks: int
    shortRecheckDue: bool         # a gate wait began: re-check once, shortly
    zeroOnboardingRequest: bool   # the last request is the zero-onboarded profile's creation
    zeroOnboardedSeq: uint64      # of the accepted zero-onboarded creation, 0: none
    declinedRequest: bool         # the last declined session dropped the user's login request

# Shown on the login screen when the user's login request was dropped by a declined session.
const DECLINED_LOGIN_RETRY_ERROR* = "Please try again"
# The same, when that session's logout failed.
const DECLINED_LOGOUT_FAILED_ERROR* = "Couldn't sign out the previous session"

proc initStartupLogin*(state: LoginState, seq: uint64): StartupLogin =
  result = StartupLogin(state: state, knownSeq: seq, holdable: true)
  if state == LoginState.InProgress:
    result.expecting = Expecting.Adopted
    result.expectedSeq = seq
    result.adopted = true

# The UI's login is one it adopted (most likely the boot login), not one it requested.
proc loginAdopted*(self: StartupLogin): bool =
  self.adopted

# The UI's own login logged in (its node.login, or its session adopted directly): an
# explicit login, not one the UI adopted or declined.
proc explicitLogin*(self: StartupLogin): bool =
  self.admitted and not self.adopted

proc action*(self: StartupLogin): StartupAction =
  case self.state
  of LoginState.None: StartupAction.ShowOnboarding
  of LoginState.InProgress: StartupAction.WaitForLogin
  of LoginState.LoggedIn: StartupAction.AdoptSession

# Logged in at startup by a profile signed out with automatic login suppressed: not
# resumed, logged out instead.
proc declinesStartupSession*(state: LoginState, autoLoginSuppressed: bool): bool =
  state == LoginState.LoggedIn and autoLoginSuppressed

# logout is unscoped: it returns its error, "" on success. The login state is read before
# each attempt and the logout sent only while the declined session (keyUid, seq) is still
# the logged-in one: anything else means it ended, e.g. replaced by another session. Nothing
# logs in between the read and the logout: during a decline the UI sends no login and the
# boot login doesn't run under a bound UI. A failed read or logout is retried once. True when
# logged out. stateUnread: not logged out and the last read failed, so the session may still
# be logged in. Blocks the main thread.
proc logOutDeclinedSession*(keyUid: string, seq: uint64, logout: proc(): string,
    readLoginState: proc(): LoginStateDto, stateUnread: var bool): bool =
  stateUnread = false
  info "logging out the session of a signed-out profile", keyUid, seq
  let started = getMonoTime()
  defer:
    info "logging out the session of a signed-out profile ended", keyUid, seq, loggedOut = result,
      elapsedMs = (getMonoTime() - started).inMilliseconds
  for attempt in 1 .. 2:
    let loginState = readLoginState()
    stateUnread = loginState.readFailed
    if loginState.readFailed:
      error "reading the login state before logging out a signed-out profile's session failed",
        keyUid, seq, attempt, readError = loginState.error
      continue
    if loginState.state != LoginState.LoggedIn or loginState.seq != seq or
        loginState.account.keyUid != keyUid:
      info "the session of a signed-out profile already ended", keyUid, seq,
        loginState = loginState.state, loginSeq = loginState.seq
      return true
    let err = logout()
    if err.len == 0:
      return true
    error "logging out the session of a signed-out profile failed", keyUid, seq, attempt, error = err
  false

proc logOutDeclinedSession*(keyUid: string, seq: uint64, logout: proc(): string,
    readLoginState: proc(): LoginStateDto): bool =
  var stateUnread: bool
  logOutDeclinedSession(keyUid, seq, logout, readLoginState, stateUnread)

# The startup login state with a declined session logged out and the state re-read. A
# re-read still declined is none (seq kept): never resumed. declinedBefore: the profile
# the app controller already declined, not logged out a second time.
proc declineStartupSession*(loginState: LoginStateDto,
    autoLoginSuppressed: proc(keyUid: string): bool, logout: proc(): string,
    readLoginState: proc(): LoginStateDto, declinedBefore = ""): LoginStateDto =
  if not declinesStartupSession(loginState.state, autoLoginSuppressed(loginState.account.keyUid)):
    return loginState
  if declinedBefore.len > 0 and loginState.account.keyUid == declinedBefore:
    warn "the session of a signed-out profile is still logged in after the startup decline, not resumed",
      keyUid = declinedBefore, seq = loginState.seq
    return LoginStateDto(state: LoginState.None, seq: loginState.seq)
  discard logOutDeclinedSession(loginState.account.keyUid, loginState.seq, logout, readLoginState)
  result = readLoginState()
  if declinesStartupSession(result.state, autoLoginSuppressed(result.account.keyUid)):
    warn "the session of a signed-out profile is still logged in after its logout, not resumed",
      keyUid = result.account.keyUid, seq = result.seq
    result = LoginStateDto(state: LoginState.None, seq: result.seq)

# An explicit login (the UI's own, not adopted) lifts the profile's automatic-login
# suppression. True when lifted.
proc liftAutoLoginSuppression*(loginAdopted: bool, keyUid: string,
    autoLoginSuppressed: proc(keyUid: string): bool,
    setAutoLoginSuppressed: proc(keyUid: string, value: bool): bool): bool =
  if loginAdopted or not autoLoginSuppressed(keyUid):
    return false
  result = setAutoLoginSuppressed(keyUid, false)
  if result:
    info "automatic login no longer suppressed after an explicit login", keyUid
  else:
    error "lifting the automatic-login suppression failed, this profile's next boot login or adopted session will be declined",
      keyUid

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

# The gate wait gives up after this many re-checks (every 10 s: about a minute).
const GATE_RECHECK_LIMIT* = 6

# holdable: the request may be held and re-sent after a logged-out login's teardown. Not a
# keycard request: re-sending it reads the card and checks the PIN again with no user action.
# continued: sent by a request already sent (the lost-keycard flow's login), the same request.
proc requestSent*(self: var StartupLogin, silent: bool, holdable = true, continued = false) =
  self.silentRequest = silent
  if not continued:
    self.resent = self.resendPending
    self.resendPending = false
  self.atGate = false
  self.holdable = holdable
  self.requestHeld = holdable
  self.shortRecheckDue = false
  self.zeroOnboardingRequest = false

# Only the password method's auto-login is silent.
proc loginRequestSent*(self: var StartupLogin, loginMethod: LoginMethod, data: JsonNode,
    continued = false) =
  self.requestSent(silent = loginMethod == LoginMethod.Password and isSilentLoginRequest(data),
    holdable = loginMethod != LoginMethod.Keycard, continued)

# The zero-onboarded profile's creation: the app's request, silent like the auto-login.
proc zeroOnboardingRequestSent*(self: var StartupLogin) =
  self.requestSent(silent = true)
  self.zeroOnboardingRequest = true

proc requestAccepted*(self: var StartupLogin, seq: uint64) =
  self.adoptedByRequest = false
  self.expecting = Expecting.Own
  self.expectedSeq = seq
  self.adopted = false
  self.ownSeq = seq
  self.zeroOnboardedSeq = if self.zeroOnboardingRequest: seq else: 0'u64
  self.atGate = false
  self.resent = false
  self.requestHeld = false
  self.shortRecheckDue = false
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

# The messenger start that follows an admitted node.login is the onboarding flow's. A
# session adopted at startup is attached by the app controller, which starts it itself.
proc ownsMessengerStart*(self: StartupLogin): bool =
  self.admitted

# The hint for a login adopted by the user's request that ended without its node.login.
const ADOPTED_LOGIN_ENDED_ERROR* = "the login already running ended, please try again"

# The re-sent request was refused again: not status-go's raw busy error.
const LOGIN_BUSY_TRY_AGAIN_ERROR* = "Please try again"

# The last request (it may hold a secret) is kept only until it settles: accepted, failed,
# or a gate wait that ended in anything but its re-send.
proc holdsRequest*(self: StartupLogin): bool =
  self.requestHeld

# The request failed without a busy rejection (e.g. an error returned before status-go
# was asked).
proc requestFailed*(self: var StartupLogin) =
  self.requestHeld = false

# The teardown ended with no held request to re-send: the next request is a new one.
proc resendDropped*(self: var StartupLogin) =
  self.resendPending = false
  self.requestHeld = false

# A gate wait began: one re-check shortly, as the gate may clear with no node run and
# then no node.stopped comes. Taken once.
proc takeShortRecheck*(self: var StartupLogin): bool =
  result = self.shortRecheckDue and self.atGate
  self.shortRecheckDue = false

proc waitingForGate*(self: StartupLogin): bool =
  self.atGate

# The login state is re-read (periodically and on node.stopped).
proc needsRecheck*(self: StartupLogin): bool =
  self.waitingForAdoptedLogin or self.waitingForGate

# A successful node.login of a login the UI didn't start, by a profile with automatic login
# suppressed: logged out, never adopted.
proc declinesAdoptedLogin*(self: var StartupLogin, owner: NodeLoginOwner, err: string,
    keyUid: string, autoLoginSuppressed: proc(keyUid: string): bool): bool =
  if owner != NodeLoginOwner.Adopted or err.len > 0 or not autoLoginSuppressed(keyUid):
    return false
  self.declinedRequest = self.adoptedByRequest
  self.adoptedByRequest = false
  self.adopted = false
  self.admitted = false
  true

# The last declined session dropped the user's login request (not a silent one).
proc declinedUserRequest*(self: StartupLogin): bool =
  self.declinedRequest

# The login error when the last declined session dropped the user's login request: try
# again, or a sign-out error when its logout failed. Also the sign-out error, request or
# not, when the login state was never read. "" otherwise.
proc declinedLoginError*(self: StartupLogin, loggedOut = true, stateUnread = false): string =
  if not loggedOut and stateUnread: DECLINED_LOGOUT_FAILED_ERROR
  elif not self.declinedRequest: ""
  elif loggedOut: DECLINED_LOGIN_RETRY_ERROR
  else: DECLINED_LOGOUT_FAILED_ERROR

proc isLoginBusyError*(error: string): bool =
  error == LOGIN_IN_PROGRESS_ERROR or error == ALREADY_LOGGED_IN_ERROR

# The busy error of a rejected login request, also as the onboarding requests report it
# ("<request> failed: <error>"). Empty: not a busy rejection.
proc loginRequestBusyError*(error: string): string =
  let bare = if error.contains(": "): error.split(": ", maxsplit = 1)[1] else: error
  if isLoginBusyError(bare): bare else: ""

# The error a re-sent onboarding flow still reports: a busy one was handled by its rejection.
proc resentRequestError*(error: string): string =
  if loginRequestBusyError(error).len > 0: "" else: error

# Logged in: the session is adopted directly, its node.login (if any is still to come)
# is not the UI's. Its own: by the UI's own accepted login or the pairing the flow
# completed (the pairing's profile, only for the pairing's login request).
proc ownsSession(self: StartupLogin, loginState: LoginStateDto, pairingKeyUid = ""): bool =
  self.ownSeq == loginState.seq or
    (pairingKeyUid.len > 0 and loginState.account.keyUid == pairingKeyUid)

proc adoptSession(self: var StartupLogin, loginState: LoginStateDto, pairingKeyUid = ""): bool =
  self.adoptedByRequest = false
  self.knownSeq = max(self.knownSeq, loginState.seq)
  self.expecting = Expecting.Nothing
  self.ignoredSeq = none(uint64)
  self.admitted = true
  self.atGate = false
  self.resent = false
  self.requestHeld = false
  result = self.ownsSession(loginState, pairingKeyUid)
  # Not the flow's own (most likely the boot login's): its boot-login record is kept current
  self.adopted = not result

# Not the flow's own and of a profile with automatic login suppressed: logged out, never
# adopted (as declinesStartupSession).
proc declinesSession(self: var StartupLogin, loginState: LoginStateDto,
    autoLoginSuppressed: proc(keyUid: string): bool, byRequest: bool, pairingKeyUid = ""): bool =
  if autoLoginSuppressed.isNil or self.ownsSession(loginState, pairingKeyUid) or
      not autoLoginSuppressed(loginState.account.keyUid):
    return false
  self.declinedRequest = byRequest
  self.adoptedByRequest = false
  self.knownSeq = max(self.knownSeq, loginState.seq)
  self.expecting = Expecting.Nothing
  self.adopted = false
  self.admitted = false
  self.ignoredSeq = none(uint64)
  self.atGate = false
  self.resent = false
  self.requestHeld = false
  true

proc waitFor(self: var StartupLogin, seq: uint64) =
  self.knownSeq = max(self.knownSeq, seq)
  self.expecting = Expecting.Adopted
  self.expectedSeq = seq
  self.adopted = true
  self.atGate = false
  self.resent = false
  self.requestHeld = false

# Busy while none: nothing is adopted, the request waits for the teardown to end. The
# re-sent one refused again, or one that can't be held, gives up.
proc waitForGate(self: var StartupLogin, loginState: LoginStateDto): LoginAdoption =
  self.knownSeq = max(self.knownSeq, loginState.seq)
  if self.expecting == Expecting.Adopted:
    self.expecting = Expecting.Nothing
  if self.resent or not self.holdable:
    self.resent = false
    self.atGate = false
    self.requestHeld = false
    return LoginAdoption.TryAgain
  self.atGate = true
  self.gateRechecks = 0
  self.shortRecheckDue = true
  LoginAdoption.WaitForGate

# The UI's login request was rejected with a login busy error. Logged in (any seq): the
# session is adopted directly. In progress: that login is adopted, its node.login
# decides. None after a login the UI didn't know of (it failed since): its node.login
# decides, a newer one still to come or the ignored one replayed if it failed. A logged-out
# login still tearing down, or anything else with no node.login to come, is not adopted:
# the request waits for the teardown to end. A pairing's own login finished before its login
# request: only a logged-in session can be the pairing's, a login to come is another's.
proc adoptRunningLogin*(self: var StartupLogin, loginState: LoginStateDto,
    pairingKeyUid = "", autoLoginSuppressed: proc(keyUid: string): bool = nil): LoginAdoption =
  self.lastLoginState = loginState
  if loginState.readFailed:
    self.requestHeld = false
    return LoginAdoption.ReadFailed
  let seq = loginState.seq
  case loginState.state
  of LoginState.LoggedIn:
    if self.declinesSession(loginState, autoLoginSuppressed, byRequest = not self.silentRequest,
        pairingKeyUid):
      return LoginAdoption.DeclinedSession
    if self.adoptSession(loginState, pairingKeyUid): LoginAdoption.OwnSession
    else: LoginAdoption.AdoptedSession
  of LoginState.InProgress:
    if self.ownSeq == seq:
      self.requestHeld = false
      return LoginAdoption.OwnLoginRunning
    self.waitFor(seq)
    self.adoptedByRequest = not self.silentRequest
    LoginAdoption.Adopted
  of LoginState.None:
    if loginState.endingLoggedOut:
      return self.waitForGate(loginState)
    if self.ignoredSeq == some(seq):
      self.ignoredSeq = none(uint64)
      if not self.ignoredFailed:
        # It logged in, then out: no node.login to come.
        return self.waitForGate(loginState)
      self.waitFor(seq)
      self.adoptedByRequest = not self.silentRequest
      return LoginAdoption.AdoptedReplay
    if seq <= self.knownSeq:
      return self.waitForGate(loginState)
    self.waitFor(seq)
    self.adoptedByRequest = not self.silentRequest
    LoginAdoption.Adopted

proc adoptRunningLogin*(self: var StartupLogin, state: LoginState, seq: uint64): LoginAdoption =
  self.adoptRunningLogin(LoginStateDto(state: state, seq: seq))

# Only a busy rejection reads the login state (once) and may adopt the login it reports.
# pairingKeyUid: the request is the login of a completed local pairing, for that profile.
proc loginRequestFailed*(self: var StartupLogin, error: string,
    readLoginState: proc(): LoginStateDto, pairingKeyUid = "",
    autoLoginSuppressed: proc(keyUid: string): bool = nil): LoginAdoption =
  if not isLoginBusyError(error):
    self.requestHeld = false
    return LoginAdoption.NotAdopted
  self.adoptRunningLogin(readLoginState(), pairingKeyUid, autoLoginSuppressed)

# A busy rejection reported as a login error never tested the credential: e.g. the
# "Stay logged in" one of a silent login must not be dropped for it.
proc credentialUnverified*(error: string, adoption: LoginAdoption): bool =
  isLoginBusyError(error) and
    adoption in {LoginAdoption.NotAdopted, LoginAdoption.ReadFailed, LoginAdoption.TryAgain,
      LoginAdoption.DeclinedSession}

proc keepWaitingAtGate(self: var StartupLogin): LoginRecheck =
  inc self.gateRechecks
  if self.gateRechecks < GATE_RECHECK_LIMIT:
    return LoginRecheck.KeepWaiting
  self.atGate = false
  self.requestHeld = false
  LoginRecheck.TryAgain

# Waiting for a logged-out login's teardown: still ending keeps waiting (capped); ended
# re-sends the held request (none) or adopts what runs now.
proc recheckGate(self: var StartupLogin, loginState: LoginStateDto,
    autoLoginSuppressed: proc(keyUid: string): bool): LoginRecheck =
  self.lastLoginState = loginState
  if loginState.readFailed:
    return self.keepWaitingAtGate()
  case loginState.state
  of LoginState.InProgress:
    self.waitFor(loginState.seq)
    self.adoptedByRequest = not self.silentRequest
    LoginRecheck.AdoptedLogin
  of LoginState.LoggedIn:
    if self.declinesSession(loginState, autoLoginSuppressed, byRequest = not self.silentRequest):
      return LoginRecheck.DeclinedSession
    if self.adoptSession(loginState): LoginRecheck.OwnSession else: LoginRecheck.AdoptedSession
  of LoginState.None:
    self.knownSeq = max(self.knownSeq, loginState.seq)
    if loginState.endingLoggedOut:
      return self.keepWaitingAtGate()
    self.atGate = false
    self.resendPending = true
    LoginRecheck.ResendRequest

# While a login the UI didn't start is waited for, the login state is read again
# (periodically and on node.stopped): its node.login may never come, e.g. a pairing
# login or one logged out mid-flight. A failed read decides nothing: the node.login, a
# node.stopped or a later read does.
proc recheckWaitingLogin*(self: var StartupLogin, loginState: LoginStateDto,
    autoLoginSuppressed: proc(keyUid: string): bool = nil): LoginRecheck =
  if self.waitingForGate:
    return self.recheckGate(loginState, autoLoginSuppressed)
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
    if self.declinesSession(loginState, autoLoginSuppressed, byRequest = self.adoptedByRequest):
      return LoginRecheck.DeclinedSession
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

# The login of seq is the zero-onboarded profile's creation: its generated password is
# saved by that creation's credential task only.
proc isZeroOnboardedLogin*(self: StartupLogin, seq: uint64): bool =
  seq != 0 and seq == self.zeroOnboardedSeq

# The session adopted directly is the zero-onboarded creation's.
proc adoptsZeroOnboardedSession*(self: StartupLogin): bool =
  self.lastLoginState.state == LoginState.LoggedIn and self.isZeroOnboardedLogin(self.lastLoginState.seq)
