import std/[options, sequtils]

type PostOnboardingTaskKind* = enum
  # NOTE: Call from Login page when the keycard was lost and is being replaced.
  kPostOnboardingTaskKeycardReplacement = 0

  # NOTE: This syncs the list of wallets between the app and the keycard.
  kPostOnboardingSyncKeycardWallets = 1 # Onboarding V1 name: syncKeycardBasedOnAppWalletState

  # NOTE: Do when restoring same keycard from recovery phrase.
  #       In theory this means that the old UID will never be used again, as it is being destroyed on the same physical keycard. # TODO: But do we really need to bother?
  #       Comparing to the `KeycardReplacementTask` which is used when the keycard is lost and a new one is being used. Theoretically the old keycard can still be found and used. # WARNING: But is this secure?
  kPostOnboardingUpdateKeycardUid = 2 # Onboarding V1 name: changedKeycardUids

  # This task is scheduled if the user agreed to use biometrics.
  kPostOnboardingTaskSaveBiometrics = 3

  # This task is scheduled in LoginWithLostKeycardSeedphrase to convert the keycard account to a regular account.
  kConvertKeycardAccountToRegular = 4

  # This task is scheduled if the user provided a local backup file URL during onboarding.
  kPostOnboardingTaskLocalBackup = 5

  # This task stores (or reconciles) the silently readable "Stay logged in" credential
  # after a successful login.
  kPostOnboardingTaskSaveStayLoggedIn = 6

type PostOnboardingTask* = ref object of RootObj
  kind*: PostOnboardingTaskKind

# NOTE: In theory we could define a `run` {.base.} method here.
# But for now there are not many task kinds, and they require different arguments.

proc kind*(self: PostOnboardingTask): PostOnboardingTaskKind =
  return self.kind

# The tasks that save a credential typed for a login (biometrics, "Stay logged in").
proc withoutCredentialTasks*(tasks: seq[PostOnboardingTask]): seq[PostOnboardingTask] =
  for task in tasks:
    if task.kind != kPostOnboardingTaskSaveBiometrics and task.kind != kPostOnboardingTaskSaveStayLoggedIn:
      result.add(task)

# The post-login tasks of the current flow, and those of the session that logged in, taken
# at its node.login. They run once its messenger starts, maybe by a retry after a failed
# start, while another flow, whose login is rejected, may have queued its own. A session
# adopted directly has no node.login: the live tasks run, also those its flow queues after
# the adopt. A flow whose request was rejected and replaced by an adopted login is
# abandoned: none of its work runs, also what it queues after the rejection.
type PostLoginTasks* = object
  tasks: seq[PostOnboardingTask]
  loggedIn: Option[seq[PostOnboardingTask]]
  abandoned: bool
  beforeRetry: seq[PostOnboardingTask]
  retried: bool
  # Saves the zero-onboarded profile's generated password, its only key: kept across new
  # flows until the post-login tasks ran, as its session may still log in or be adopted.
  zeroOnboardedCredential: PostOnboardingTask

proc newPostLoginTasks*(): PostLoginTasks =
  PostLoginTasks()

proc tasks*(self: PostLoginTasks): seq[PostOnboardingTask] =
  self.tasks

proc loggedInTasks*(self: PostLoginTasks): seq[PostOnboardingTask] =
  self.loggedIn.get(self.tasks)

proc startFlow*(self: var PostLoginTasks) =
  self = PostLoginTasks(loggedIn: self.loggedIn, zeroOnboardedCredential: self.zeroOnboardedCredential)

# A new login request: a credential queued by a previous (failed) attempt is never saved.
proc retryLogin*(self: var PostLoginTasks) =
  self.beforeRetry = self.tasks
  self.retried = true
  self.tasks = self.tasks.withoutCredentialTasks()
  self.abandoned = false

# The login request was rejected because the flow's own login runs or logged in: that
# login's tasks run, not the rejected retry's.
proc resumeOwnLogin*(self: var PostLoginTasks) =
  if self.retried:
    self.tasks = self.beforeRetry
  self.abandoned = false

proc abandon*(self: var PostLoginTasks) =
  self.tasks = @[]
  self.abandoned = true

proc add*(self: var PostLoginTasks, task: PostOnboardingTask) =
  if not self.abandoned:
    self.tasks.add(task)

# A login request was accepted: the session logged in before it is gone.
proc requestAccepted*(self: var PostLoginTasks) =
  self.loggedIn = none(seq[PostOnboardingTask])

proc nodeLoggedIn*(self: var PostLoginTasks) =
  self.loggedIn = some(self.tasks)

proc addZeroOnboardedCredential*(self: var PostLoginTasks, task: PostOnboardingTask) =
  self.zeroOnboardedCredential = task
  self.add(task)

proc zeroOnboardedTasks(self: PostLoginTasks): seq[PostOnboardingTask] =
  if not self.zeroOnboardedCredential.isNil:
    result.add(self.zeroOnboardedCredential)

# The zero-onboarded creation's node.login: only its credential task runs, nothing a flow
# started meanwhile queued.
proc zeroOnboardedLoggedIn*(self: var PostLoginTasks) =
  self.loggedIn = some(self.zeroOnboardedTasks)

# A rejected request adopted the zero-onboarded session directly: the same.
proc resumeZeroOnboardedSession*(self: var PostLoginTasks) =
  self.loggedIn = some(self.zeroOnboardedTasks)
  self.tasks = @[]
  self.abandoned = true

proc tasksRan*(self: var PostLoginTasks) =
  self.zeroOnboardedCredential = nil

proc loggedOut*(self: var PostLoginTasks) =
  self = PostLoginTasks()

type BootLoginRecordAfterLogin* {.pure.} = enum
  DecidedByTasks  # the stay-logged-in task writes or removes it
  Removed         # no such task (e.g. a recovery-phrase login): the previous login's record must go
  KeptCurrent     # an adopted login (the boot login) runs no tasks: rewritten as in a resumed session

proc bootLoginRecordAfterLogin*(tasks: openArray[PostOnboardingTask], loginAdopted: bool): BootLoginRecordAfterLogin =
  if loginAdopted:
    BootLoginRecordAfterLogin.KeptCurrent
  elif tasks.anyIt(it.kind == kPostOnboardingTaskSaveStayLoggedIn):
    BootLoginRecordAfterLogin.DecidedByTasks
  else:
    BootLoginRecordAfterLogin.Removed
