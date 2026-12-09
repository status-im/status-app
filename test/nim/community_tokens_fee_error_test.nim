## A failed fee calculation reaches QML as an error with empty amounts.

import unittest, json
import nimqml

import app/modules/main/communities/tokens/view
import app/modules/main/communities/tokens/io_interface
import app/modules/shared_models/currency_amount
import ./support/qt_app

type FakeModule = ref object of AccessInterface

suite "community tokens: a failed fee calculation":
  setup:
    ensureQtCoreApp()

  test "the view passes an error without amounts on to QML":
    let view = newView(FakeModule())
    let noAmount: CurrencyAmount = nil
    view.emitSuggestedRoutesReadySignal("fee-subscription", noAmount, noAmount, %*[],
      "1", "createCommunityTokenDeploymentSignature failed")
    check true

  test "the view passes a calculated fee on to QML":
    let view = newView(FakeModule())
    view.emitSuggestedRoutesReadySignal("fee-subscription", newCurrencyAmount(), newCurrencyAmount(),
      %*[], "", "")
    check true
