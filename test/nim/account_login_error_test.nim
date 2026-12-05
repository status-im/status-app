import unittest

import app_service/service/accounts/login_error

suite "create/restore-and-login error":

  test "a status-go error is reported with the call's prefix":
    check loginCallError("restoreAccountAndLogin", "boom") == "restoreAccountAndLogin failed: boom"

  test "an exception is reported with the same prefix and its message":
    let e = newException(ValueError, "bad request")
    check loginCallError("createAccountAndLogin", e) == "createAccountAndLogin failed: bad request"

  test "an exception without a message is reported by its name, never empty":
    let e = newException(KeyError, "")
    check loginCallError("restoreAccountAndLogin", e) == "restoreAccountAndLogin failed: KeyError"

  test "the helper alone: a finishOnboardingFlow exception without a message reads by its name":
    let e = newException(ValueError, "")
    check loginCallError("finishOnboardingFlow", e) == "finishOnboardingFlow failed: ValueError"
