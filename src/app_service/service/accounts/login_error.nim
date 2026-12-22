# The error a failed create/restore-and-login call returns: never empty, an empty error
# reads as success.
proc loginCallError*(procName: string, error: string): string =
  procName & " failed: " & error

proc loginCallError*(procName: string, e: ref Exception): string =
  loginCallError(procName, if e.msg.len > 0: e.msg else: $e.name)
