## Unit tests for the seaqt-backed SingleInstance (app/global/single_instance).
## Exercises first/second-instance detection and the eventReceived forwarding path.
## Needs a QCoreApplication + processEvents pumping to deliver QLocalServer.newConnection.

import unittest, os
import ./support/qt_app
import ./support/second_instance
import nimqml
import app/global/single_instance
# Selective import: pulling all of gen_qcoreapplication would re-export the seaqt
# gen_qobject_types.QObject and make the nimqml QtObject macro below ambiguous.
from seaqt/qcoreapplication import QCoreApplication,
  processEvents

# Minimal receiver to capture the forwarded event via a method-form connect.
QtObject:
  type Catcher = ref object of QObject
    received: seq[string]
    count: int

  proc delete(self: Catcher)

  proc newCatcher(): Catcher =
    new(result, delete)
    result.QObject.setup

  proc delete(self: Catcher) =
    self.QObject.delete

  proc onEvent*(self: Catcher, eventStr: string) {.slot.} =
    self.received.add(eventStr)
    inc self.count

ensureQtCoreApp()  # one app for the whole suite

proc waitForEvents(catcher: Catcher, count: int) =
  var spins = 0
  while catcher.count < count and spins < 100:
    QCoreApplication.processEvents()
    sleep(5)
    inc spins

suite "SingleInstance":

  test "first instance is the owner (not a second instance)":
    let name = "si_test_first_" & $getCurrentProcessId()
    let first = newSingleInstance(name)
    check first.secondInstance() == false

  test "a second instance with the same name is detected":
    let name = "si_test_second_" & $getCurrentProcessId()
    let first = newSingleInstance(name)
    check first.secondInstance() == false
    let second = newSingleInstance(name)
    check second.secondInstance() == true

  test "second instance forwards its event to the first via eventReceived":
    let name = "si_test_event_" & $getCurrentProcessId()
    let first = newSingleInstance(name)
    let catcher = newCatcher()
    discard QObject.connect(first, eventReceived, catcher, onEvent)

    runSecondInstance(name, ["status://open?x=1"])
    catcher.waitForEvents(1)

    check catcher.received == @["status://open?x=1"]

  test "second instance forwards every event, one each, in order":
    let name = "si_test_events_" & $getCurrentProcessId()
    let first = newSingleInstance(name)
    let catcher = newCatcher()
    discard QObject.connect(first, eventReceived, catcher, onEvent)

    runSecondInstance(name, ["file:///a%20b.png", "", "status-app://u/abc",
      "file:///c.pdf"])
    catcher.waitForEvents(3)

    check catcher.received == @["file:///a%20b.png", "status-app://u/abc", "file:///c.pdf"]

  test "an event cannot split into two lines":
    let name = "si_test_newline_" & $getCurrentProcessId()
    let first = newSingleInstance(name)
    let catcher = newCatcher()
    discard QObject.connect(first, eventReceived, catcher, onEvent)

    runSecondInstance(name, ["status-app://u/a\nb"])
    catcher.waitForEvents(1)

    check catcher.received == @["status-app://u/ab"]

  test "second instance forwards a file url with its spaces":
    let name = "si_test_file_" & $getCurrentProcessId()
    let first = newSingleInstance(name)
    let catcher = newCatcher()
    discard QObject.connect(first, eventReceived, catcher, onEvent)

    runSecondInstance(name, ["file:///My Docs/a.pdf"])
    catcher.waitForEvents(1)

    check catcher.received == @["file:///My Docs/a.pdf"]

  test "delete() tears down the server so a fresh instance can claim the socket again":
    # Proves delete() releases the QLocalServer deterministically (reset -> ~QLocalServer
    # closes/unlinks the socket). If it didn't, `revived` would either detect a second
    # instance (old server still listening) or fail to listen on the in-use socket.
    let name = "si_test_teardown_" & $getCurrentProcessId()
    let first = newSingleInstance(name)
    check first.secondInstance() == false
    first.delete()
    let revived = newSingleInstance(name)
    check revived.secondInstance() == false
    revived.delete()
