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

  test "nothing is logged in before a node login":
    var queue = newPostLoginTasks()
    queue.startFlow()
    queue.add(taskOf(kPostOnboardingTaskSaveStayLoggedIn))
    check queue.loggedInTasks.len == 0

  test "a logout ends the logged-in session's tasks":
    var queue = newPostLoginTasks()
    queue.add(taskOf(kPostOnboardingTaskSaveStayLoggedIn))
    queue.nodeLoggedIn()
    queue.loggedOut()
    check queue.loggedInTasks.len == 0
    check queue.tasks.len == 0
