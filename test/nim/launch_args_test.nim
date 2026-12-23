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
    writeFile(dir / "mailto:x", "x")
    check launchUri("mailto:x", dir) == fileUrlFromPath(dir / "mailto:x")
    check launchUri("mailto:y", dir) == "mailto:y"

  when defined(windows):
    test "a windows path keeps its drive and encodes the rest":
      check fileUrlFromPath(r"C:\Users\me\a b.png") == "file:///C:/Users/me/a%20b.png"
      check fileUrlFromPath(r"D:\Мои документы\#1 50% off+tax.pdf") ==
        "file:///D:/%D0%9C%D0%BE%D0%B8%20%D0%B4%D0%BE%D0%BA%D1%83%D0%BC%D0%B5%D0%BD%D1%82%D1%8B/" &
        "%231%2050%25%20off+tax.pdf"

    test "a network share becomes a file url with the server as host":
      check fileUrlFromPath(r"\\server\My Share\a b.png") ==
        "file://server/My%20Share/a%20b.png"

    test "a drive letter is not a url scheme":
      check launchUri(r"C:\no\such\file.pdf", r"D:\work") == "file:///C:/no/such/file.pdf"

    test "a relative windows path resolves against the working directory":
      check launchUri(r"docs\a b.png", r"C:\Users\me") == "file:///C:/Users/me/docs/a%20b.png"

  test "--uri comes first, then the arguments in order, empty ones dropped":
    check launchUris("status-app://u/abc", ["/a.png", "", "file:///b.pdf"], "/") ==
      @["status-app://u/abc", "file:///a.png", "file:///b.pdf"]

  test "no --uri and no arguments give nothing":
    check launchUris("", [], "/").len == 0
