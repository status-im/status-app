# The messenger start of the session: scheduled once, again after a failed start (a
# retry with backoff, or the next attach) or a logout. A logout starts a new generation:
# a start of the session before it is stale when it finishes.
const
  FIRST_RETRY_DELAY_MS* = 2_000
  MAX_RETRY_DELAY_MS* = 60_000

type MessengerStart* = object
  scheduled: bool
  retryPending: bool
  byRetry: bool
  nextRetryDelayMs: int
  generation: int

proc initMessengerStart*(): MessengerStart =
  MessengerStart()

# true: start it now
proc schedule*(self: var MessengerStart): bool =
  if self.scheduled:
    # An attach merged into a running retry: its failure is the attach's to report.
    self.byRetry = false
    return false
  self.scheduled = true
  self.retryPending = false
  self.byRetry = false
  true

proc generation*(self: MessengerStart): int =
  self.generation

# false: a start of a session logged out since, ignore its result
proc isCurrent*(self: MessengerStart, generation: int): bool =
  generation == self.generation

proc backOff(self: var MessengerStart): int =
  self.nextRetryDelayMs =
    if self.nextRetryDelayMs == 0: FIRST_RETRY_DELAY_MS
    else: min(self.nextRetryDelayMs * 2, MAX_RETRY_DELAY_MS)
  self.nextRetryDelayMs

# > 0: a failed start, retry it after that many ms
proc done*(self: var MessengerStart, generation: int, error: string): int =
  if not self.isCurrent(generation):
    return 0
  if error.len == 0:
    self.nextRetryDelayMs = 0
    return 0
  self.scheduled = false
  self.retryPending = true
  self.backOff()

proc retryDue*(self: MessengerStart): bool =
  self.retryPending

# The retry timer fired: true, start it now
proc startRetry*(self: var MessengerStart): bool =
  if not self.retryPending or not self.schedule():
    return false
  self.byRetry = true
  true

# The start couldn't be run (handing it over raised): not scheduled, a retry stays due.
# > 0: it was a retry's, retry it again after that many ms
proc startNotRun*(self: var MessengerStart): int =
  self.scheduled = false
  self.retryPending = self.byRetry
  self.byRetry = false
  if self.retryPending: self.backOff() else: 0

# The running (or just finished) start is a retry's: its failure was reported before.
proc startedByRetry*(self: MessengerStart): bool =
  self.byRetry

proc reset*(self: var MessengerStart) =
  self = MessengerStart(generation: self.generation + 1)

# Also after a failed logout: the session that failed to log out keeps no retry armed.
proc loggedOut*(self: var MessengerStart) =
  self.reset()
