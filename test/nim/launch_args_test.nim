## Unit tests for app/core/intake/launch_args: what a desktop launch hands
## over on the command line (`--uri`, and the URLs or paths of `%U`) becomes
## intake URLs, and a path survives the trip as a file: URL.

import std/[os, tempfiles]
import unittest
import app/core/intake/external_intake
import app/core/intake/launch_args

suite "launch_args":

  test "a path becomes a percent-encoded file url":
    check fileUrlFromPath("/home/me/a b.png") == "file:///home/me/a%20b.png"
    check fileUrlFromPath("/home/me/Привет.txt") ==
      "file:///home/me/%D0%9F%D1%80%D0%B8%D0%B2%D0%B5%D1%82.txt"

  test "a path with url delimiters decodes back to itself":
    for path in ["/home/me/#1 50% off+tax.pdf", "/home/me/Мои документы/a?b;c=d.json",
        "/tmp/a\nb.txt"]:
      let url = fileUrlFromPath(path)
      check isOpenedFileUrl(url)
      check openedFilePath(url) == path

  test "a relative path resolves against the working directory":
    check launchUri("a b.png", "/home/me") == "file:///home/me/a%20b.png"
    check launchUri("../c.png", "/home/me/d") == "file:///home/me/c.png"

  test "an absolute path is taken as is":
    check launchUri("/srv/x.png", "/home/me") == "file:///srv/x.png"

  test "a url is kept as given":
    check launchUri("file:///home/me/a%20b.png", "/home/me") == "file:///home/me/a%20b.png"
    check launchUri("status-app://u/abc", "/home/me") == "status-app://u/abc"
    check launchUri("https://status.app/c/xyz", "/home/me") == "https://status.app/c/xyz"

  test "a file named like a url is a file":
    let dir = createTempDir("launch_args_test", "")
    defer: removeDir(dir)
    writeFile(dir / "notes:1.txt", "x")
    check launchUri("notes:1.txt", dir) == fileUrlFromPath(dir / "notes:1.txt")

  test "--uri comes first, then the arguments in order, empty ones dropped":
    check launchUris("status-app://u/abc", ["/a.png", "", "file:///b.pdf"], "/") ==
      @["status-app://u/abc", "file:///a.png", "file:///b.pdf"]

  test "no --uri and no arguments give nothing":
    check launchUris("", [], "/").len == 0
