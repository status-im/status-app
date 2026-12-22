import std/[json, unittest]

import app/modules/onboarding/states
import app_service/service/devices/dto/pairing_fallback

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

suite "Recovery-phrase pairing target":
  let failedResponse = %*{"installationId": "original-device", "keyUID": "profile-a", "error": "offline"}

  test "matching recovery consumes the target once":
    var target = pairingFallbackTarget(failedResponse)
    check target.takePairingFallbackInstallation("profile-a") == "original-device"
    check target.takePairingFallbackInstallation("profile-a") == ""

  test "a different profile discards the target":
    var target = pairingFallbackTarget(failedResponse)
    check target.takePairingFallbackInstallation("profile-b") == ""
    check target.takePairingFallbackInstallation("profile-a") == ""

  test "both the installation ID and the profile identity are required":
    var missingProfile = pairingFallbackTarget(%*{"installationId": "original-device"})
    var missingInstallation = pairingFallbackTarget(%*{"keyUID": "profile-a"})
    check missingProfile.takePairingFallbackInstallation("") == ""
    check missingInstallation.takePairingFallbackInstallation("profile-a") == ""
