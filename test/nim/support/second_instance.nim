## A second instance for tests of SingleInstance forwarding, in the process of
## the first one.

import app/global/single_instance

when defined(windows):
  import std/os
  from seaqt/qcoreapplication import QCoreApplication, processEvents

  type Launch = tuple[name: string, events: seq[string]]

  proc launch(args: Launch) {.thread.} =
    {.cast(gcsafe).}:
      discard newSingleInstance(args.name, args.events)

  proc runSecondInstance*(name: string, events: openArray[string]) =
    ## A Windows pipe takes a write only while the first instance reads it, so
    ## the second one gets a thread of its own, as the app gives it a process,
    ## and the first one's event loop runs meanwhile.
    var thread: Thread[Launch]
    createThread(thread, launch, (name, @events))
    while thread.running:
      QCoreApplication.processEvents()
      sleep(1)
    joinThread(thread)

else:
  proc runSecondInstance*(name: string, events: openArray[string]) =
    discard newSingleInstance(name, events)
