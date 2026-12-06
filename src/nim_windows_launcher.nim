from os import getAppDir, joinPath, commandLineParams, quoteShellCommand
from winlean import Handle, shellExecuteW

proc allowSetForegroundWindow(processId: uint32): int32
  {.stdcall, dynlib: "user32", importc: "AllowSetForegroundWindow".}

const NULL: Handle = 0
# The user started the launcher, so only it may bring a window to the front:
# pass that on to the client (ASFW_ANY), which shows the window or hands the
# arguments to the Status already running.
discard allowSetForegroundWindow(high(uint32))
let launcherDir = getAppDir()
let workDir_str = joinPath(launcherDir, "bin")
let exePath_str = joinPath(workDir_str, "Status.exe")
let open_str = "open"
# Quoted again, so a path with spaces stays one argument.
let params_str = quoteShellCommand(commandLineParams())
let workDir = newWideCString(workDir_str)
let exePath = newWideCString(exePath_str)
let open = newWideCString(open_str)
let params = newWideCString(params_str)
# SW_SHOW (5): activates window and displays it in its current size and position
const showCmd: int32 = 5

discard shellExecuteW(NULL, open, exePath, params, workDir, showCmd)
