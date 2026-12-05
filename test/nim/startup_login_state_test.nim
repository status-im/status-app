import unittest, json, options

import app_service/service/accounts/dto/accounts
import app/modules/onboarding/startup_login
from app/modules/onboarding/states import LoginMethod, OnboardingFlow, SessionFlow,
  loginRequested, sessionAdopted, marksProfileFresh, nodeLoggedIn, requestAccepted,
  pairingBegan, nodeLoginFailed

proc reader(dto: LoginStateDto): proc(): LoginStateDto =
  proc(): LoginStateDto = dto

# Each read returns the next state, the last one repeated.
proc readsInTurn(states: seq[LoginStateDto]): proc(): LoginStateDto =
  var i = 0
  result = proc(): LoginStateDto =
    result = states[min(i, states.high)]
    inc i

proc inProgress(seq: uint64): proc(): LoginStateDto =
  reader(LoginStateDto(state: LoginState.InProgress, seq: seq))

proc ending(seq: uint64): LoginStateDto =
  LoginStateDto(state: LoginState.None, seq: seq, endingLoggedOut: true)

proc none(seq: uint64): LoginStateDto =
  LoginStateDto(state: LoginState.None, seq: seq)

suite "toLoginStateDto":

  test "parses state and seq":
    let dto = toLoginStateDto(%*{"state": "inProgress", "seq": 7})
    check dto.state == LoginState.InProgress
    check dto.seq == 7'u64

  test "an unknown state reads as none, keeping the seq":
    let dto = toLoginStateDto(%*{"state": "somethingNew", "seq": 3})
    check dto.state == LoginState.None
    check dto.seq == 3'u64

  test "logged in without an account reads as none":
    check toLoginStateDto(%*{"state": "loggedIn", "seq": 2}).state == LoginState.None
    check toLoginStateDto(%*{"state": "loggedIn", "seq": 2, "account": {}}).state == LoginState.None

  test "logged in with an account":
    let dto = toLoginStateDto(%*{"state": "loggedIn", "seq": 2,
      "account": {"key-uid": "0xabc", "name": "Alice"}})
    check dto.state == LoginState.LoggedIn
    check dto.account.keyUid == "0xabc"
    check dto.seq == 2'u64

  test "no seq reads as zero":
    check toLoginStateDto(%*{"state": "none"}).seq == 0'u64

  test "an error response is a failed read, not none":
    let dto = toLoginStateDto(%*{"error": "service not connected"})
    check dto.error == "service not connected"
    check dto.readFailed

  test "a read without error didn't fail":
    check not toLoginStateDto(%*{"state": "none", "seq": 1}).readFailed
    check not toLoginStateDto(%*{"state": "none", "seq": 1, "error": ""}).readFailed

  test "endingLoggedOut, absent or false: not ending":
    check toLoginStateDto(%*{"state": "none", "seq": 6, "endingLoggedOut": true}).endingLoggedOut
    check not toLoginStateDto(%*{"state": "none", "seq": 6}).endingLoggedOut
    check not toLoginStateDto(%*{"state": "none", "seq": 6, "endingLoggedOut": false}).endingLoggedOut

suite "toLoginSeq":

  test "reads the seq":
    check toLoginSeq(%*{"error": "", "seq": 9}) == 9'u64

suite "login busy errors":

  test "only the exact rejection errors":
    check isLoginBusyError("a login is already in progress")
    check isLoginBusyError("already logged in")
    check not isLoginBusyError("")
    check not isLoginBusyError("loginAccount failed: a login is already in progress")
    check not isLoginBusyError("incorrect password provided")

suite "startup login: which node.login belongs to the UI":

  test "none: nothing requested, every node.login is ignored":
    var startup = initStartupLogin(LoginState.None, seq = 4)
    check startup.classifyNodeLogin(3'u64) == NodeLoginOwner.NotTheUIs
    check startup.classifyNodeLogin(4'u64) == NodeLoginOwner.NotTheUIs
    check startup.classifyNodeLogin(5'u64) == NodeLoginOwner.NotTheUIs

  test "only the node.login of the UI's own request is admitted, once":
    var startup = initStartupLogin(LoginState.None, seq = 4)
    startup.requestAccepted(6'u64)
    check startup.classifyNodeLogin(5'u64) == NodeLoginOwner.NotTheUIs
    check startup.classifyNodeLogin(6'u64) == NodeLoginOwner.Own
    check startup.classifyNodeLogin(6'u64) == NodeLoginOwner.NotTheUIs

  test "in progress: only the node.login of that login is adopted":
    var startup = initStartupLogin(LoginState.InProgress, seq = 4)
    check startup.classifyNodeLogin(3'u64) == NodeLoginOwner.NotTheUIs
    check startup.classifyNodeLogin(5'u64) == NodeLoginOwner.NotTheUIs
    check startup.classifyNodeLogin(4'u64) == NodeLoginOwner.Adopted
    check startup.classifyNodeLogin(4'u64) == NodeLoginOwner.NotTheUIs

  test "in progress, then that login ended: the next request's node.login counts":
    var startup = initStartupLogin(LoginState.InProgress, seq = 4)
    check startup.classifyNodeLogin(4'u64) == NodeLoginOwner.Adopted
    startup.requestAccepted(5'u64)
    check startup.classifyNodeLogin(5'u64) == NodeLoginOwner.Own

  test "logged in: the late node.login of the adopted session is ignored":
    var startup = initStartupLogin(LoginState.LoggedIn, seq = 4)
    check startup.classifyNodeLogin(4'u64) == NodeLoginOwner.NotTheUIs
    check startup.classifyNodeLogin(5'u64) == NodeLoginOwner.NotTheUIs

  test "startup action per login state":
    check initStartupLogin(LoginState.None, 0).action == StartupAction.ShowOnboarding
    check initStartupLogin(LoginState.InProgress, 1).action == StartupAction.WaitForLogin
    check initStartupLogin(LoginState.LoggedIn, 1).action == StartupAction.AdoptSession

suite "startup login: a request rejected because another login runs":

  test "in progress: adopt that login":
    var startup = initStartupLogin(LoginState.None, seq = 4)
    check startup.adoptRunningLogin(LoginState.InProgress, seq = 5) == LoginAdoption.Adopted
    check startup.classifyNodeLogin(4'u64) == NodeLoginOwner.NotTheUIs
    check startup.classifyNodeLogin(5'u64) == NodeLoginOwner.Adopted

  test "logged in: the session is adopted directly, its late node.login is ignored":
    var startup = initStartupLogin(LoginState.None, seq = 4)
    check startup.adoptRunningLogin(LoginState.LoggedIn, seq = 5) == LoginAdoption.AdoptedSession
    check startup.ownsMessengerStart
    check startup.classifyNodeLogin(5'u64) == NodeLoginOwner.NotTheUIs

  test "none, after a login the UI didn't know: adopt it, its failure is pending":
    var startup = initStartupLogin(LoginState.None, seq = 4)
    check startup.adoptRunningLogin(LoginState.None, seq = 5) == LoginAdoption.Adopted
    check startup.classifyNodeLogin(5'u64) != NodeLoginOwner.NotTheUIs

  test "none, nothing new: not adopted, the request waits for a teardown":
    var startup = initStartupLogin(LoginState.None, seq = 4)
    check startup.adoptRunningLogin(LoginState.None, seq = 4) == LoginAdoption.WaitForGate
    startup.requestAccepted(5'u64)
    check startup.classifyNodeLogin(5'u64) != NodeLoginOwner.NotTheUIs
    check startup.adoptRunningLogin(LoginState.None, seq = 5) == LoginAdoption.WaitForGate
    check not startup.waitingForAdoptedLogin

  test "logged in by the UI's own login whose node.login was admitted (its messenger start failed): its own session":
    var startup = initStartupLogin(LoginState.None, seq = 4)
    startup.requestAccepted(5'u64)
    check startup.classifyNodeLogin(5'u64) != NodeLoginOwner.NotTheUIs
    check startup.adoptRunningLogin(LoginState.LoggedIn, seq = 5) == LoginAdoption.OwnSession
    check startup.ownsMessengerStart

  test "logged in, any seq: adopted directly":
    var startup = initStartupLogin(LoginState.None, seq = 4)
    check startup.adoptRunningLogin(LoginState.LoggedIn, seq = 3) == LoginAdoption.AdoptedSession
    check startup.adoptRunningLogin(LoginState.LoggedIn, seq = 4) == LoginAdoption.AdoptedSession

  test "already logged in by a login whose node.login was ignored: adopted directly, nothing replayed":
    var startup = initStartupLogin(LoginState.None, seq = 4)
    check startup.classifyNodeLogin(5'u64) == NodeLoginOwner.NotTheUIs
    check startup.adoptRunningLogin(LoginState.LoggedIn, seq = 5) == LoginAdoption.AdoptedSession
    check startup.classifyNodeLogin(5'u64) == NodeLoginOwner.NotTheUIs

  test "a stale ignored node.login is not replayed":
    var startup = initStartupLogin(LoginState.None, seq = 4)
    check startup.classifyNodeLogin(3'u64) == NodeLoginOwner.NotTheUIs
    check startup.adoptRunningLogin(LoginState.InProgress, seq = 5) == LoginAdoption.Adopted
    check startup.classifyNodeLogin(3'u64) == NodeLoginOwner.NotTheUIs
    check startup.classifyNodeLogin(5'u64) != NodeLoginOwner.NotTheUIs

  test "none after an ignored failed login: adopted with a replay of its failure":
    var startup = initStartupLogin(LoginState.None, seq = 4)
    check startup.classifyNodeLogin(5'u64, failed = true) == NodeLoginOwner.NotTheUIs
    check startup.adoptRunningLogin(LoginState.None, seq = 5) == LoginAdoption.AdoptedReplay
    check startup.classifyNodeLogin(5'u64) != NodeLoginOwner.NotTheUIs

  test "in progress with the UI's own accepted seq: not adopted, its own node.login still counts":
    var startup = initStartupLogin(LoginState.None, seq = 4)
    startup.requestAccepted(5'u64)
    check startup.adoptRunningLogin(LoginState.InProgress, seq = 5) == LoginAdoption.OwnLoginRunning
    check startup.classifyNodeLogin(5'u64) == NodeLoginOwner.Own

  test "in progress at startup, a rejected request: still adopted (the seq is not the UI's own)":
    var startup = initStartupLogin(LoginState.InProgress, seq = 4)
    check startup.adoptRunningLogin(LoginState.InProgress, seq = 4) == LoginAdoption.Adopted

  test "a newer login than the UI's own accepted one: adopted":
    var startup = initStartupLogin(LoginState.None, seq = 4)
    startup.requestAccepted(5'u64)
    check startup.classifyNodeLogin(5'u64) != NodeLoginOwner.NotTheUIs
    check startup.adoptRunningLogin(LoginState.InProgress, seq = 6) == LoginAdoption.Adopted

suite "startup login: a login request's busy rejection":

  test "the exact busy errors and the onboarding requests' prefixed ones":
    check loginRequestBusyError("a login is already in progress") == "a login is already in progress"
    check loginRequestBusyError("createAccountAndLogin failed: a login is already in progress") ==
      "a login is already in progress"
    check loginRequestBusyError("restoreAccountAndLogin failed: already logged in") == "already logged in"

  test "other errors are not busy":
    check loginRequestBusyError("") == ""
    check loginRequestBusyError("restoreAccountAndLogin failed: invalid mnemonic") == ""
    check loginRequestBusyError("a login is already in progress, or not") == ""

suite "startup login: who handles the messenger start":

  test "a session adopted at startup: the onboarding flow doesn't":
    var startup = initStartupLogin(LoginState.LoggedIn, seq = 4)
    check not startup.ownsMessengerStart

  test "nothing logged in yet: the onboarding flow doesn't":
    check not initStartupLogin(LoginState.None, seq = 4).ownsMessengerStart
    check not initStartupLogin(LoginState.InProgress, seq = 4).ownsMessengerStart

  test "after an admitted node.login (own, waited for or adopted): the onboarding flow does":
    var own = initStartupLogin(LoginState.None, seq = 4)
    own.requestAccepted(5'u64)
    check own.classifyNodeLogin(5'u64) != NodeLoginOwner.NotTheUIs
    check own.ownsMessengerStart

    var waited = initStartupLogin(LoginState.InProgress, seq = 4)
    check waited.classifyNodeLogin(4'u64) != NodeLoginOwner.NotTheUIs
    check waited.ownsMessengerStart

    var adopted = initStartupLogin(LoginState.None, seq = 4)
    check adopted.adoptRunningLogin(LoginState.InProgress, seq = 5) == LoginAdoption.Adopted
    check adopted.classifyNodeLogin(5'u64) != NodeLoginOwner.NotTheUIs
    check adopted.ownsMessengerStart

    var direct = initStartupLogin(LoginState.None, seq = 4)
    check direct.adoptRunningLogin(LoginState.LoggedIn, seq = 5) == LoginAdoption.AdoptedSession
    check direct.ownsMessengerStart

  test "an ignored node.login doesn't hand it over":
    var startup = initStartupLogin(LoginState.None, seq = 4)
    check startup.classifyNodeLogin(5'u64) == NodeLoginOwner.NotTheUIs
    check not startup.ownsMessengerStart

suite "startup login: a failed login request":

  proc stateReader(state: LoginState, seq: uint64, reads: ref int): proc(): LoginStateDto =
    result = proc(): LoginStateDto =
      inc reads[]
      LoginStateDto(state: state, seq: seq)

  test "not a busy error: reported, the login state is not read":
    var startup = initStartupLogin(LoginState.None, seq = 4)
    let reads = new int
    check startup.loginRequestFailed("incorrect password provided",
      stateReader(LoginState.InProgress, 5, reads)) == LoginAdoption.NotAdopted
    check reads[] == 0

  test "busy: the login state is read once and the running login adopted":
    var startup = initStartupLogin(LoginState.None, seq = 4)
    let reads = new int
    check startup.loginRequestFailed("a login is already in progress",
      stateReader(LoginState.InProgress, 5, reads)) == LoginAdoption.Adopted
    check reads[] == 1
    check startup.classifyNodeLogin(5'u64) == NodeLoginOwner.Adopted

  test "busy, its failed node.login ignored before: replayed, the replay is admitted as adopted":
    var startup = initStartupLogin(LoginState.None, seq = 4)
    check startup.classifyNodeLogin(5'u64, failed = true) == NodeLoginOwner.NotTheUIs
    let reads = new int
    check startup.loginRequestFailed("already logged in",
      stateReader(LoginState.None, 5, reads)) == LoginAdoption.AdoptedReplay
    check startup.classifyNodeLogin(5'u64) == NodeLoginOwner.Adopted
    check startup.classifyNodeLogin(5'u64) == NodeLoginOwner.NotTheUIs

  test "busy, nothing to adopt: waits for a teardown, not reported":
    var startup = initStartupLogin(LoginState.None, seq = 4)
    let reads = new int
    check startup.loginRequestFailed("already logged in",
      stateReader(LoginState.None, 4, reads)) == LoginAdoption.WaitForGate
    check reads[] == 1

  test "busy, the login state read failed: reported, never taken as none":
    var startup = initStartupLogin(LoginState.None, seq = 4)
    let reads = new int
    check startup.loginRequestFailed("already logged in",
      proc(): LoginStateDto =
        inc reads[]
        LoginStateDto(state: LoginState.None, seq: 0, error: "service not connected")) == LoginAdoption.ReadFailed
    check reads[] == 1
    check startup.lastLoginState.error == "service not connected"
    check not startup.waitingForAdoptedLogin

  test "busy, logged in: adopted directly with the session's account":
    var startup = initStartupLogin(LoginState.None, seq = 4)
    check startup.loginRequestFailed("already logged in",
      proc(): LoginStateDto = LoginStateDto(state: LoginState.LoggedIn, seq: 5,
        account: AccountDto(keyUid: "0xabc", name: "Alice"))) == LoginAdoption.AdoptedSession
    check startup.lastLoginState.account.keyUid == "0xabc"

suite "startup login: one rule for already logged in":

  proc loggedIn(seq: uint64, keyUid: string): proc(): LoginStateDto =
    result = proc(): LoginStateDto =
      LoginStateDto(state: LoginState.LoggedIn, seq: seq, account: AccountDto(keyUid: keyUid, name: "A"))

  test "a completed pairing logged in without node.login: the pairing flow's own session":
    var startup = initStartupLogin(LoginState.None, seq = 0)
    check startup.loginRequestFailed("already logged in", loggedIn(1, "0xpaired"),
      pairingKeyUid = "0xpaired") == LoginAdoption.OwnSession
    check startup.ownsMessengerStart
    check startup.classifyNodeLogin(1'u64) == NodeLoginOwner.NotTheUIs

  test "logged in with another profile than the pairing's: not the flow's session":
    var startup = initStartupLogin(LoginState.None, seq = 0)
    check startup.loginRequestFailed("already logged in", loggedIn(1, "0xother"),
      pairingKeyUid = "0xpaired") == LoginAdoption.AdoptedSession

  test "the UI's own login, its messenger start failed, a retry: its own session, adopted directly":
    var startup = initStartupLogin(LoginState.None, seq = 0)
    startup.requestAccepted(3'u64)
    check startup.classifyNodeLogin(3'u64) == NodeLoginOwner.Own
    check startup.loginRequestFailed("already logged in", loggedIn(3, "0xme")) == LoginAdoption.OwnSession
    check startup.ownsMessengerStart

  # The pairing's own login finished before its login request: a login in progress is
  # another profile's, adopted like any other.
  test "a pairing request rejected as in progress: another login, not the pairing's session":
    var startup = initStartupLogin(LoginState.None, seq = 0)
    check startup.loginRequestFailed("a login is already in progress",
      inProgress(1),
      pairingKeyUid = "0xpaired") == LoginAdoption.Adopted
    check startup.waitingForAdoptedLogin
    check startup.recheckWaitingLogin(loggedIn(1, "0xpaired")()) == LoginRecheck.AdoptedSession

  test "the pairing's profile counts only for its own login request":
    var startup = initStartupLogin(LoginState.None, seq = 0)
    check startup.loginRequestFailed("a login is already in progress",
      proc(): LoginStateDto = LoginStateDto(state: LoginState.None, seq: 0),
      pairingKeyUid = "0xpaired") == LoginAdoption.WaitForGate
    check startup.loginRequestFailed("already logged in", loggedIn(1, "0xpaired")) ==
      LoginAdoption.AdoptedSession

suite "startup login: waiting for a login the UI didn't start":

  proc stateOf(state: LoginState, seq: uint64): LoginStateDto =
    LoginStateDto(state: state, seq: seq, account: AccountDto(keyUid: "0xabc", name: "A"))

  test "only while a login the UI didn't start is waited for":
    check initStartupLogin(LoginState.InProgress, seq = 4).waitingForAdoptedLogin
    check not initStartupLogin(LoginState.None, seq = 4).waitingForAdoptedLogin
    check not initStartupLogin(LoginState.LoggedIn, seq = 4).waitingForAdoptedLogin
    var own = initStartupLogin(LoginState.None, seq = 4)
    own.requestAccepted(5'u64)
    check not own.waitingForAdoptedLogin
    var adopted = initStartupLogin(LoginState.None, seq = 4)
    check adopted.adoptRunningLogin(LoginState.InProgress, seq = 5) == LoginAdoption.Adopted
    check adopted.waitingForAdoptedLogin

  test "every tick (timer or node.stopped) re-reads: still in progress keeps waiting, with no attempt limit":
    var startup = initStartupLogin(LoginState.InProgress, seq = 4)
    for i in 0 ..< 100:
      check startup.recheckWaitingLogin(stateOf(LoginState.InProgress, 4)) == LoginRecheck.KeepWaiting
    check startup.waitingForAdoptedLogin
    check startup.classifyNodeLogin(4'u64) == NodeLoginOwner.Adopted

  test "logged in without its node.login: adopted directly, the late node.login is ignored":
    var startup = initStartupLogin(LoginState.InProgress, seq = 4)
    check startup.recheckWaitingLogin(stateOf(LoginState.LoggedIn, 4)) == LoginRecheck.AdoptedSession
    check not startup.waitingForAdoptedLogin
    check startup.ownsMessengerStart
    check startup.lastLoginState.account.keyUid == "0xabc"
    check startup.classifyNodeLogin(4'u64) == NodeLoginOwner.NotTheUIs

  test "none: the login ended unseen, back to the login screen, its late node.login ignored":
    var startup = initStartupLogin(LoginState.InProgress, seq = 4)
    check startup.recheckWaitingLogin(stateOf(LoginState.None, 4)) == LoginRecheck.LoginEnded
    check not startup.waitingForAdoptedLogin
    check startup.classifyNodeLogin(4'u64) == NodeLoginOwner.NotTheUIs
    check not startup.ownsMessengerStart

  test "a newer login in progress: that one is waited for":
    var startup = initStartupLogin(LoginState.InProgress, seq = 4)
    check startup.recheckWaitingLogin(stateOf(LoginState.InProgress, 6)) == LoginRecheck.KeepWaiting
    check startup.classifyNodeLogin(4'u64) == NodeLoginOwner.NotTheUIs
    check startup.classifyNodeLogin(6'u64) == NodeLoginOwner.Adopted

  test "a failed read keeps waiting: its node.login still decides":
    var startup = initStartupLogin(LoginState.InProgress, seq = 4)
    check startup.recheckWaitingLogin(LoginStateDto(error: "service not connected")) == LoginRecheck.KeepWaiting
    check startup.waitingForAdoptedLogin
    check startup.lastLoginState.error == "service not connected"
    check startup.classifyNodeLogin(4'u64) == NodeLoginOwner.Adopted

  test "failed reads, then a successful one decides":
    var startup = initStartupLogin(LoginState.InProgress, seq = 4)
    for i in 0 ..< 5:
      check startup.recheckWaitingLogin(LoginStateDto(error: "service not connected")) == LoginRecheck.KeepWaiting
    check startup.recheckWaitingLogin(stateOf(LoginState.LoggedIn, 4)) == LoginRecheck.AdoptedSession

  test "a failed read after a rejected request: still waiting for that login":
    var startup = initStartupLogin(LoginState.None, seq = 4)
    check startup.adoptRunningLogin(LoginState.InProgress, seq = 5) == LoginAdoption.Adopted
    check startup.recheckWaitingLogin(LoginStateDto(error: "service not connected")) == LoginRecheck.KeepWaiting
    check startup.classifyNodeLogin(5'u64) == NodeLoginOwner.Adopted

  test "not waiting: nothing to do":
    var startup = initStartupLogin(LoginState.None, seq = 4)
    check startup.recheckWaitingLogin(stateOf(LoginState.LoggedIn, 5)) == LoginRecheck.NotWaiting
    check not startup.ownsMessengerStart

suite "startup login: a busy rejection never verified the credential":

  test "reported because the re-sent request found nothing to adopt either: the credential is unverified":
    var startup = initStartupLogin(LoginState.None, seq = 4)
    let none4 = proc(): LoginStateDto = LoginStateDto(state: LoginState.None, seq: 4)
    let waiting = startup.loginRequestFailed("already logged in", none4)
    check waiting == LoginAdoption.WaitForGate
    check not credentialUnverified("already logged in", waiting)
    check startup.recheckWaitingLogin(none4()) == LoginRecheck.ResendRequest
    startup.requestSent(silent = false)
    let adoption = startup.loginRequestFailed("already logged in", none4)
    check adoption == LoginAdoption.TryAgain
    check credentialUnverified("already logged in", adoption)

  test "reported because the login state can't be read: the credential is unverified":
    var startup = initStartupLogin(LoginState.None, seq = 4)
    let adoption = startup.loginRequestFailed("a login is already in progress",
      proc(): LoginStateDto = LoginStateDto(error: "service not connected"))
    check adoption == LoginAdoption.ReadFailed
    check credentialUnverified("a login is already in progress", adoption)

  test "a login error that isn't a busy rejection tested the credential":
    var startup = initStartupLogin(LoginState.None, seq = 4)
    let adoption = startup.loginRequestFailed("envelope: invalid key-encryption key",
      proc(): LoginStateDto = LoginStateDto(state: LoginState.None, seq: 4))
    check adoption == LoginAdoption.NotAdopted
    check not credentialUnverified("envelope: invalid key-encryption key", adoption)

  test "adopted: not reported, nothing to say about the credential":
    for adoption in [LoginAdoption.Adopted, LoginAdoption.AdoptedReplay, LoginAdoption.OwnLoginRunning,
        LoginAdoption.AdoptedSession, LoginAdoption.OwnSession]:
      check not credentialUnverified("already logged in", adoption)

suite "startup login: a login adopted by a rejected login request":

  # Its failure is shown on the login screen: the typed credential was never tested.
  test "adopted while in progress: by the request, also once its node.login arrives":
    var startup = initStartupLogin(LoginState.None, seq = 0)
    check startup.loginRequestFailed("a login is already in progress", inProgress(1)) == LoginAdoption.Adopted
    check startup.adoptedByRequest
    check startup.classifyNodeLogin(1'u64) == NodeLoginOwner.Adopted
    check startup.adoptedByRequest

  test "a replayed failure: by the request":
    var startup = initStartupLogin(LoginState.None, seq = 0)
    check startup.classifyNodeLogin(1'u64, failed = true) == NodeLoginOwner.NotTheUIs
    check startup.loginRequestFailed("a login is already in progress",
      proc(): LoginStateDto = LoginStateDto(state: LoginState.None, seq: 1)) == LoginAdoption.AdoptedReplay
    check startup.adoptedByRequest

  test "a pairing request rejected as in progress: by the request, the tasks are abandoned":
    var startup = initStartupLogin(LoginState.None, seq = 0)
    check startup.loginRequestFailed("a login is already in progress", inProgress(1),
      pairingKeyUid = "0xpaired") == LoginAdoption.Adopted
    check startup.adoptedByRequest

  test "in progress at startup: not by a request":
    check not initStartupLogin(LoginState.InProgress, seq = 3).adoptedByRequest

  test "the UI's next own request: not adopted any more":
    var startup = initStartupLogin(LoginState.None, seq = 0)
    check startup.loginRequestFailed("a login is already in progress", inProgress(1)) == LoginAdoption.Adopted
    discard startup.recheckWaitingLogin(LoginStateDto(state: LoginState.None, seq: 1))
    startup.requestAccepted(2'u64)
    check not startup.adoptedByRequest

  test "a session adopted directly: not waiting for a login any more":
    var startup = initStartupLogin(LoginState.None, seq = 0)
    check startup.loginRequestFailed("a login is already in progress", inProgress(1)) == LoginAdoption.Adopted
    check startup.recheckWaitingLogin(LoginStateDto(state: LoginState.LoggedIn, seq: 1,
      account: AccountDto(keyUid: "0xabc", name: "A"))) == LoginRecheck.AdoptedSession
    check not startup.adoptedByRequest

  # The silent "Stay logged in" request: the user typed nothing, so the adopted login's
  # failure is not shown, as for a login in progress at startup.
  test "the silent request rejected as in progress: not by a request the user made":
    var startup = initStartupLogin(LoginState.None, seq = 0)
    startup.requestSent(silent = true)
    check startup.loginRequestFailed("a login is already in progress", inProgress(1)) == LoginAdoption.Adopted
    check not startup.adoptedByRequest
    check startup.classifyNodeLogin(1'u64) == NodeLoginOwner.Adopted
    check not startup.adoptedByRequest

  test "the silent request, a replayed failure: not by a request the user made":
    var startup = initStartupLogin(LoginState.None, seq = 0)
    check startup.classifyNodeLogin(1'u64, failed = true) == NodeLoginOwner.NotTheUIs
    startup.requestSent(silent = true)
    check startup.loginRequestFailed("already logged in",
      proc(): LoginStateDto = LoginStateDto(state: LoginState.None, seq: 1)) == LoginAdoption.AdoptedReplay
    check not startup.adoptedByRequest

  test "a typed request after the silent one: by the request":
    var startup = initStartupLogin(LoginState.None, seq = 0)
    startup.requestSent(silent = true)
    startup.requestSent(silent = false)
    check startup.loginRequestFailed("a login is already in progress", inProgress(1)) == LoginAdoption.Adopted
    check startup.adoptedByRequest

  # LoginEnded: the same rule as a failed node.login.
  test "ended unseen: still by the typed request, not by the silent one":
    var typed = initStartupLogin(LoginState.None, seq = 0)
    typed.requestSent(silent = false)
    check typed.loginRequestFailed("a login is already in progress", inProgress(1)) == LoginAdoption.Adopted
    check typed.recheckWaitingLogin(LoginStateDto(state: LoginState.None, seq: 1)) == LoginRecheck.LoginEnded
    check typed.adoptedByRequest

    var silent = initStartupLogin(LoginState.None, seq = 0)
    silent.requestSent(silent = true)
    check silent.loginRequestFailed("a login is already in progress", inProgress(1)) == LoginAdoption.Adopted
    check silent.recheckWaitingLogin(LoginStateDto(state: LoginState.None, seq: 1)) == LoginRecheck.LoginEnded
    check not silent.adoptedByRequest

suite "startup login: only a failed ignored node.login is replayed":

  test "an ignored successful node.login, then none (logged out since): not adopted, nothing replayed":
    var startup = initStartupLogin(LoginState.None, seq = 4)
    check startup.classifyNodeLogin(5'u64, failed = false) == NodeLoginOwner.NotTheUIs
    check startup.adoptRunningLogin(LoginState.None, seq = 5) == LoginAdoption.WaitForGate
    check not startup.waitingForAdoptedLogin
    check not startup.adoptedByRequest

# Only the login screen's auto-login is silent: it marks its request "autoLogin". A DEK
# from a biometric prompt is the user's request.
suite "startup login: a silent request is marked by the login screen":

  test "the auto-login request is silent, a biometric DEK request is not":
    check isSilentLoginRequest(%*{"dek": "ab", "autoLogin": true})
    check not isSilentLoginRequest(%*{"dek": "ab"})
    check not isSilentLoginRequest(%*{"password": "typed"})

# What the module's loginRequested sends: the data of the login screen's request, per method.
suite "startup login: the module's login request":

  proc adoptsAFailingLogin(loginMethod: LoginMethod, data: JsonNode): bool =
    var startup = initStartupLogin(LoginState.None, seq = 0)
    startup.loginRequestSent(loginMethod, data)
    doAssert startup.loginRequestFailed("a login is already in progress", inProgress(1)) == LoginAdoption.Adopted
    doAssert startup.classifyNodeLogin(1'u64, failed = true) == NodeLoginOwner.Adopted
    startup.adoptedByRequest

  test "the auto-login's {dek, autoLogin} is silent, a biometric {dek} is the user's":
    check not adoptsAFailingLogin(LoginMethod.Password, %*{"dek": "ab", "autoLogin": true})
    check adoptsAFailingLogin(LoginMethod.Password, %*{"dek": "ab"})
    check adoptsAFailingLogin(LoginMethod.Password, %*{"password": "typed"})

  test "keycard and mnemonic requests are the user's":
    check adoptsAFailingLogin(LoginMethod.Keycard, %*{"pin": "123456", "autoLogin": true})
    check adoptsAFailingLogin(LoginMethod.Mnemonic, %*{"mnemonic": "a b c", "autoLogin": true})

# While a logged-out login still tears down, status-go reads none and refuses every login
# as in progress. The UI waits, keeps the request and re-sends it once the gate lifts.
suite "startup login: a busy rejection while a logged-out login tears down":

  test "busy + endingLoggedOut: wait, the gate lifts, one re-send, it logs in":
    var startup = initStartupLogin(LoginState.None, seq = 4)
    startup.requestSent(silent = false)
    let adoption = startup.loginRequestFailed(LOGIN_IN_PROGRESS_ERROR, reader(ending(5)))
    check adoption == LoginAdoption.WaitForGate
    check not credentialUnverified(LOGIN_IN_PROGRESS_ERROR, adoption)
    check startup.waitingForGate
    check startup.needsRecheck
    check not startup.waitingForAdoptedLogin
    check startup.recheckWaitingLogin(ending(5)) == LoginRecheck.KeepWaiting
    check startup.waitingForGate
    check startup.recheckWaitingLogin(none(5)) == LoginRecheck.ResendRequest
    check not startup.waitingForGate
    check not startup.needsRecheck
    startup.requestSent(silent = false)
    startup.requestAccepted(6'u64)
    check startup.classifyNodeLogin(6'u64) == NodeLoginOwner.Own

  test "the re-sent request refused again: try again, the credential unverified":
    var startup = initStartupLogin(LoginState.None, seq = 4)
    startup.requestSent(silent = false)
    check startup.loginRequestFailed(LOGIN_IN_PROGRESS_ERROR, reader(ending(5))) == LoginAdoption.WaitForGate
    check startup.recheckWaitingLogin(none(5)) == LoginRecheck.ResendRequest
    startup.requestSent(silent = false)
    let adoption = startup.loginRequestFailed(LOGIN_IN_PROGRESS_ERROR, reader(ending(5)))
    check adoption == LoginAdoption.TryAgain
    check credentialUnverified(LOGIN_IN_PROGRESS_ERROR, adoption)
    check not startup.needsRecheck

  test "the silent request: waits and re-sends silently, refused again it gives up the same way":
    var startup = initStartupLogin(LoginState.None, seq = 4)
    startup.requestSent(silent = true)
    check startup.loginRequestFailed(LOGIN_IN_PROGRESS_ERROR, reader(ending(5))) == LoginAdoption.WaitForGate
    check startup.recheckWaitingLogin(none(5)) == LoginRecheck.ResendRequest
    startup.requestSent(silent = true)
    let adoption = startup.loginRequestFailed(LOGIN_IN_PROGRESS_ERROR, reader(ending(5)))
    check adoption == LoginAdoption.TryAgain
    check credentialUnverified(LOGIN_IN_PROGRESS_ERROR, adoption)
    check not startup.adoptedByRequest

  test "a new request after giving up waits again":
    var startup = initStartupLogin(LoginState.None, seq = 4)
    startup.requestSent(silent = false)
    discard startup.loginRequestFailed(LOGIN_IN_PROGRESS_ERROR, reader(ending(5)))
    discard startup.recheckWaitingLogin(none(5))
    startup.requestSent(silent = false)
    check startup.loginRequestFailed(LOGIN_IN_PROGRESS_ERROR, reader(ending(5))) == LoginAdoption.TryAgain
    startup.requestSent(silent = false)
    check startup.loginRequestFailed(LOGIN_IN_PROGRESS_ERROR, reader(ending(5))) == LoginAdoption.WaitForGate

  test "nothing is adopted during the wait: an unseen seq of the teardown is not a login to come":
    var startup = initStartupLogin(LoginState.None, seq = 4)
    check startup.loginRequestFailed(LOGIN_IN_PROGRESS_ERROR, reader(ending(9))) == LoginAdoption.WaitForGate
    check not startup.waitingForAdoptedLogin
    check not startup.adoptedByRequest
    check startup.classifyNodeLogin(9'u64) == NodeLoginOwner.NotTheUIs

  test "busy + none without endingLoggedOut (a race): one re-check, then one re-send":
    var startup = initStartupLogin(LoginState.None, seq = 4)
    startup.requestSent(silent = false)
    check startup.loginRequestFailed(LOGIN_IN_PROGRESS_ERROR, reader(none(4))) == LoginAdoption.WaitForGate
    check startup.needsRecheck
    check startup.recheckWaitingLogin(none(4)) == LoginRecheck.ResendRequest
    startup.requestSent(silent = false)
    check startup.loginRequestFailed(LOGIN_IN_PROGRESS_ERROR, reader(none(4))) == LoginAdoption.TryAgain

  test "already logged in + none: the same wait":
    var startup = initStartupLogin(LoginState.None, seq = 4)
    check startup.loginRequestFailed(ALREADY_LOGGED_IN_ERROR, reader(none(4))) == LoginAdoption.WaitForGate

  test "no flag, then a re-check shows the teardown: wait until it ended":
    var startup = initStartupLogin(LoginState.None, seq = 4)
    check startup.loginRequestFailed(LOGIN_IN_PROGRESS_ERROR, reader(none(4))) == LoginAdoption.WaitForGate
    check startup.recheckWaitingLogin(ending(4)) == LoginRecheck.KeepWaiting
    check startup.recheckWaitingLogin(ending(4)) == LoginRecheck.KeepWaiting
    check startup.recheckWaitingLogin(none(4)) == LoginRecheck.ResendRequest

  # The Android IPC transport's error on the re-sent request (the service died under it):
  # reported as is, for the wrapper's IPC transport error handling, not as a busy retry.
  test "the re-sent request fails on the IPC transport: its error is reported, the next request waits again":
    var startup = initStartupLogin(LoginState.None, seq = 4)
    startup.requestSent(silent = true)
    check startup.loginRequestFailed(LOGIN_IN_PROGRESS_ERROR, reader(ending(5))) == LoginAdoption.WaitForGate
    check startup.recheckWaitingLogin(none(5)) == LoginRecheck.ResendRequest
    startup.requestSent(silent = true)
    let transportError = "loginAccount failed: status-go service died"
    let adoption = startup.loginRequestFailed(transportError, reader(ending(5)))
    check adoption == LoginAdoption.NotAdopted
    check not credentialUnverified(transportError, adoption)
    check not startup.needsRecheck
    startup.requestSent(silent = true)
    check startup.loginRequestFailed(LOGIN_IN_PROGRESS_ERROR, reader(ending(6))) == LoginAdoption.WaitForGate

  test "a failed read during the wait keeps waiting":
    var startup = initStartupLogin(LoginState.None, seq = 4)
    check startup.loginRequestFailed(LOGIN_IN_PROGRESS_ERROR, reader(ending(5))) == LoginAdoption.WaitForGate
    check startup.recheckWaitingLogin(LoginStateDto(error: "service not connected")) == LoginRecheck.KeepWaiting
    check startup.waitingForGate

  test "the teardown ended and another login runs: adopted, not re-sent":
    var startup = initStartupLogin(LoginState.None, seq = 4)
    startup.requestSent(silent = false)
    check startup.loginRequestFailed(LOGIN_IN_PROGRESS_ERROR, reader(ending(5))) == LoginAdoption.WaitForGate
    check startup.recheckWaitingLogin(LoginStateDto(state: LoginState.InProgress, seq: 6)) ==
      LoginRecheck.AdoptedLogin
    check not startup.waitingForGate
    check startup.waitingForAdoptedLogin
    check startup.adoptedByRequest
    check startup.classifyNodeLogin(6'u64) == NodeLoginOwner.Adopted

  test "the teardown ended and a session logged in: adopted directly":
    var startup = initStartupLogin(LoginState.None, seq = 4)
    check startup.loginRequestFailed(LOGIN_IN_PROGRESS_ERROR, reader(ending(5))) == LoginAdoption.WaitForGate
    check startup.recheckWaitingLogin(LoginStateDto(state: LoginState.LoggedIn, seq: 6,
      account: AccountDto(keyUid: "0xabc", name: "A"))) == LoginRecheck.AdoptedSession
    check not startup.needsRecheck

  test "the request is accepted (re-sent by the user meanwhile): no longer waiting":
    var startup = initStartupLogin(LoginState.None, seq = 4)
    check startup.loginRequestFailed(LOGIN_IN_PROGRESS_ERROR, reader(ending(5))) == LoginAdoption.WaitForGate
    startup.requestAccepted(6'u64)
    check not startup.waitingForGate
    check startup.recheckWaitingLogin(none(5)) == LoginRecheck.NotWaiting

  test "the try-again error is not a raw status-go error":
    check LOGIN_BUSY_TRY_AGAIN_ERROR != LOGIN_IN_PROGRESS_ERROR
    check LOGIN_BUSY_TRY_AGAIN_ERROR != ALREADY_LOGGED_IN_ERROR
    check not isLoginBusyError(LOGIN_BUSY_TRY_AGAIN_ERROR)
    check loginRequestBusyError(LOGIN_BUSY_TRY_AGAIN_ERROR) == ""

suite "startup login: a re-check after a failed node.login of the login that ended":

  test "its failed node.login was ignored before: replayed, admitted as adopted":
    var startup = initStartupLogin(LoginState.InProgress, seq = 4)
    check startup.classifyNodeLogin(5'u64, failed = true) == NodeLoginOwner.NotTheUIs
    check startup.recheckWaitingLogin(LoginStateDto(state: LoginState.None, seq: 5)) == LoginRecheck.EndedReplay
    check startup.classifyNodeLogin(5'u64, failed = true) == NodeLoginOwner.Adopted
    check not startup.waitingForAdoptedLogin

  test "an ignored node.login that succeeded: ended, nothing replayed":
    var startup = initStartupLogin(LoginState.InProgress, seq = 4)
    check startup.classifyNodeLogin(5'u64, failed = false) == NodeLoginOwner.NotTheUIs
    check startup.recheckWaitingLogin(LoginStateDto(state: LoginState.None, seq: 5)) == LoginRecheck.LoginEnded

  test "an ignored failed node.login of another seq: ended, nothing replayed":
    var startup = initStartupLogin(LoginState.InProgress, seq = 4)
    check startup.classifyNodeLogin(3'u64, failed = true) == NodeLoginOwner.NotTheUIs
    check startup.recheckWaitingLogin(LoginStateDto(state: LoginState.None, seq: 5)) == LoginRecheck.LoginEnded

  test "a replay keeps who adopted it: by the typed request":
    var startup = initStartupLogin(LoginState.None, seq = 0)
    startup.requestSent(silent = false)
    check startup.loginRequestFailed(LOGIN_IN_PROGRESS_ERROR,
      inProgress(1)) == LoginAdoption.Adopted
    check startup.classifyNodeLogin(2'u64, failed = true) == NodeLoginOwner.NotTheUIs
    check startup.recheckWaitingLogin(LoginStateDto(state: LoginState.None, seq: 2)) == LoginRecheck.EndedReplay
    check startup.adoptedByRequest

suite "startup login: the held request during a logged-out login's teardown":

  proc waitingAtGate(): StartupLogin =
    result = initStartupLogin(LoginState.None, seq = 4)
    result.requestSent(silent = false)
    doAssert result.loginRequestFailed(LOGIN_IN_PROGRESS_ERROR, reader(ending(5))) == LoginAdoption.WaitForGate

  test "the re-sent onboarding flow's own non-busy error is reported":
    var startup = waitingAtGate()
    check startup.recheckWaitingLogin(none(5)) == LoginRecheck.ResendRequest
    startup.requestSent(silent = false)
    let err = "createAccountAndLogin failed: database is locked"
    check resentRequestError(err) == err
    startup.requestFailed()
    check not startup.holdsRequest

  test "a busy error of the re-sent flow was handled by its rejection, not reported twice":
    check resentRequestError("createAccountAndLogin failed: a login is already in progress") == ""
    check resentRequestError("already logged in") == ""
    check resentRequestError("") == ""

  test "a keycard request is never held: try again, the card is not read again later":
    var startup = initStartupLogin(LoginState.None, seq = 4)
    startup.loginRequestSent(LoginMethod.Keycard, %*{"pin": "123456"})
    let adoption = startup.loginRequestFailed(LOGIN_IN_PROGRESS_ERROR, reader(ending(5)))
    check adoption == LoginAdoption.TryAgain
    check credentialUnverified(LOGIN_IN_PROGRESS_ERROR, adoption)
    check not startup.waitingForGate
    check not startup.needsRecheck
    check not startup.holdsRequest

  test "a keycard request refused without the teardown flag: try again too":
    var startup = initStartupLogin(LoginState.None, seq = 4)
    startup.loginRequestSent(LoginMethod.Keycard, %*{"pin": "123456"})
    check startup.loginRequestFailed(LOGIN_IN_PROGRESS_ERROR, reader(none(4))) == LoginAdoption.TryAgain

  test "password and mnemonic requests are still held":
    var startup = initStartupLogin(LoginState.None, seq = 4)
    startup.loginRequestSent(LoginMethod.Password, %*{"password": "x"})
    check startup.loginRequestFailed(LOGIN_IN_PROGRESS_ERROR, reader(ending(5))) == LoginAdoption.WaitForGate
    startup.loginRequestSent(LoginMethod.Mnemonic, %*{"mnemonic": "a b c"})
    check startup.loginRequestFailed(LOGIN_IN_PROGRESS_ERROR, reader(ending(5))) == LoginAdoption.WaitForGate

  test "the request is held while sent and during the wait":
    var startup = initStartupLogin(LoginState.None, seq = 4)
    startup.requestSent(silent = false)
    check startup.holdsRequest
    check startup.loginRequestFailed(LOGIN_IN_PROGRESS_ERROR, reader(ending(5))) == LoginAdoption.WaitForGate
    check startup.holdsRequest
    check startup.recheckWaitingLogin(ending(5)) == LoginRecheck.KeepWaiting
    check startup.holdsRequest
    check startup.recheckWaitingLogin(none(5)) == LoginRecheck.ResendRequest
    check startup.holdsRequest

  test "released once accepted":
    var startup = initStartupLogin(LoginState.None, seq = 4)
    startup.requestSent(silent = false)
    startup.requestAccepted(5'u64)
    check not startup.holdsRequest

  test "released on a non-busy failure":
    var startup = initStartupLogin(LoginState.None, seq = 4)
    startup.requestSent(silent = false)
    check startup.loginRequestFailed("incorrect password provided", reader(none(4))) == LoginAdoption.NotAdopted
    check not startup.holdsRequest

  test "released on a failure that never reached a rejection":
    var startup = initStartupLogin(LoginState.None, seq = 4)
    startup.requestSent(silent = false)
    startup.requestFailed()
    check not startup.holdsRequest

  test "released when the rejection adopts another login or session, or reads nothing":
    for dto in [LoginStateDto(state: LoginState.InProgress, seq: 6),
        LoginStateDto(state: LoginState.LoggedIn, seq: 6, account: AccountDto(keyUid: "0xabc", name: "A")),
        LoginStateDto(error: "service not connected")]:
      var startup = initStartupLogin(LoginState.None, seq = 4)
      startup.requestSent(silent = false)
      check startup.loginRequestFailed(LOGIN_IN_PROGRESS_ERROR, reader(dto)) != LoginAdoption.WaitForGate
      check not startup.holdsRequest

  test "released when the re-sent request is refused again":
    var startup = waitingAtGate()
    discard startup.recheckWaitingLogin(none(5))
    startup.requestSent(silent = false)
    check startup.loginRequestFailed(LOGIN_IN_PROGRESS_ERROR, reader(ending(5))) == LoginAdoption.TryAgain
    check not startup.holdsRequest

  test "released when the teardown ends into another login or session":
    var startup = waitingAtGate()
    check startup.recheckWaitingLogin(LoginStateDto(state: LoginState.InProgress, seq: 6)) == LoginRecheck.AdoptedLogin
    check not startup.holdsRequest
    var other = waitingAtGate()
    check other.recheckWaitingLogin(LoginStateDto(state: LoginState.LoggedIn, seq: 6,
      account: AccountDto(keyUid: "0xabc", name: "A"))) == LoginRecheck.AdoptedSession
    check not other.holdsRequest

  test "the teardown wait is capped: try again after the last re-check":
    var startup = waitingAtGate()
    for i in 1 ..< GATE_RECHECK_LIMIT:
      check startup.recheckWaitingLogin(ending(5)) == LoginRecheck.KeepWaiting
    check startup.recheckWaitingLogin(ending(5)) == LoginRecheck.TryAgain
    check not startup.waitingForGate
    check not startup.needsRecheck
    check not startup.holdsRequest
    check startup.recheckWaitingLogin(ending(5)) == LoginRecheck.NotWaiting

  test "failed reads count towards the cap":
    var startup = waitingAtGate()
    for i in 1 ..< GATE_RECHECK_LIMIT:
      check startup.recheckWaitingLogin(LoginStateDto(error: "service not connected")) == LoginRecheck.KeepWaiting
    check startup.recheckWaitingLogin(LoginStateDto(error: "service not connected")) == LoginRecheck.TryAgain

  test "a new request after the cap waits with a fresh count":
    var startup = waitingAtGate()
    for i in 1 .. GATE_RECHECK_LIMIT:
      discard startup.recheckWaitingLogin(ending(5))
    startup.requestSent(silent = false)
    check startup.loginRequestFailed(LOGIN_IN_PROGRESS_ERROR, reader(ending(5))) == LoginAdoption.WaitForGate
    check startup.recheckWaitingLogin(ending(5)) == LoginRecheck.KeepWaiting

  test "a gate wait begins with one short re-check, taken once":
    var startup = waitingAtGate()
    check startup.takeShortRecheck
    check not startup.takeShortRecheck

  test "also without the teardown flag":
    var startup = initStartupLogin(LoginState.None, seq = 4)
    startup.requestSent(silent = false)
    check startup.loginRequestFailed(LOGIN_IN_PROGRESS_ERROR, reader(none(4))) == LoginAdoption.WaitForGate
    check startup.takeShortRecheck

  test "no short re-check when nothing waits at the gate":
    var startup = initStartupLogin(LoginState.None, seq = 4)
    startup.requestSent(silent = false)
    check not startup.takeShortRecheck
    check startup.loginRequestFailed(LOGIN_IN_PROGRESS_ERROR,
      reader(LoginStateDto(state: LoginState.InProgress, seq: 6))) == LoginAdoption.Adopted
    check not startup.takeShortRecheck

  test "a short re-check not taken before the wait ended is dropped":
    var startup = waitingAtGate()
    startup.requestAccepted(6'u64)
    check not startup.takeShortRecheck

  # The lost-keycard flow sends its login through the module's login request: one request.
  test "a re-sent lost-keycard flow: its nested login request is still the re-sent one":
    var startup = waitingAtGate()
    check startup.recheckWaitingLogin(none(5)) == LoginRecheck.ResendRequest
    startup.requestSent(silent = false)
    startup.loginRequestSent(LoginMethod.Mnemonic, %*{"mnemonic": "m"}, continued = true)
    check startup.loginRequestFailed(LOGIN_IN_PROGRESS_ERROR, reader(ending(6))) == LoginAdoption.TryAgain

  test "a lost-keycard flow sent first: its nested login request may still wait at the gate":
    var startup = initStartupLogin(LoginState.None, seq = 4)
    startup.requestSent(silent = false)
    startup.loginRequestSent(LoginMethod.Mnemonic, %*{"mnemonic": "m"}, continued = true)
    check startup.loginRequestFailed(LOGIN_IN_PROGRESS_ERROR, reader(ending(5))) == LoginAdoption.WaitForGate

  test "a re-send with nothing held: the user's next request isn't taken as the re-sent one":
    var startup = waitingAtGate()
    check startup.recheckWaitingLogin(none(5)) == LoginRecheck.ResendRequest
    startup.resendDropped()
    check not startup.holdsRequest
    startup.requestSent(silent = false)
    check startup.loginRequestFailed(LOGIN_IN_PROGRESS_ERROR, reader(ending(6))) == LoginAdoption.WaitForGate

# The zero-onboarded profile is created by the app (CreateAccountAndLogin), no one typed
# anything: attributed like the silent "Stay logged in" request.
suite "startup login: the zero-onboarded profile's creation request":

  test "accepted: its node.login is the UI's own":
    var startup = initStartupLogin(LoginState.None, seq = 2)
    startup.zeroOnboardingRequestSent()
    startup.requestAccepted(3'u64)
    check startup.classifyNodeLogin(3'u64) == NodeLoginOwner.Own

  test "rejected as in progress: the running login is adopted, its failure stays silent":
    var startup = initStartupLogin(LoginState.None, seq = 0)
    startup.zeroOnboardingRequestSent()
    check startup.loginRequestFailed(LOGIN_IN_PROGRESS_ERROR, inProgress(1)) == LoginAdoption.Adopted
    check startup.classifyNodeLogin(1'u64, failed = true) == NodeLoginOwner.Adopted
    check not startup.adoptedByRequest

  test "rejected during a logged-out login's teardown: held, re-sent once it ended":
    var startup = initStartupLogin(LoginState.None, seq = 4)
    startup.zeroOnboardingRequestSent()
    check startup.holdsRequest
    check startup.loginRequestFailed(LOGIN_IN_PROGRESS_ERROR, reader(ending(5))) == LoginAdoption.WaitForGate
    check startup.recheckWaitingLogin(none(5)) == LoginRecheck.ResendRequest

  proc loggedIn(seq: uint64, keyUid: string): proc(): LoginStateDto =
    proc(): LoginStateDto =
      LoginStateDto(state: LoginState.LoggedIn, seq: seq, account: AccountDto(keyUid: keyUid))

  # The user starts another flow before or after the creation's node.login: that flow's
  # request is rejected, the logged-in session is the zero-onboarded one.
  test "another flow rejected by the zero-onboarded session: that session is recognised":
    var startup = initStartupLogin(LoginState.None, seq = 2)
    startup.zeroOnboardingRequestSent()
    startup.requestAccepted(3'u64)
    check startup.isZeroOnboardedLogin(3'u64)
    startup.requestSent(silent = false)
    check startup.loginRequestFailed(ALREADY_LOGGED_IN_ERROR, loggedIn(3, "0xzero")) == LoginAdoption.OwnSession
    check startup.adoptsZeroOnboardedSession

  test "the UI's own login of a listed profile: not the zero-onboarded session":
    var startup = initStartupLogin(LoginState.None, seq = 2)
    startup.requestSent(silent = false)
    startup.requestAccepted(3'u64)
    check not startup.isZeroOnboardedLogin(3'u64)
    startup.requestSent(silent = false)
    check startup.loginRequestFailed(ALREADY_LOGGED_IN_ERROR, loggedIn(3, "0xme")) == LoginAdoption.OwnSession
    check not startup.adoptsZeroOnboardedSession

  test "a zero-onboarded creation followed by another accepted login: that login's session is not it":
    var startup = initStartupLogin(LoginState.None, seq = 2)
    startup.zeroOnboardingRequestSent()
    startup.requestAccepted(3'u64)
    startup.requestSent(silent = false)
    startup.requestAccepted(4'u64)
    check not startup.isZeroOnboardedLogin(4'u64)
    startup.requestSent(silent = false)
    check startup.loginRequestFailed(ALREADY_LOGGED_IN_ERROR, loggedIn(4, "0xme")) == LoginAdoption.OwnSession
    check not startup.adoptsZeroOnboardedSession

  test "another session logged in: not the zero-onboarded one":
    var startup = initStartupLogin(LoginState.None, seq = 2)
    startup.zeroOnboardingRequestSent()
    startup.requestAccepted(3'u64)
    startup.requestSent(silent = false)
    check startup.loginRequestFailed(ALREADY_LOGGED_IN_ERROR, loggedIn(5, "0xother")) == LoginAdoption.AdoptedSession
    check not startup.adoptsZeroOnboardedSession

suite "startup login: a session adopted directly takes its own flow only":

  proc loggedIn(seq: uint64, keyUid: string): proc(): LoginStateDto =
    proc(): LoginStateDto =
      LoginStateDto(state: LoginState.LoggedIn, seq: seq, account: AccountDto(keyUid: keyUid))

  # As the module does on each accepted request, adopted session and node.login.
  proc accept(flow: var SessionFlow, startup: var StartupLogin, seq: uint64) =
    startup.requestAccepted(seq)
    flow.requestAccepted(seq, zeroOnboarded = startup.isZeroOnboardedLogin(seq))

  proc adopt(flow: var SessionFlow, startup: StartupLogin, own: bool) =
    flow.sessionAdopted(startup.lastLoginState.seq, startup.lastLoginState.account.keyUid, own)

  proc adopt(flow: var SessionFlow, startup: StartupLogin, adoption: LoginAdoption) =
    flow.adopt(startup, own = adoption == LoginAdoption.OwnSession)

  proc nodeLogin(flow: var SessionFlow, startup: var StartupLogin, seq: uint64) =
    let owner = startup.classifyNodeLogin(seq)
    flow.nodeLoggedIn(seq, own = owner == NodeLoginOwner.Own or startup.isZeroOnboardedLogin(seq))

  # The creation logged in, its messenger start failed; "Create profile" again is rejected.
  test "a creation's own session, its retry rejected: fresh":
    var startup = initStartupLogin(LoginState.None, seq = 1)
    var flow = SessionFlow(requested: OnboardingFlow.CreateProfileWithPassword)
    startup.requestSent(silent = false)
    flow.accept(startup, 2'u64)
    startup.requestSent(silent = false)
    let adoption = startup.loginRequestFailed(ALREADY_LOGGED_IN_ERROR, loggedIn(2, "0xnew"))
    check adoption == LoginAdoption.OwnSession
    flow.adopt(startup, adoption)
    check flow.marksProfileFresh()

  test "a creation's own session found by the gate re-check: fresh":
    var startup = initStartupLogin(LoginState.None, seq = 1)
    var flow = SessionFlow(requested: OnboardingFlow.CreateProfileWithPassword)
    startup.requestSent(silent = false)
    flow.accept(startup, 2'u64)
    startup.requestSent(silent = false)
    check startup.loginRequestFailed(LOGIN_IN_PROGRESS_ERROR,
      proc(): LoginStateDto = ending(2)) == LoginAdoption.WaitForGate
    let recheck = startup.recheckWaitingLogin(loggedIn(2, "0xnew")())
    check recheck == LoginRecheck.OwnSession
    flow.adopt(startup, own = true)
    check flow.marksProfileFresh()

  test "a creation rejected by another profile's session: not fresh":
    var startup = initStartupLogin(LoginState.None, seq = 1)
    var flow = SessionFlow(requested: OnboardingFlow.CreateProfileWithPassword)
    startup.requestSent(silent = false)
    let adoption = startup.loginRequestFailed(ALREADY_LOGGED_IN_ERROR, loggedIn(5, "0xother"))
    check adoption == LoginAdoption.AdoptedSession
    flow.adopt(startup, adoption)
    check not flow.marksProfileFresh()

  # A plain login rejected by the zero-onboarded creation's session: that session is fresh.
  test "the zero-onboarded creation's session adopted by another request: fresh":
    var startup = initStartupLogin(LoginState.None, seq = 2)
    var flow = SessionFlow()
    startup.zeroOnboardingRequestSent()
    flow.accept(startup, 3'u64)
    flow.loginRequested()
    startup.requestSent(silent = false)
    let adoption = startup.loginRequestFailed(ALREADY_LOGGED_IN_ERROR, loggedIn(3, "0xzero"))
    flow.adopt(startup, adoption)
    check flow.marksProfileFresh()

  test "the zero-onboarded creation's node.login: fresh":
    var startup = initStartupLogin(LoginState.None, seq = 2)
    var flow = SessionFlow()
    startup.zeroOnboardingRequestSent()
    flow.accept(startup, 3'u64)
    flow.nodeLogin(startup, 3'u64)
    check flow.marksProfileFresh()

  test "a plain login's own session: not fresh":
    var startup = initStartupLogin(LoginState.None, seq = 1)
    var flow = SessionFlow()
    flow.loginRequested()
    startup.requestSent(silent = false)
    flow.accept(startup, 2'u64)
    startup.requestSent(silent = false)
    let adoption = startup.loginRequestFailed(ALREADY_LOGGED_IN_ERROR, loggedIn(2, "0xme"))
    flow.adopt(startup, adoption)
    check not flow.marksProfileFresh()

  # A plain login of A logged in, its messenger start failed; "Create profile" is rejected.
  test "a plain login's own session, a creation rejected after its node.login: not fresh":
    var startup = initStartupLogin(LoginState.None, seq = 1)
    var flow = SessionFlow()
    flow.loginRequested()
    startup.requestSent(silent = false)
    flow.accept(startup, 2'u64)
    flow.nodeLogin(startup, 2'u64)
    flow.requested = OnboardingFlow.CreateProfileWithPassword
    startup.requestSent(silent = false)
    let adoption = startup.loginRequestFailed(ALREADY_LOGGED_IN_ERROR, loggedIn(2, "0xA"))
    check adoption == LoginAdoption.OwnSession
    flow.adopt(startup, adoption)
    check not flow.marksProfileFresh()

  # A creation logged in, its messenger start failed; a plain login retry is rejected.
  test "a creation's own session, a plain login rejected after its node.login: fresh":
    var startup = initStartupLogin(LoginState.None, seq = 1)
    var flow = SessionFlow(requested: OnboardingFlow.CreateProfileWithPassword)
    startup.requestSent(silent = false)
    flow.accept(startup, 2'u64)
    flow.nodeLogin(startup, 2'u64)
    flow.loginRequested()
    startup.requestSent(silent = false)
    let adoption = startup.loginRequestFailed(ALREADY_LOGGED_IN_ERROR, loggedIn(2, "0xnew"))
    check adoption == LoginAdoption.OwnSession
    flow.adopt(startup, adoption)
    check flow.marksProfileFresh()

  # A creation was accepted, its node.login failed; a local pairing then logs in its own
  # profile and the pairing's login request is rejected (OwnSession by the pairing's keyUid).
  test "a pairing's own session after a failed creation: not fresh":
    var startup = initStartupLogin(LoginState.None, seq = 1)
    var flow = SessionFlow(requested: OnboardingFlow.CreateProfileWithPassword)
    startup.requestSent(silent = false)
    flow.accept(startup, 2'u64)
    check startup.classifyNodeLogin(2, failed = true) == NodeLoginOwner.Own
    flow.nodeLoginFailed(2'u64)
    flow.requested = OnboardingFlow.LoginWithSyncing
    flow.pairingBegan("0xpaired")
    startup.requestSent(silent = false)
    let adoption = startup.loginRequestFailed(ALREADY_LOGGED_IN_ERROR, loggedIn(3, "0xpaired"),
      pairingKeyUid = "0xpaired")
    check adoption == LoginAdoption.OwnSession
    flow.adopt(startup, adoption)
    check not flow.marksProfileFresh()

suite "StartupLogin.loginAdopted":

  test "a login in progress at startup is adopted":
    check initStartupLogin(LoginState.InProgress, seq = 3).loginAdopted

  test "today's startup adopts nothing":
    check not initStartupLogin(LoginState.None, seq = 3).loginAdopted

  test "the UI's rejected request adopts the running login":
    var startup = initStartupLogin(LoginState.None, seq = 3)
    startup.requestAccepted(4'u64)
    discard startup.adoptRunningLogin(LoginState.InProgress, seq = 5)
    check startup.loginAdopted

  test "a rejection that adopts nothing keeps the UI's own login":
    var startup = initStartupLogin(LoginState.None, seq = 3)
    check startup.adoptRunningLogin(LoginState.None, seq = 3) == LoginAdoption.WaitForGate
    check not startup.loginAdopted

  test "a login the UI requests after the adopted one failed is the UI's own":
    var startup = initStartupLogin(LoginState.InProgress, seq = 3)
    check startup.classifyNodeLogin(3'u64) == NodeLoginOwner.Adopted
    startup.requestAccepted(4'u64)
    check not startup.loginAdopted

  test "a session adopted directly, not the flow's: adopted, its record kept current":
    var startup = initStartupLogin(LoginState.None, seq = 3)
    startup.requestAccepted(4'u64)
    check startup.loginRequestFailed("already logged in",
      proc(): LoginStateDto = LoginStateDto(state: LoginState.LoggedIn, seq: 5,
        account: AccountDto(keyUid: "0xboot", name: "A"))) == LoginAdoption.AdoptedSession
    check startup.loginAdopted

  test "the flow's own session adopted directly: its own tasks decide the record":
    var startup = initStartupLogin(LoginState.None, seq = 3)
    startup.requestAccepted(4'u64)
    check startup.loginRequestFailed("already logged in",
      proc(): LoginStateDto = LoginStateDto(state: LoginState.LoggedIn, seq: 4,
        account: AccountDto(keyUid: "0xme", name: "A"))) == LoginAdoption.OwnSession
    check not startup.loginAdopted

  test "the UI's own login still running: its own tasks decide the record":
    var startup = initStartupLogin(LoginState.None, seq = 3)
    startup.requestAccepted(4'u64)
    check startup.adoptRunningLogin(LoginState.InProgress, seq = 4) == LoginAdoption.OwnLoginRunning
    check not startup.loginAdopted

  test "a waited-for login found logged in on a re-check: adopted, its record kept current":
    var startup = initStartupLogin(LoginState.InProgress, seq = 3)
    check startup.recheckWaitingLogin(LoginStateDto(state: LoginState.LoggedIn, seq: 3,
      account: AccountDto(keyUid: "0xboot", name: "A"))) == LoginRecheck.AdoptedSession
    check startup.loginAdopted

suite "startup: a session of a profile signed out with automatic login suppressed":

  test "is logged out instead of resumed":
    check declinesStartupSession(LoginState.LoggedIn, autoLoginSuppressed = true)

  test "a session without suppression is resumed":
    check not declinesStartupSession(LoginState.LoggedIn, autoLoginSuppressed = false)

  test "nothing to log out without a session":
    check not declinesStartupSession(LoginState.None, autoLoginSuppressed = true)
    check not declinesStartupSession(LoginState.InProgress, autoLoginSuppressed = true)

suite "re-read: a session of a profile signed out with automatic login suppressed":

  proc loggedIn(seq: uint64, keyUid: string): LoginStateDto =
    LoginStateDto(state: LoginState.LoggedIn, seq: seq, account: AccountDto(keyUid: keyUid, name: "A"))

  proc suppressed(keyUid: string): bool = keyUid == "0xsignedout"

  test "found on a busy rejection: declined, not adopted":
    var startup = initStartupLogin(LoginState.None, seq = 0)
    check startup.loginRequestFailed("already logged in",
      proc(): LoginStateDto = loggedIn(1, "0xsignedout"),
      autoLoginSuppressed = suppressed) == LoginAdoption.DeclinedSession
    check not startup.ownsMessengerStart
    check not startup.loginAdopted
    check not startup.waitingForAdoptedLogin
    check credentialUnverified("already logged in", LoginAdoption.DeclinedSession)

  test "found by the re-check of a waited login: declined, the wait ends":
    var startup = initStartupLogin(LoginState.InProgress, seq = 3)
    check startup.recheckWaitingLogin(loggedIn(3, "0xsignedout"),
      autoLoginSuppressed = suppressed) == LoginRecheck.DeclinedSession
    check not startup.ownsMessengerStart
    check not startup.waitingForAdoptedLogin
    check startup.recheckWaitingLogin(loggedIn(3, "0xsignedout"),
      autoLoginSuppressed = suppressed) == LoginRecheck.NotWaiting

  test "another profile's session is adopted as before":
    var startup = initStartupLogin(LoginState.None, seq = 0)
    check startup.loginRequestFailed("already logged in",
      proc(): LoginStateDto = loggedIn(1, "0xother"),
      autoLoginSuppressed = suppressed) == LoginAdoption.AdoptedSession
    var waiting = initStartupLogin(LoginState.InProgress, seq = 3)
    check waiting.recheckWaitingLogin(loggedIn(3, "0xother"),
      autoLoginSuppressed = suppressed) == LoginRecheck.AdoptedSession

  test "the flow's own session is its own: an explicit login lifts the suppression":
    var startup = initStartupLogin(LoginState.None, seq = 0)
    startup.requestAccepted(3'u64)
    check startup.classifyNodeLogin(3'u64) == NodeLoginOwner.Own
    check startup.loginRequestFailed("already logged in",
      proc(): LoginStateDto = loggedIn(3, "0xsignedout"),
      autoLoginSuppressed = suppressed) == LoginAdoption.OwnSession

suite "startup: the decline of a signed-out profile's session":

  proc loggedIn(keyUid: string): LoginStateDto =
    LoginStateDto(state: LoginState.LoggedIn, seq: 1, account: AccountDto(keyUid: keyUid, name: "A"))

  proc suppressed(keyUid: string): bool = keyUid == "0xsignedout"

  test "logs the session out and reads the login state again":
    var logouts = 0
    let state = declineStartupSession(loggedIn("0xsignedout"), suppressed,
      proc(): string = (inc logouts; ""),
      readsInTurn(@[loggedIn("0xsignedout"), LoginStateDto(state: LoginState.None, seq: 1)]))
    check logouts == 1
    check state.state == LoginState.None

  test "a failed logout that still ended the session (none): not retried":
    var logouts = 0
    let state = declineStartupSession(loggedIn("0xsignedout"), suppressed,
      proc(): string = (inc logouts; "logout failed"),
      readsInTurn(@[loggedIn("0xsignedout"), LoginStateDto(state: LoginState.None, seq: 1)]))
    check logouts == 1
    check state.state == LoginState.None

  test "a failed logout, still logged in: retried once, then not resumed (none, seq kept)":
    var logouts = 0
    let state = declineStartupSession(loggedIn("0xsignedout"), suppressed,
      proc(): string = (inc logouts; "logout failed"),
      proc(): LoginStateDto = loggedIn("0xsignedout"))
    check logouts == 2
    check state.state == LoginState.None
    check state.seq == 1

  test "the profile logged in again between the logout and the re-read: not resumed (none, seq kept)":
    let state = declineStartupSession(loggedIn("0xsignedout"), suppressed,
      proc(): string = "",
      readsInTurn(@[loggedIn("0xsignedout"), LoginStateDto(state: LoginState.LoggedIn, seq: 2,
        account: AccountDto(keyUid: "0xsignedout", name: "A"))]))
    check state.state == LoginState.None
    check state.seq == 2

  test "another profile logged in between the logout and the re-read: kept as read":
    let state = declineStartupSession(loggedIn("0xsignedout"), suppressed,
      proc(): string = "",
      readsInTurn(@[loggedIn("0xsignedout"), LoginStateDto(state: LoginState.LoggedIn, seq: 2,
        account: AccountDto(keyUid: "0xother", name: "B"))]))
    check state.state == LoginState.LoggedIn
    check state.seq == 2
    check state.account.keyUid == "0xother"

  test "the app controller already declined it, still logged in: not logged out again (none, seq kept)":
    var logouts = 0
    var reads = 0
    let state = declineStartupSession(loggedIn("0xsignedout"), suppressed,
      proc(): string = (inc logouts; "logout failed"),
      proc(): LoginStateDto = (inc reads; loggedIn("0xsignedout")),
      declinedBefore = "0xsignedout")
    check logouts == 0
    check reads == 0
    check state.state == LoginState.None
    check state.seq == 1

  test "the app controller declined another profile's session: this one is declined as usual":
    var logouts = 0
    let state = declineStartupSession(loggedIn("0xsignedout"), suppressed,
      proc(): string = (inc logouts; ""),
      readsInTurn(@[loggedIn("0xsignedout"), LoginStateDto(state: LoginState.None, seq: 1)]),
      declinedBefore = "0xearlier")
    check logouts == 1
    check state.state == LoginState.None

  test "another profile's session is kept as read":
    var logouts = 0
    var reads = 0
    let state = declineStartupSession(loggedIn("0xother"), suppressed,
      proc(): string = (inc logouts; ""),
      proc(): LoginStateDto = (inc reads; LoginStateDto(state: LoginState.None)))
    check logouts == 0
    check reads == 0
    check state.state == LoginState.LoggedIn
    check state.account.keyUid == "0xother"

suite "after a login: the automatic-login suppression":

  test "an explicit login lifts it":
    var lifted: seq[string]
    check liftAutoLoginSuppression(loginAdopted = false, "0xsignedout",
      proc(keyUid: string): bool = true,
      proc(keyUid: string, value: bool): bool = (lifted.add(keyUid & ":" & $value); true))
    check lifted == @["0xsignedout:false"]

  test "an adopted login (the boot login) keeps it":
    var lifted: seq[string]
    check not liftAutoLoginSuppression(loginAdopted = true, "0xsignedout",
      proc(keyUid: string): bool = true,
      proc(keyUid: string, value: bool): bool = (lifted.add(keyUid); true))
    check lifted.len == 0

  test "nothing written for a profile without it":
    var lifted: seq[string]
    check not liftAutoLoginSuppression(loginAdopted = false, "0xother",
      proc(keyUid: string): bool = false,
      proc(keyUid: string, value: bool): bool = (lifted.add(keyUid); true))
    check lifted.len == 0

  test "a failed write reports it not lifted":
    check not liftAutoLoginSuppression(loginAdopted = false, "0xsignedout",
      proc(keyUid: string): bool = true,
      proc(keyUid: string, value: bool): bool = false)

suite "node.login: the login the UI didn't start, of a signed-out profile":

  proc suppressed(keyUid: string): bool = keyUid == "0xsignedout"

  proc loggedIn(seq: uint64, keyUid: string): LoginStateDto =
    LoginStateDto(state: LoginState.LoggedIn, seq: seq, account: AccountDto(keyUid: keyUid, name: "A"))

  test "in progress at startup, logged in: declined, no record kept, no error":
    var startup = initStartupLogin(LoginState.InProgress, seq = 3)
    let owner = startup.classifyNodeLogin(3'u64)
    check owner == NodeLoginOwner.Adopted
    check startup.declinesAdoptedLogin(owner, err = "", "0xsignedout", suppressed)
    check not startup.ownsMessengerStart
    check startup.declinedLoginError == ""

  test "adopted by the user's rejected request: declined with a try-again error":
    var startup = initStartupLogin(LoginState.None, seq = 0)
    check startup.adoptRunningLogin(LoginState.InProgress, 3) == LoginAdoption.Adopted
    let owner = startup.classifyNodeLogin(3'u64)
    check startup.declinesAdoptedLogin(owner, err = "", "0xsignedout", suppressed)
    check not startup.ownsMessengerStart
    check startup.declinedLoginError == DECLINED_LOGIN_RETRY_ERROR

  test "another profile's login is adopted":
    var startup = initStartupLogin(LoginState.InProgress, seq = 3)
    let owner = startup.classifyNodeLogin(3'u64)
    check not startup.declinesAdoptedLogin(owner, err = "", "0xother", suppressed)
    check startup.ownsMessengerStart

  test "a failed login is not declined, its failure is reported":
    var startup = initStartupLogin(LoginState.InProgress, seq = 3)
    let owner = startup.classifyNodeLogin(3'u64)
    check not startup.declinesAdoptedLogin(owner, err = "boom", "0xsignedout", suppressed)

  test "the UI's own login is an explicit login: never declined":
    var startup = initStartupLogin(LoginState.None, seq = 0)
    startup.requestAccepted(4'u64)
    let owner = startup.classifyNodeLogin(4'u64)
    check owner == NodeLoginOwner.Own
    check not startup.declinesAdoptedLogin(owner, err = "", "0xsignedout", suppressed)
    check startup.ownsMessengerStart

suite "a declined session: the user's dropped login request":

  proc suppressed(keyUid: string): bool = keyUid == "0xsignedout"

  proc loggedIn(seq: uint64, keyUid: string): LoginStateDto =
    LoginStateDto(state: LoginState.LoggedIn, seq: seq, account: AccountDto(keyUid: keyUid, name: "A"))

  test "declined on the request's busy rejection: try again":
    var startup = initStartupLogin(LoginState.None, seq = 0)
    check startup.loginRequestFailed("already logged in",
      proc(): LoginStateDto = loggedIn(1, "0xsignedout"),
      autoLoginSuppressed = suppressed) == LoginAdoption.DeclinedSession
    check startup.declinedLoginError == DECLINED_LOGIN_RETRY_ERROR

  test "declined on the re-check of a login the request adopted: try again":
    var startup = initStartupLogin(LoginState.None, seq = 0)
    check startup.adoptRunningLogin(LoginState.InProgress, 3) == LoginAdoption.Adopted
    check startup.recheckWaitingLogin(loggedIn(3, "0xsignedout"),
      autoLoginSuppressed = suppressed) == LoginRecheck.DeclinedSession
    check startup.declinedLoginError == DECLINED_LOGIN_RETRY_ERROR

  test "declined on the re-check of the startup login, nothing requested: no error":
    var startup = initStartupLogin(LoginState.InProgress, seq = 3)
    check startup.recheckWaitingLogin(loggedIn(3, "0xsignedout"),
      autoLoginSuppressed = suppressed) == LoginRecheck.DeclinedSession
    check startup.declinedLoginError == ""

  # The silent "Stay logged in" request: the user typed nothing, nothing to try again.
  test "the silent request declined on its busy rejection: no error":
    var startup = initStartupLogin(LoginState.None, seq = 0)
    startup.requestSent(silent = true)
    check startup.loginRequestFailed("already logged in",
      proc(): LoginStateDto = loggedIn(1, "0xsignedout"),
      autoLoginSuppressed = suppressed) == LoginAdoption.DeclinedSession
    check startup.declinedLoginError == ""

  test "the silent request's adopted login declined on the re-check: no error":
    var startup = initStartupLogin(LoginState.None, seq = 0)
    startup.requestSent(silent = true)
    check startup.loginRequestFailed("a login is already in progress",
      proc(): LoginStateDto = LoginStateDto(state: LoginState.InProgress, seq: 3)) == LoginAdoption.Adopted
    check startup.recheckWaitingLogin(loggedIn(3, "0xsignedout"),
      autoLoginSuppressed = suppressed) == LoginRecheck.DeclinedSession
    check startup.declinedLoginError == ""

  test "the silent request's adopted login declined on its node.login: no error":
    var startup = initStartupLogin(LoginState.None, seq = 0)
    startup.requestSent(silent = true)
    check startup.loginRequestFailed("a login is already in progress",
      proc(): LoginStateDto = LoginStateDto(state: LoginState.InProgress, seq: 3)) == LoginAdoption.Adopted
    let owner = startup.classifyNodeLogin(3'u64)
    check startup.declinesAdoptedLogin(owner, err = "", "0xsignedout", suppressed)
    check startup.declinedLoginError == ""

suite "a declined session: its logout":

  proc suppressed(keyUid: string): bool = keyUid == "0xsignedout"

  proc loggedIn(seq: uint64, keyUid: string): LoginStateDto =
    LoginStateDto(state: LoginState.LoggedIn, seq: seq, account: AccountDto(keyUid: keyUid, name: "A"))

  proc stillLoggedIn(): LoginStateDto = loggedIn(1, "0xsignedout")

  test "logged out on the first try: one read before it, no retry":
    var logouts = 0
    var reads = 0
    check logOutDeclinedSession("0xsignedout", 1, proc(): string = (inc logouts; ""),
      proc(): LoginStateDto = (inc reads; stillLoggedIn()))
    check logouts == 1
    check reads == 1

  # A queued node.login of A handled after A signed out and B logged in
  test "another profile already logged in before the first logout: not logged out, it stays":
    var logouts = 0
    check logOutDeclinedSession("0xsignedout", 1, proc(): string = (inc logouts; ""),
      proc(): LoginStateDto = loggedIn(2, "0xother"))
    check logouts == 0

  test "the same profile's later session (newer seq): not logged out, it stays":
    var logouts = 0
    check logOutDeclinedSession("0xsignedout", 1, proc(): string = (inc logouts; ""),
      proc(): LoginStateDto = loggedIn(2, "0xsignedout"))
    check logouts == 0

  test "already ended (none): no logout":
    var logouts = 0
    check logOutDeclinedSession("0xsignedout", 1, proc(): string = (inc logouts; ""),
      proc(): LoginStateDto = LoginStateDto(state: LoginState.None, seq: 1))
    check logouts == 0

  # status-go's logout sets the login state to none before it returns its error.
  test "a failed logout that ended the session (none): logged out, not retried":
    var logouts = 0
    check logOutDeclinedSession("0xsignedout", 1, proc(): string = (inc logouts; "logout failed"),
      readsInTurn(@[stillLoggedIn(), LoginStateDto(state: LoginState.None, seq: 1)]))
    check logouts == 1

  test "a failed logout, still logged in: retried once":
    var logouts = 0
    check logOutDeclinedSession("0xsignedout", 1,
      proc(): string = (inc logouts; (if logouts == 1: "logout failed" else: "")),
      stillLoggedIn)
    check logouts == 2

  test "failed twice, still logged in: not logged out":
    var logouts = 0
    check not logOutDeclinedSession("0xsignedout", 1, proc(): string = (inc logouts; "logout failed"),
      stillLoggedIn)
    check logouts == 2

  test "the login state can't be read: never logged out blind, not logged out":
    var logouts = 0
    check not logOutDeclinedSession("0xsignedout", 1, proc(): string = (inc logouts; ""),
      proc(): LoginStateDto = LoginStateDto(error: "read failed"))
    check logouts == 0

  test "a failed read, then still logged in: logged out on the retry":
    var logouts = 0
    check logOutDeclinedSession("0xsignedout", 1, proc(): string = (inc logouts; ""),
      readsInTurn(@[LoginStateDto(error: "read failed"), stillLoggedIn()]))
    check logouts == 1

  # The declined session ended, another profile's session replaced it: never signed out.
  test "a failed logout, another profile logged in since: not retried":
    var logouts = 0
    check logOutDeclinedSession("0xsignedout", 1, proc(): string = (inc logouts; "logout failed"),
      readsInTurn(@[stillLoggedIn(), loggedIn(2, "0xother")]))
    check logouts == 1

  test "the user's dropped request, the failed logout ended the session: try again":
    var startup = initStartupLogin(LoginState.None, seq = 0)
    check startup.loginRequestFailed("already logged in",
      proc(): LoginStateDto = loggedIn(1, "0xsignedout"),
      autoLoginSuppressed = suppressed) == LoginAdoption.DeclinedSession
    let loggedOut = logOutDeclinedSession("0xsignedout", 1, proc(): string = "logout failed",
      readsInTurn(@[stillLoggedIn(), LoginStateDto(state: LoginState.None, seq: 1)]))
    check startup.declinedLoginError(loggedOut) == DECLINED_LOGIN_RETRY_ERROR

  test "the user's dropped request, the session still logged in: a sign-out error, not try again":
    var startup = initStartupLogin(LoginState.None, seq = 0)
    check startup.loginRequestFailed("already logged in",
      proc(): LoginStateDto = loggedIn(1, "0xsignedout"),
      autoLoginSuppressed = suppressed) == LoginAdoption.DeclinedSession
    check startup.declinedLoginError(loggedOut = false) == DECLINED_LOGOUT_FAILED_ERROR
    check startup.declinedLoginError(loggedOut = true) == DECLINED_LOGIN_RETRY_ERROR

  test "nothing requested, the session still logged in: no error":
    var startup = initStartupLogin(LoginState.InProgress, seq = 3)
    check startup.recheckWaitingLogin(loggedIn(3, "0xsignedout"),
      autoLoginSuppressed = suppressed) == LoginRecheck.DeclinedSession
    check startup.declinedLoginError(loggedOut = false) == ""

# The silent flag comes from the login screen's "autoLogin" mark: a biometric DEK login
# declined by a signed-out profile's session shows the error, the auto-login stays silent.
suite "a declined session: the request marked by the login screen":

  proc suppressed(keyUid: string): bool = keyUid == "0xsignedout"

  proc loggedIn(seq: uint64, keyUid: string): LoginStateDto =
    LoginStateDto(state: LoginState.LoggedIn, seq: seq, account: AccountDto(keyUid: keyUid, name: "A"))

  proc declinedOnBusyRejection(data: JsonNode): StartupLogin =
    result = initStartupLogin(LoginState.None, seq = 0)
    result.requestSent(silent = isSilentLoginRequest(data))
    check result.loginRequestFailed("already logged in",
      proc(): LoginStateDto = loggedIn(1, "0xsignedout"),
      autoLoginSuppressed = suppressed) == LoginAdoption.DeclinedSession

  test "a biometric DEK login: try again, or the sign-out error":
    let startup = declinedOnBusyRejection(%*{"dek": "ab"})
    check startup.declinedLoginError(loggedOut = true) == DECLINED_LOGIN_RETRY_ERROR
    check startup.declinedLoginError(loggedOut = false) == DECLINED_LOGOUT_FAILED_ERROR

  test "the auto-login: no error, even when the logout failed":
    let startup = declinedOnBusyRejection(%*{"dek": "ab", "autoLogin": true})
    check startup.declinedLoginError(loggedOut = true) == ""
    check startup.declinedLoginError(loggedOut = false) == ""

  test "a biometric DEK login's adopted login declined on its node.login: the error":
    var startup = initStartupLogin(LoginState.None, seq = 0)
    startup.requestSent(silent = isSilentLoginRequest(%*{"dek": "ab"}))
    check startup.loginRequestFailed("a login is already in progress",
      proc(): LoginStateDto = LoginStateDto(state: LoginState.InProgress, seq: 3)) == LoginAdoption.Adopted
    let owner = startup.classifyNodeLogin(3'u64)
    check startup.declinesAdoptedLogin(owner, err = "", "0xsignedout", suppressed)
    check startup.declinedLoginError(loggedOut = false) == DECLINED_LOGOUT_FAILED_ERROR

# Neither read of the login state worked: never logged out blind, and the session may still be
# logged in. Not silent: the sign-out error shows whether or not a request was dropped.
suite "a declined session: the login state never read":

  proc suppressed(keyUid: string): bool = keyUid == "0xsignedout"

  proc loggedIn(seq: uint64, keyUid: string): LoginStateDto =
    LoginStateDto(state: LoginState.LoggedIn, seq: seq, account: AccountDto(keyUid: keyUid, name: "A"))

  proc unreadable(): LoginStateDto = LoginStateDto(error: "read failed")

  test "two failed reads: not logged out, the state unread":
    var stateUnread = false
    var logouts = 0
    check not logOutDeclinedSession("0xsignedout", 1, proc(): string = (inc logouts; ""),
      unreadable, stateUnread)
    check logouts == 0
    check stateUnread

  test "a failed logout, then a failed read: the state unread":
    var stateUnread = false
    check not logOutDeclinedSession("0xsignedout", 1, proc(): string = "logout failed",
      readsInTurn(@[loggedIn(1, "0xsignedout"), unreadable()]), stateUnread)
    check stateUnread

  test "failed twice, still logged in: the state was read":
    var stateUnread = true
    check not logOutDeclinedSession("0xsignedout", 1, proc(): string = "logout failed",
      proc(): LoginStateDto = loggedIn(1, "0xsignedout"), stateUnread)
    check not stateUnread

  test "a failed read, then logged out: the state was read":
    var stateUnread = true
    check logOutDeclinedSession("0xsignedout", 1, proc(): string = "",
      readsInTurn(@[unreadable(), loggedIn(1, "0xsignedout")]), stateUnread)
    check not stateUnread

  test "nothing requested: the sign-out error":
    var startup = initStartupLogin(LoginState.InProgress, seq = 3)
    check startup.recheckWaitingLogin(loggedIn(3, "0xsignedout"),
      autoLoginSuppressed = suppressed) == LoginRecheck.DeclinedSession
    check startup.declinedLoginError(loggedOut = false, stateUnread = true) == DECLINED_LOGOUT_FAILED_ERROR

  test "the user's dropped request: the sign-out error":
    var startup = initStartupLogin(LoginState.None, seq = 0)
    check startup.loginRequestFailed("already logged in",
      proc(): LoginStateDto = loggedIn(1, "0xsignedout"),
      autoLoginSuppressed = suppressed) == LoginAdoption.DeclinedSession
    check startup.declinedLoginError(loggedOut = false, stateUnread = true) == DECLINED_LOGOUT_FAILED_ERROR

  test "the auto-login: the sign-out error":
    var startup = initStartupLogin(LoginState.None, seq = 0)
    startup.requestSent(silent = isSilentLoginRequest(%*{"dek": "ab", "autoLogin": true}))
    check startup.loginRequestFailed("already logged in",
      proc(): LoginStateDto = loggedIn(1, "0xsignedout"),
      autoLoginSuppressed = suppressed) == LoginAdoption.DeclinedSession
    check startup.declinedLoginError(loggedOut = false, stateUnread = true) == DECLINED_LOGOUT_FAILED_ERROR

suite "a declined session: nothing adopted or admitted is left":

  proc suppressed(keyUid: string): bool = keyUid == "0xsignedout"

  proc loggedIn(seq: uint64, keyUid: string): LoginStateDto =
    LoginStateDto(state: LoginState.LoggedIn, seq: seq, account: AccountDto(keyUid: keyUid, name: "A"))

  test "declined on its node.login":
    var startup = initStartupLogin(LoginState.InProgress, seq = 3)
    let owner = startup.classifyNodeLogin(3'u64)
    check startup.declinesAdoptedLogin(owner, err = "", "0xsignedout", suppressed)
    check not startup.loginAdopted
    check not startup.ownsMessengerStart

  test "declined on the re-check of a waited login":
    var startup = initStartupLogin(LoginState.InProgress, seq = 3)
    check startup.recheckWaitingLogin(loggedIn(3, "0xsignedout"),
      autoLoginSuppressed = suppressed) == LoginRecheck.DeclinedSession
    check not startup.loginAdopted
    check not startup.ownsMessengerStart

  test "declined on a busy rejection after an admitted login":
    var startup = initStartupLogin(LoginState.InProgress, seq = 3)
    discard startup.classifyNodeLogin(3'u64)
    check startup.loginRequestFailed("already logged in",
      proc(): LoginStateDto = loggedIn(4, "0xsignedout"),
      autoLoginSuppressed = suppressed) == LoginAdoption.DeclinedSession
    check not startup.loginAdopted
    check not startup.ownsMessengerStart

# The wait for a logged-out login's teardown never re-sends over, or adopts, a session of a
# profile signed out with automatic login suppressed: it is declined like on any re-read.
suite "the teardown wait: a session of a profile signed out with automatic login suppressed":

  proc suppressed(keyUid: string): bool = keyUid == "0xsignedout"

  proc loggedIn(seq: uint64, keyUid: string): LoginStateDto =
    LoginStateDto(state: LoginState.LoggedIn, seq: seq, account: AccountDto(keyUid: keyUid, name: "A"))

  proc ending(seq: uint64): proc(): LoginStateDto =
    proc(): LoginStateDto = LoginStateDto(state: LoginState.None, seq: seq, endingLoggedOut: true)

  test "found by the wait's re-check: declined, nothing re-sent, try again":
    var startup = initStartupLogin(LoginState.None, seq = 4)
    startup.requestSent(silent = false)
    check startup.loginRequestFailed(LOGIN_IN_PROGRESS_ERROR, ending(5),
      autoLoginSuppressed = suppressed) == LoginAdoption.WaitForGate
    check startup.recheckWaitingLogin(loggedIn(6, "0xsignedout"),
      autoLoginSuppressed = suppressed) == LoginRecheck.DeclinedSession
    check not startup.waitingForGate
    check not startup.needsRecheck
    check not startup.loginAdopted
    check startup.declinedLoginError == DECLINED_LOGIN_RETRY_ERROR
    check startup.recheckWaitingLogin(LoginStateDto(state: LoginState.None, seq: 6),
      autoLoginSuppressed = suppressed) == LoginRecheck.NotWaiting

  test "the silent request's wait finds it: declined, no error":
    var startup = initStartupLogin(LoginState.None, seq = 4)
    startup.requestSent(silent = true)
    check startup.loginRequestFailed(LOGIN_IN_PROGRESS_ERROR, ending(5),
      autoLoginSuppressed = suppressed) == LoginAdoption.WaitForGate
    check startup.recheckWaitingLogin(loggedIn(6, "0xsignedout"),
      autoLoginSuppressed = suppressed) == LoginRecheck.DeclinedSession
    check startup.declinedLoginError == ""

  test "the re-sent request lands on it: the decline path, not try again":
    var startup = initStartupLogin(LoginState.None, seq = 4)
    startup.requestSent(silent = false)
    check startup.loginRequestFailed(LOGIN_IN_PROGRESS_ERROR, ending(5),
      autoLoginSuppressed = suppressed) == LoginAdoption.WaitForGate
    check startup.recheckWaitingLogin(LoginStateDto(state: LoginState.None, seq: 5),
      autoLoginSuppressed = suppressed) == LoginRecheck.ResendRequest
    startup.requestSent(silent = false)
    let adoption = startup.loginRequestFailed(ALREADY_LOGGED_IN_ERROR,
      proc(): LoginStateDto = loggedIn(6, "0xsignedout"), autoLoginSuppressed = suppressed)
    check adoption == LoginAdoption.DeclinedSession
    check credentialUnverified(ALREADY_LOGGED_IN_ERROR, adoption)
    check startup.declinedLoginError == DECLINED_LOGIN_RETRY_ERROR
    check not startup.needsRecheck

  test "declined by the wait's re-check: the held request is released":
    var startup = initStartupLogin(LoginState.None, seq = 4)
    startup.requestSent(silent = false)
    check startup.loginRequestFailed(LOGIN_IN_PROGRESS_ERROR, ending(5),
      autoLoginSuppressed = suppressed) == LoginAdoption.WaitForGate
    check startup.holdsRequest
    check startup.recheckWaitingLogin(loggedIn(6, "0xsignedout"),
      autoLoginSuppressed = suppressed) == LoginRecheck.DeclinedSession
    check not startup.holdsRequest

  test "declined on the rejection itself: the request is released":
    var startup = initStartupLogin(LoginState.None, seq = 4)
    startup.requestSent(silent = false)
    check startup.loginRequestFailed(ALREADY_LOGGED_IN_ERROR,
      proc(): LoginStateDto = loggedIn(6, "0xsignedout"),
      autoLoginSuppressed = suppressed) == LoginAdoption.DeclinedSession
    check not startup.holdsRequest

  test "a keycard request refused by it: declined, never held":
    var startup = initStartupLogin(LoginState.None, seq = 4)
    startup.loginRequestSent(LoginMethod.Keycard, %*{"pin": "123456"})
    check not startup.holdsRequest
    let adoption = startup.loginRequestFailed(ALREADY_LOGGED_IN_ERROR,
      proc(): LoginStateDto = loggedIn(6, "0xsignedout"), autoLoginSuppressed = suppressed)
    check adoption == LoginAdoption.DeclinedSession
    check not startup.holdsRequest
    check not startup.waitingForGate
    check not startup.needsRecheck

  test "another profile's session found by the wait: adopted":
    var startup = initStartupLogin(LoginState.None, seq = 4)
    startup.requestSent(silent = false)
    check startup.loginRequestFailed(LOGIN_IN_PROGRESS_ERROR, ending(5),
      autoLoginSuppressed = suppressed) == LoginAdoption.WaitForGate
    check startup.recheckWaitingLogin(loggedIn(6, "0xother"),
      autoLoginSuppressed = suppressed) == LoginRecheck.AdoptedSession

# The UI dies between the user's own login and its messenger start: the restarted UI must not
# decline that session, so the explicit login lifts the suppression at its node.login.
suite "startup login: an explicit login, known at its node.login":

  proc loggedIn(seq: uint64, keyUid: string): proc(): LoginStateDto =
    proc(): LoginStateDto =
      LoginStateDto(state: LoginState.LoggedIn, seq: seq, account: AccountDto(keyUid: keyUid))

  test "the UI's own node.login: explicit, the suppression is lifted before the messenger starts":
    var startup = initStartupLogin(LoginState.None, seq = 1)
    var suppressed = true
    startup.requestSent(silent = false)
    startup.requestAccepted(2'u64)
    check not startup.explicitLogin
    check startup.classifyNodeLogin(2'u64) == NodeLoginOwner.Own
    check startup.explicitLogin
    check liftAutoLoginSuppression(not startup.explicitLogin, "0xme",
      proc(keyUid: string): bool = suppressed,
      proc(keyUid: string, value: bool): bool =
        suppressed = value
        true)
    check not suppressed

  test "the UI's own session adopted directly: explicit":
    var startup = initStartupLogin(LoginState.None, seq = 1)
    startup.requestSent(silent = false)
    startup.requestAccepted(2'u64)
    startup.requestSent(silent = false)
    check startup.loginRequestFailed(ALREADY_LOGGED_IN_ERROR, loggedIn(2, "0xme")) == LoginAdoption.OwnSession
    check startup.explicitLogin

  test "an adopted login's node.login: not explicit":
    var startup = initStartupLogin(LoginState.InProgress, seq = 3)
    check startup.classifyNodeLogin(3'u64) == NodeLoginOwner.Adopted
    check not startup.explicitLogin

  test "another profile's session adopted directly: not explicit":
    var startup = initStartupLogin(LoginState.None, seq = 1)
    startup.requestSent(silent = false)
    check startup.loginRequestFailed(ALREADY_LOGGED_IN_ERROR, loggedIn(5, "0xother")) == LoginAdoption.AdoptedSession
    check not startup.explicitLogin

  test "a declined adopted login: not explicit":
    var startup = initStartupLogin(LoginState.InProgress, seq = 3)
    let owner = startup.classifyNodeLogin(3'u64)
    check startup.declinesAdoptedLogin(owner, "", "0xout", proc(keyUid: string): bool = true)
    check not startup.explicitLogin
