## Unit tests for nim_windows_launcher: the installed Status.exe hands its
## arguments on to bin\Status.exe, and a file given to it ("Open with" on the
## launcher, a file dropped on the shortcut) must arrive as one argument.

import unittest

when defined(windows):
  import std/[os, tempfiles]
  import nim_windows_launcher

  suite "nim_windows_launcher":

    test "no arguments give an empty command line":
      check forwardedParams([]) == ""

    test "plain arguments pass as they are":
      check forwardedParams(["--datadir=C:\\data", "--uri=status-app://u/abc"]) ==
        "--datadir=C:\\data --uri=status-app://u/abc"

    test "a path with spaces stays one argument":
      check forwardedParams([r"C:\My Docs\Мой файл #1.pdf", "--LOG_LEVEL=DEBUG"]) ==
        "\"C:\\My Docs\\Мой файл #1.pdf\" --LOG_LEVEL=DEBUG"

    test "a relative path to a file becomes absolute":
      let dir = createTempDir("windows_launcher_test", "")
      let before = getCurrentDir()
      defer:
        setCurrentDir(before)
        removeDir(dir)
      writeFile(dir / "a.pdf", "x")
      setCurrentDir(dir)
      check forwardedParams(["a.pdf"]) == quoteShell(getCurrentDir() / "a.pdf")
