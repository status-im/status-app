import unittest

import app_service/service/general/messenger_start

suite "messenger start":

  test "scheduled once per session":
    var start = initMessengerStart()
    check start.schedule()
    check not start.schedule()
    discard start.done(start.generation, "")
    check not start.schedule()

  test "a failed start lets the next attach retry":
    var start = initMessengerStart()
    check start.schedule()
    discard start.done(start.generation, "messenger failed")
    check start.schedule()
    check not start.schedule()

  test "a logout lets the next session start it":
    var start = initMessengerStart()
    check start.schedule()
    start.reset()
    check start.schedule()

suite "messenger start: a failed start retries itself":

  # The retry timer seam: `done` gives the delay to arm it with, its timeout calls `startRetry`.
  test "after 2 s, doubling, capped at 60 s, with no attempt limit":
    var start = initMessengerStart()
    var delays: seq[int]
    for i in 0 ..< 10:
      check start.schedule()
      let delayMs = start.done(start.generation, "messenger failed")
      delays.add(delayMs)
      check start.retryDue()
    check delays == @[2_000, 4_000, 8_000, 16_000, 32_000, 60_000, 60_000, 60_000, 60_000, 60_000]

  test "a successful start arms no retry and resets the backoff":
    var start = initMessengerStart()
    check start.schedule()
    check start.done(start.generation, "messenger failed") == 2_000
    check start.schedule()
    check start.done(start.generation, "messenger failed") == 4_000
    check start.schedule()
    check start.done(start.generation, "") == 0
    check not start.retryDue()
    start.reset()
    check start.schedule()
    check start.done(start.generation, "messenger failed") == 2_000

  test "the retry starts it once: an attach first leaves the timeout nothing to do":
    var start = initMessengerStart()
    check start.schedule()
    discard start.done(start.generation, "messenger failed")
    check start.schedule() # an attach before the timeout
    check not start.retryDue()
    check not start.startRetry()

  # Another node login of the session while the retry runs (an attach) starts the
  # messenger too: only one start runs, so only one success arrives.
  test "a running retry leaves an attach nothing to start":
    var start = initMessengerStart()
    check start.schedule()
    discard start.done(start.generation, "messenger failed")
    check start.startRetry()
    check not start.schedule()
    check start.done(start.generation, "") == 0
    check not start.schedule()
    check not start.startRetry()

  test "a logout cancels the pending retry and the backoff":
    var start = initMessengerStart()
    check start.schedule()
    discard start.done(start.generation, "messenger failed")
    start.reset()
    check not start.retryDue()
    check start.schedule()
    check start.done(start.generation, "messenger failed") == 2_000

  test "a start by the retry is told apart from an attach's":
    var start = initMessengerStart()
    check not start.startRetry()
    check start.schedule()
    check not start.startedByRetry()
    discard start.done(start.generation, "messenger failed")
    check start.startRetry()
    check start.startedByRetry()
    check not start.startRetry()
    discard start.done(start.generation, "messenger failed")
    check start.schedule() # an attach
    check not start.startedByRetry()
    check not start.startRetry()

  # The attach's start is no longer the retry's: its failure is reported.
  test "an attach merged into a running retry gets its failure reported":
    var start = initMessengerStart()
    check start.schedule()
    discard start.done(start.generation, "messenger failed")
    check start.startRetry()
    check not start.schedule() # an attach while the retry runs
    check not start.startedByRetry()
    check start.done(start.generation, "messenger failed") == 4_000

suite "messenger start: a logout ends the session's start":

  test "a start finishing after the logout arms no retry and is stale":
    var start = initMessengerStart()
    check start.schedule()
    let gen = start.generation
    start.reset()
    check not start.isCurrent(gen)
    check start.done(gen, "messenger failed") == 0
    check not start.retryDue()
    check not start.startRetry()

  test "a stale start doesn't touch the next session's":
    var start = initMessengerStart()
    check start.schedule()
    let oldGen = start.generation
    start.reset()
    check start.schedule()
    check start.isCurrent(start.generation)
    check start.done(oldGen, "messenger failed") == 0
    check not start.schedule()
    check start.done(start.generation, "messenger failed") == 2_000
    check start.retryDue()

  # The service's session end seam (`endMessengerStart`): its logout, also a failed one, or
  # its activity stopped before the logout. The session keeps no retry armed.
  test "a failed logout also cancels the pending retry and ends the session's start":
    var start = initMessengerStart()
    check start.schedule()
    let gen = start.generation
    discard start.done(gen, "messenger failed")
    start.loggedOut()
    check not start.retryDue()
    check not start.startRetry()
    check not start.isCurrent(gen)
    check start.schedule()

  # The service couldn't hand the start to the threadpool (it raised): nothing runs, so
  # nothing may stay scheduled.
  test "a start that never ran is not left scheduled":
    var start = initMessengerStart()
    check start.schedule()
    check start.startNotRun() == 0
    check start.schedule()

  test "a retry that never ran stays due":
    var start = initMessengerStart()
    check start.schedule()
    check start.done(start.generation, "messenger failed") == 2_000
    check start.startRetry()
    discard start.startNotRun()
    check start.retryDue()
    check not start.startedByRetry()
    check start.startRetry()

  # The retry timer fired, but the start couldn't be handed over: the timer is re-armed with
  # the next backoff, and fires again.
  test "a retry that never ran re-arms the timer with the next backoff":
    var start = initMessengerStart()
    check start.schedule()
    check start.done(start.generation, "messenger failed") == 2_000
    check start.startRetry()
    check start.startNotRun() == 4_000
    check start.startRetry()
    check start.startNotRun() == 8_000
    check start.startRetry()
    check start.done(start.generation, "messenger failed") == 16_000
