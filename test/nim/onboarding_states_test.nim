import unittest

import app/modules/onboarding/states
import app/modules/onboarding/startup_login
import app_service/service/accounts/dto/accounts

suite "OnboardingFlow fresh profile classification":

  test "only profile creation flows create fresh profiles":
    for flow in OnboardingFlow:
      case flow:
      of OnboardingFlow.CreateProfileWithPassword,
         OnboardingFlow.CreateProfileWithSeedphrase,
         OnboardingFlow.CreateProfileWithKeycardNewSeedphrase,
         OnboardingFlow.CreateProfileWithKeycardExistingSeedphrase:
        check flow.createsFreshProfile()
      else:
        check not flow.createsFreshProfile()
suite "SessionFlow: the flow of the session that logged in":

  # The login's messenger start fails and retries. The user picks "Create profile"
  # meanwhile, whose login is rejected: the retry's success must not mark the
  # existing profile fresh.
  test "a flow picked after the node login doesn't apply to the logged-in session":
    var flow = SessionFlow()
    flow.loginRequested()
    flow.requestAccepted(1)
    flow.nodeLoggedIn(1, own = true)
    flow.requested = OnboardingFlow.CreateProfileWithPassword
    check not flow.marksProfileFresh()

  test "a created profile logged in is fresh":
    var flow = SessionFlow()
    flow.requested = OnboardingFlow.CreateProfileWithPassword
    flow.requestAccepted(1)
    flow.nodeLoggedIn(1, own = true)
    check flow.marksProfileFresh()

  # A rejected creation, then a plain login of an existing profile
  test "a plain login request after a creation creates nothing":
    var flow = SessionFlow()
    flow.requested = OnboardingFlow.CreateProfileWithPassword
    flow.loginRequested()
    flow.requestAccepted(1)
    flow.nodeLoggedIn(1, own = true)
    check not flow.marksProfileFresh()

  test "nothing is fresh before a node login":
    var flow = SessionFlow()
    flow.requested = OnboardingFlow.CreateProfileWithPassword
    flow.requestAccepted(1)
    check not flow.marksProfileFresh()

  test "a node.login takes the flow of its own seq only":
    var flow = SessionFlow()
    flow.requested = OnboardingFlow.CreateProfileWithPassword
    flow.requestAccepted(1)
    flow.loginRequested()
    flow.requestAccepted(2)
    flow.nodeLoggedIn(2, own = true)
    check not flow.marksProfileFresh()
    flow.nodeLoggedIn(1, own = true)
    check flow.marksProfileFresh()

  test "a failed node.login or a logout drops its seq's flow":
    var flow = SessionFlow()
    flow.requested = OnboardingFlow.CreateProfileWithPassword
    flow.requestAccepted(1)
    flow.requestAccepted(2)
    flow.nodeLoginFailed(1)
    flow.nodeLoggedIn(1, own = true)
    check not flow.marksProfileFresh()
    flow.loggedOut()
    flow.nodeLoggedIn(2, own = true)
    check not flow.marksProfileFresh()

# A session adopted directly, with no node.login for the UI, takes the flow like a node.login.
suite "SessionFlow: a session adopted directly":

  test "another login's session drops the flow of an earlier own session":
    var flow = SessionFlow(requested: OnboardingFlow.CreateProfileWithPassword)
    flow.requestAccepted(1)
    flow.nodeLoggedIn(1, own = true)
    check flow.marksProfileFresh()
    flow.sessionAdopted(2, "", own = false)
    check not flow.marksProfileFresh()

  test "the UI's own session takes the flow of its accepted login, not of a later request":
    var flow = SessionFlow(requested: OnboardingFlow.CreateProfileWithPassword)
    flow.requestAccepted(4)
    flow.loginRequested()
    flow.sessionAdopted(4, "", own = true)
    check flow.marksProfileFresh()

  test "own, with no accepted login of that seq: creates nothing":
    var flow = SessionFlow(requested: OnboardingFlow.CreateProfileWithPassword)
    flow.sessionAdopted(4, "", own = true)
    check not flow.marksProfileFresh()

proc readLoginState(dto: LoginStateDto): proc(): LoginStateDto =
  proc(): LoginStateDto = dto

# A creation's request is busy-rejected because another login runs (e.g. a boot login of an
# existing profile): that login's node.login is adopted and must not mark its profile fresh.
suite "SessionFlow: the node.login of a login the UI adopted":

  test "a rejected creation adopts a login in progress: its node.login creates nothing":
    var startup = initStartupLogin(LoginState.None, 0)
    var flow = SessionFlow(requested: OnboardingFlow.CreateProfileWithPassword)
    startup.requestSent(silent = false)
    check startup.loginRequestFailed(LOGIN_IN_PROGRESS_ERROR,
      readLoginState(LoginStateDto(state: LoginState.InProgress, seq: 5))) == LoginAdoption.Adopted
    let owner = startup.classifyNodeLogin(5)
    check owner == NodeLoginOwner.Adopted
    flow.nodeLoggedIn(5, own = owner == NodeLoginOwner.Own)
    check not flow.marksProfileFresh()

  test "a rejected creation waits for a teardown, then adopts the next login: it creates nothing":
    var startup = initStartupLogin(LoginState.None, 0)
    var flow = SessionFlow(requested: OnboardingFlow.CreateProfileWithPassword)
    startup.requestSent(silent = false)
    check startup.loginRequestFailed(LOGIN_IN_PROGRESS_ERROR, readLoginState(
      LoginStateDto(state: LoginState.None, seq: 4, endingLoggedOut: true))) == LoginAdoption.WaitForGate
    check startup.recheckWaitingLogin(
      LoginStateDto(state: LoginState.InProgress, seq: 6)) == LoginRecheck.AdoptedLogin
    flow.nodeLoggedIn(6, own = startup.classifyNodeLogin(6) == NodeLoginOwner.Own)
    check not flow.marksProfileFresh()

  test "a creation picked while a login runs at startup: that login creates nothing":
    var startup = initStartupLogin(LoginState.InProgress, 3)
    var flow = SessionFlow(requested: OnboardingFlow.CreateProfileWithPassword)
    startup.requestSent(silent = false)
    check startup.loginRequestFailed(LOGIN_IN_PROGRESS_ERROR,
      readLoginState(LoginStateDto(state: LoginState.InProgress, seq: 3))) == LoginAdoption.Adopted
    flow.nodeLoggedIn(3, own = startup.classifyNodeLogin(3) == NodeLoginOwner.Own)
    check not flow.marksProfileFresh()

  test "the creation's own accepted login is fresh":
    var startup = initStartupLogin(LoginState.None, 0)
    var flow = SessionFlow(requested: OnboardingFlow.CreateProfileWithPassword)
    startup.requestSent(silent = false)
    startup.requestAccepted(2)
    flow.requestAccepted(2)
    let owner = startup.classifyNodeLogin(2)
    check owner == NodeLoginOwner.Own
    flow.nodeLoggedIn(2, own = owner == NodeLoginOwner.Own)
    check flow.marksProfileFresh()

# A request rejected while the UI's own accepted login still runs (OwnLoginRunning): that
# login's node.login takes the flow of its own request, never the rejected one's.
suite "SessionFlow: the UI's own login running when another request is rejected":

  test "a plain login runs, a creation is rejected: its node.login is not fresh":
    var startup = initStartupLogin(LoginState.None, 0)
    var flow = SessionFlow()
    flow.loginRequested()
    startup.requestSent(silent = false)
    startup.requestAccepted(5)
    flow.requestAccepted(5)
    flow.requested = OnboardingFlow.CreateProfileWithPassword
    startup.requestSent(silent = false)
    check startup.loginRequestFailed(LOGIN_IN_PROGRESS_ERROR,
      readLoginState(LoginStateDto(state: LoginState.InProgress, seq: 5))) == LoginAdoption.OwnLoginRunning
    let owner = startup.classifyNodeLogin(5)
    check owner == NodeLoginOwner.Own
    flow.nodeLoggedIn(5, own = owner == NodeLoginOwner.Own)
    check not flow.marksProfileFresh()

  test "a creation runs, a plain login is rejected: its node.login is fresh":
    var startup = initStartupLogin(LoginState.None, 0)
    var flow = SessionFlow(requested: OnboardingFlow.CreateProfileWithPassword)
    startup.requestSent(silent = false)
    startup.requestAccepted(5)
    flow.requestAccepted(5)
    flow.loginRequested()
    startup.requestSent(silent = false)
    check startup.loginRequestFailed(LOGIN_IN_PROGRESS_ERROR,
      readLoginState(LoginStateDto(state: LoginState.InProgress, seq: 5))) == LoginAdoption.OwnLoginRunning
    flow.nodeLoggedIn(5, own = startup.classifyNodeLogin(5) == NodeLoginOwner.Own)
    check flow.marksProfileFresh()
