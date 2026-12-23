## Single-instance IPC
##
## The first instance listens on a QLocalServer named after `uniqueName`; a later
## ("second") instance connects and forwards its `events` (links and file URLs,
## one per line) to the first, which re-emits each via the `eventReceived` signal

import std/strutils
import nimqml
import chronicles
from seaqt/qlocalserver import QLocalServer,
  QLocalServernewConnectionSlot, create, onNewConnection, close, isListening,
  listen, nextPendingConnection, removeServer
from seaqt/qlocalsocket import QLocalSocket, create,
  connectToServer, disconnectFromServer, waitForConnected, waitForBytesWritten,
  waitForReadyRead, canReadLine, close, bytesToWrite
from seaqt/qiodevice import write, readLine

const
  ReadWriteTimeoutMs = 1000      # ad-hoc value
  ConnectProbeTimeoutMs = 100    # ad-hoc value
  # A Windows pipe takes a write only once the first instance reads it, which
  # it does from its event loop: give a busy one (logging in) time to get there.
  ForwardTimeoutMs = 10000

when defined(windows):
  proc allowSetForegroundWindow(processId: uint32): int32
    {.stdcall, dynlib: "user32", importc: "AllowSetForegroundWindow".}
  const ASFW_ANY = high(uint32)

proc letFirstInstanceTakeForeground() =
  ## Windows lets only the process the user just started bring a window to the
  ## front. That is the second instance: it passes the right on, or the first
  ## one's window would only flash in the taskbar.
  when defined(windows):
    discard allowSetForegroundWindow(ASFW_ANY)

QtObject:
  type SingleInstance* = ref object of QObject
    localServer: QLocalServer

  proc eventReceived*(self: SingleInstance, eventStr: string) {.signal.}
  proc secondInstanceDetected*(self: SingleInstance) {.signal.}

  proc handleNewConnection(self: SingleInstance) =
    self.secondInstanceDetected()
    let sock = self.localServer.nextPendingConnection()
    # Lines until the second instance disconnects or goes quiet.
    while sock.waitForReadyRead(ReadWriteTimeoutMs) or sock.canReadLine():
      while sock.canReadLine():
        let raw = sock.readLine()
        var line = newStringOfCap(raw.len)
        for b in raw: line.add(char(b))
        line.stripLineEnd()
        if line.len > 0:
          self.eventReceived(line)
    sock.close()

  proc newSingleInstance*(uniqueName: string, events: openArray[string] = []): SingleInstance =
    new(result)
    result.QObject.setup
    result.localServer = QLocalServer.create()
    let socketName = when defined(windows): uniqueName else: "/tmp/" & uniqueName

    var probe = QLocalSocket.create()
    probe.connectToServer(socketName)
    if not probe.waitForConnected(ConnectProbeTimeoutMs):
      # No server answered -> we are the first instance.
      let self = result  # capture a non-`result` ref for the closure
      result.localServer.onNewConnection(proc() = self.handleNewConnection())
      # On *nix a crashed run leaves a stale socket file that blocks listen(); clear it
      # (no-op on Windows).
      discard QLocalServer.removeServer(socketName)
      if not result.localServer.listen(socketName):
        warn "SingleInstance: QLocalServer.listen failed", socketName
    else:
      # A server answered -> we are a second instance; forward the events.
      letFirstInstanceTakeForeground()
      var payload = ""
      for event in events:
        payload.add(event.multiReplace(("\r", ""), ("\n", "")) & "\n")
      if payload.len > 0:
        discard probe.write(payload.cstring)
        discard probe.waitForBytesWritten(ForwardTimeoutMs)
        if probe.bytesToWrite() > 0:
          warn "SingleInstance: the first instance did not take the events"
      probe.disconnectFromServer()

  proc delete*(self: SingleInstance) =
    if not self.localServer.h.isNil and self.localServer.isListening():
      self.localServer.close()
    reset(self.localServer)
    self.QObject.delete

  proc secondInstance*(self: SingleInstance): bool =
    ## True when another instance already owns the socket (we are not listening).
    not self.localServer.isListening()
