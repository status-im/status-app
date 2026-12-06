from os import getAppDir, joinPath, commandLineParams, quoteShellCommand, absolutePath,
  fileExists
from winlean import Handle, shellExecuteW

proc forwardedParams*(params: openArray[string]): string =
  ## The launcher's arguments as one command line for the client. Each is
  ## quoted again, so a path with spaces stays one argument, and a relative
  ## path to a file is made absolute: the client starts in another directory.
  var forwarded: seq[string]
  for param in params:
    forwarded.add(if fileExists(param): absolutePath(param) else: param)
  quoteShellCommand(forwarded)

proc allowSetForegroundWindow(processId: uint32): int32
  {.stdcall, dynlib: "user32", importc: "AllowSetForegroundWindow".}

when isMainModule:
  const NULL: Handle = 0
  # The user started the launcher, so only it may bring a window to the front:
  # pass that on to the client (ASFW_ANY), which shows the window or hands the
  # arguments to the Status already running.
  discard allowSetForegroundWindow(high(uint32))
  let launcherDir = getAppDir()
  let workDir_str = joinPath(launcherDir, "bin")
  let exePath_str = joinPath(workDir_str, "Status.exe")
  let open_str = "open"
  let params_str = forwardedParams(commandLineParams())
  let workDir = newWideCString(workDir_str)
  let exePath = newWideCString(exePath_str)
  let open = newWideCString(open_str)
  let params = newWideCString(params_str)
  # SW_SHOW (5): activates window and displays it in its current size and position
  const showCmd: int32 = 5

  discard shellExecuteW(NULL, open, exePath, params, workDir, showCmd)
