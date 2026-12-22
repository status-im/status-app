import unittest
import results
import app/core/custom_urls/pending_deep_link

const Link = "status-app://send"

suite "a link waiting for the app":
  test "opens at once when the app is ready":
    var pending = PendingDeepLink()
    check pending.onMainLoaded().isNone
    check pending.onHandlersReady().isNone
    check pending.submit(Link) == Opt.some(Link)

  test "waits for the UI when the backend loads first":
    var pending = PendingDeepLink()
    check pending.submit(Link).isNone
    check pending.onMainLoaded().isNone
    check pending.onHandlersReady() == Opt.some(Link)

  test "waits for the backend when the UI loads first":
    var pending = PendingDeepLink()
    check pending.submit(Link).isNone
    check pending.onHandlersReady().isNone
    check pending.onMainLoaded() == Opt.some(Link)

  test "is opened once":
    var pending = PendingDeepLink()
    check pending.submit(Link).isNone
    check pending.onMainLoaded().isNone
    check pending.onHandlersReady().isSome
    check pending.onHandlersReady().isNone
    check pending.onMainLoaded().isNone

  test "the latest link replaces an earlier one":
    var pending = PendingDeepLink()
    check pending.submit("status-app://wallet").isNone
    check pending.submit(Link).isNone
    check pending.onMainLoaded().isNone
    check pending.onHandlersReady() == Opt.some(Link)
