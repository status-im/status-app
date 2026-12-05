import unittest

import app/modules/onboarding/post_onboarding/task

proc taskOf(kind: PostOnboardingTaskKind): PostOnboardingTask =
  PostOnboardingTask(kind: kind)

proc kinds(tasks: seq[PostOnboardingTask]): seq[PostOnboardingTaskKind] =
  for task in tasks:
    result.add(task.kind)

suite "post-login tasks":

  test "a login retry drops the credential tasks of the failed attempt, keeps the rest":
    var queue = newPostLoginTasks()
    queue.startFlow()
    queue.add(taskOf(kPostOnboardingTaskSaveBiometrics))
    queue.add(taskOf(kPostOnboardingTaskLocalBackup))
    queue.add(taskOf(kPostOnboardingTaskSaveStayLoggedIn))
    queue.retryLogin()
    check queue.tasks.kinds == @[kPostOnboardingTaskLocalBackup]

  test "dropping the credential tasks keeps every other task, in order":
    let tasks = @[
      taskOf(kPostOnboardingTaskKeycardReplacement),
      taskOf(kPostOnboardingTaskSaveBiometrics),
      taskOf(kPostOnboardingTaskLocalBackup),
      taskOf(kPostOnboardingTaskSaveStayLoggedIn),
      taskOf(kConvertKeycardAccountToRegular),
    ]
    check tasks.withoutCredentialTasks().kinds == @[kPostOnboardingTaskKeycardReplacement,
      kPostOnboardingTaskLocalBackup, kConvertKeycardAccountToRegular]

suite "post-login tasks: the session that logged in":

  # A zero-onboarded create logs in, its messenger start fails and retries. The user starts
  # another flow meanwhile, whose login is rejected. The retry's success runs the logged-in
  # session's tasks: its generated password is saved, nothing of the other flow is.
  test "a flow started after the node login doesn't touch the logged-in session's tasks":
    var queue = newPostLoginTasks()
    queue.startFlow()
    queue.add(taskOf(kPostOnboardingTaskSaveStayLoggedIn))
    queue.nodeLoggedIn()
    queue.startFlow()
    queue.add(taskOf(kPostOnboardingTaskSaveBiometrics))
    queue.add(taskOf(kPostOnboardingTaskLocalBackup))
    check queue.loggedInTasks.kinds == @[kPostOnboardingTaskSaveStayLoggedIn]

  test "a login retried after the node login doesn't touch the logged-in session's tasks":
    var queue = newPostLoginTasks()
    queue.startFlow()
    queue.add(taskOf(kPostOnboardingTaskSaveStayLoggedIn))
    queue.add(taskOf(kPostOnboardingTaskLocalBackup))
    queue.nodeLoggedIn()
    queue.retryLogin()
    queue.add(taskOf(kPostOnboardingTaskSaveBiometrics))
    check queue.loggedInTasks.kinds ==
      @[kPostOnboardingTaskSaveStayLoggedIn, kPostOnboardingTaskLocalBackup]

  test "without a node login (a session adopted directly) the live tasks run":
    var queue = newPostLoginTasks()
    queue.startFlow()
    queue.add(taskOf(kPostOnboardingTaskSaveStayLoggedIn))
    check queue.loggedInTasks.kinds == @[kPostOnboardingTaskSaveStayLoggedIn]

  test "a session adopted directly after the node login keeps the logged-in session's tasks":
    var queue = newPostLoginTasks()
    queue.startFlow()
    queue.add(taskOf(kPostOnboardingTaskSaveStayLoggedIn))
    queue.nodeLoggedIn()
    queue.startFlow()
    queue.add(taskOf(kPostOnboardingTaskSaveBiometrics))
    # its request is rejected, the logged-in session adopted
    queue.abandon()
    check queue.loggedInTasks.kinds == @[kPostOnboardingTaskSaveStayLoggedIn]

  test "an accepted login request drops the tasks of the session logged in before":
    var queue = newPostLoginTasks()
    queue.startFlow()
    queue.add(taskOf(kPostOnboardingTaskSaveStayLoggedIn))
    queue.nodeLoggedIn()
    queue.startFlow()
    queue.add(taskOf(kPostOnboardingTaskLocalBackup))
    queue.requestAccepted()
    check queue.loggedInTasks.kinds == @[kPostOnboardingTaskLocalBackup]

  test "a logout ends the logged-in session's tasks":
    var queue = newPostLoginTasks()
    queue.add(taskOf(kPostOnboardingTaskSaveStayLoggedIn))
    queue.nodeLoggedIn()
    queue.loggedOut()
    check queue.loggedInTasks.len == 0
    check queue.tasks.len == 0

suite "post-login tasks: a flow replaced by an adopted login":

  test "an adopted login abandons the flow: nothing the flow queues afterwards is kept":
    var queue = newPostLoginTasks()
    queue.startFlow()
    queue.add(taskOf(kConvertKeycardAccountToRegular))
    queue.retryLogin()
    # the login request is rejected and the running login adopted
    queue.abandon()
    # the onboarding flow finishes after the rejection
    queue.add(taskOf(kPostOnboardingTaskSaveBiometrics))
    queue.add(taskOf(kPostOnboardingTaskSaveStayLoggedIn))
    queue.add(taskOf(kPostOnboardingTaskLocalBackup))
    check queue.tasks.len == 0

  test "a flow whose login request is accepted keeps its tasks, in order":
    var queue = newPostLoginTasks()
    queue.startFlow()
    queue.add(taskOf(kConvertKeycardAccountToRegular))
    queue.retryLogin()
    queue.add(taskOf(kPostOnboardingTaskSaveBiometrics))
    queue.add(taskOf(kPostOnboardingTaskSaveStayLoggedIn))
    queue.add(taskOf(kPostOnboardingTaskLocalBackup))
    check queue.tasks.kinds == @[kConvertKeycardAccountToRegular, kPostOnboardingTaskSaveBiometrics,
      kPostOnboardingTaskSaveStayLoggedIn, kPostOnboardingTaskLocalBackup]

  test "a new login request after an abandoned flow queues again, without the old credentials":
    var queue = newPostLoginTasks()
    queue.startFlow()
    queue.add(taskOf(kPostOnboardingTaskSaveBiometrics))
    queue.abandon()
    queue.retryLogin()
    queue.add(taskOf(kPostOnboardingTaskSaveStayLoggedIn))
    check queue.tasks.kinds == @[kPostOnboardingTaskSaveStayLoggedIn]

  test "a retry rejected while the UI's own login runs or is logged in: the own login's tasks come back":
    var queue = newPostLoginTasks()
    queue.startFlow()
    # the UI's own (accepted) login request
    queue.retryLogin()
    queue.add(taskOf(kPostOnboardingTaskSaveBiometrics))
    queue.add(taskOf(kPostOnboardingTaskSaveStayLoggedIn))
    # a retry, rejected: the own login runs or logged in
    queue.retryLogin()
    queue.add(taskOf(kPostOnboardingTaskLocalBackup))
    queue.resumeOwnLogin()
    check queue.tasks.kinds == @[kPostOnboardingTaskSaveBiometrics, kPostOnboardingTaskSaveStayLoggedIn]

  test "a pairing flow adopting its own session keeps its tasks, also those queued after":
    var queue = newPostLoginTasks()
    queue.startFlow()
    # the pairing's login request is rejected: its session is adopted directly
    queue.resumeOwnLogin()
    queue.add(taskOf(kPostOnboardingTaskSaveBiometrics))
    queue.add(taskOf(kPostOnboardingTaskSaveStayLoggedIn))
    queue.add(taskOf(kPostOnboardingTaskLocalBackup))
    check queue.tasks.kinds == @[kPostOnboardingTaskSaveBiometrics, kPostOnboardingTaskSaveStayLoggedIn,
      kPostOnboardingTaskLocalBackup]

suite "post-login tasks: the zero-onboarded profile's generated password":

  # Saved by its creation's credential task only: never stored or shown otherwise, so its
  # session must not open without it.
  test "its session adopted by another flow's rejected request runs only the creation's tasks":
    var queue = newPostLoginTasks()
    queue.startFlow()
    queue.add(taskOf(kPostOnboardingTaskSaveStayLoggedIn))
    queue.requestAccepted()
    queue.nodeLoggedIn()
    # its messenger start failed, the user starts another flow
    queue.startFlow()
    queue.add(taskOf(kPostOnboardingTaskSaveBiometrics))
    # that flow's request is rejected: the logged-in session is its own
    queue.resumeOwnLogin()
    queue.add(taskOf(kPostOnboardingTaskLocalBackup))
    check queue.loggedInTasks.kinds == @[kPostOnboardingTaskSaveStayLoggedIn]

  test "the zero-onboarded credential survives a new flow and comes back alone when its session is adopted":
    var queue = newPostLoginTasks()
    queue.startFlow()
    let credential = taskOf(kPostOnboardingTaskSaveStayLoggedIn)
    queue.addZeroOnboardedCredential(credential)
    queue.requestAccepted()
    # another flow starts before the creation's node.login
    queue.startFlow()
    queue.add(taskOf(kPostOnboardingTaskSaveBiometrics))
    queue.add(taskOf(kPostOnboardingTaskSaveStayLoggedIn))
    # that flow's request is rejected: the zero-onboarded session is adopted directly
    queue.resumeZeroOnboardedSession()
    queue.add(taskOf(kPostOnboardingTaskLocalBackup))
    check queue.loggedInTasks == @[credential]

  test "accepted, new flow before node.login: its node.login keeps only the creation's credential":
    var queue = newPostLoginTasks()
    queue.startFlow()
    let credential = taskOf(kPostOnboardingTaskSaveStayLoggedIn)
    queue.addZeroOnboardedCredential(credential)
    queue.requestAccepted()
    queue.startFlow()
    queue.add(taskOf(kPostOnboardingTaskSaveBiometrics))
    queue.zeroOnboardedLoggedIn()
    queue.add(taskOf(kPostOnboardingTaskLocalBackup))
    check queue.loggedInTasks == @[credential]

  test "once the post-login tasks ran, no zero-onboarded credential is kept":
    var queue = newPostLoginTasks()
    queue.startFlow()
    queue.addZeroOnboardedCredential(taskOf(kPostOnboardingTaskSaveStayLoggedIn))
    queue.tasksRan()
    queue.startFlow()
    queue.resumeZeroOnboardedSession()
    check queue.loggedInTasks.len == 0

  test "never kept when its node.login failed":
    var queue = newPostLoginTasks()
    queue.startFlow()
    queue.add(taskOf(kPostOnboardingTaskSaveStayLoggedIn))
    queue.requestAccepted()
    # node.login failed: no snapshot, the user starts another flow
    queue.startFlow()
    check queue.loggedInTasks.len == 0

  test "a retry rejected while the UI's own login runs or is logged in: its stay-logged-in task still decides the boot-login record":
    var queue = newPostLoginTasks()
    queue.startFlow()
    queue.retryLogin()
    queue.add(taskOf(kPostOnboardingTaskSaveStayLoggedIn))
    queue.retryLogin()
    check bootLoginRecordAfterLogin(queue.loggedInTasks, loginAdopted = false) == BootLoginRecordAfterLogin.Removed
    queue.resumeOwnLogin()
    check bootLoginRecordAfterLogin(queue.loggedInTasks, loginAdopted = false) == BootLoginRecordAfterLogin.DecidedByTasks
