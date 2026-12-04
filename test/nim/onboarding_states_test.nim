import unittest

import app/modules/onboarding/states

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
    flow.nodeLoggedIn()
    flow.requested = OnboardingFlow.CreateProfileWithPassword
    check not flow.marksProfileFresh()

  test "a created profile logged in is fresh":
    var flow = SessionFlow()
    flow.requested = OnboardingFlow.CreateProfileWithPassword
    flow.nodeLoggedIn()
    check flow.marksProfileFresh()

  # A rejected creation, then a plain login of an existing profile
  test "a plain login request after a creation creates nothing":
    var flow = SessionFlow()
    flow.requested = OnboardingFlow.CreateProfileWithPassword
    flow.loginRequested()
    flow.nodeLoggedIn()
    check not flow.marksProfileFresh()

  test "nothing is fresh before a node login":
    var flow = SessionFlow()
    flow.requested = OnboardingFlow.CreateProfileWithPassword
    check not flow.marksProfileFresh()
