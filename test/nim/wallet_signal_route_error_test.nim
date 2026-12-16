import chronicles, json, tables, unittest

import app/core/signals/remote_signals/[signal_type, wallet]
import app_service/service/transaction/router_transactions_dto

suite "suggested routes signal":

  test "a route that can't be parsed is reported as an internal error":
    let signal = WalletSignal.fromEvent(SignalType.WalletSuggestedRoutes, %* {"event": {
      "Uuid": "uuid-1",
      "Route": [{"ProcessorName": "Transfer", "FromChain": nil}],
    }})
    check:
      signal.uuid == "uuid-1"
      signal.bestRoute.len == 0
      signal.bestRouteRaw.len == 0
      signal.errorCode == $InternalErrorCode
      signal.error.len > 0

  test "the backend's own error is kept when the route can't be parsed":
    let signal = WalletSignal.fromEvent(SignalType.WalletSuggestedRoutes, %* {"event": {
      "Uuid": "uuid-1",
      "Route": [{"ProcessorName": "Transfer", "FromChain": nil}],
      "ErrorResponse": {"code": "WR-002", "details": "not enough native balance"},
    }})
    check:
      signal.bestRoute.len == 0
      signal.errorCode == "WR-002"
      signal.error == "not enough native balance"

  test "a route is kept when the prices can't be parsed":
    let signal = WalletSignal.fromEvent(SignalType.WalletSuggestedRoutes, %* {"event": {
      "Uuid": "uuid-1",
      "Route": [],
      "UpdatedPrices": "n/a",
    }})
    check:
      signal.bestRouteRaw == "[]"
      signal.errorCode.len == 0
      signal.error.len == 0
      signal.updatedPrices.len == 0

  test "the backend's details are kept when it sent no code":
    let signal = WalletSignal.fromEvent(SignalType.WalletSuggestedRoutes, %* {"event": {
      "Uuid": "uuid-1",
      "Route": [{"ProcessorName": "Transfer", "FromChain": nil}],
      "ErrorResponse": {"details": "not enough native balance"},
    }})
    check:
      signal.errorCode == $InternalErrorCode
      signal.error == "not enough native balance"
