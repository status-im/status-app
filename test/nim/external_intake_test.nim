## Unit tests for the external intake seam (app/core/intake/external_intake).
## Covers the routing decision (Status links keep deep-link behavior, any other
## web URL becomes a browser-tab intake), the share-event route (share target:
## shared text/links launch the share flow), opened files (own route, burst and
## copy limits) and the pending intake slot semantics (pre-ready buffering,
## single slot, last-wins across kinds, delivered once at ready). Prior art: url_scheme_event_test.nim exercises the
## platform side of this same boundary.

import std/[os, tempfiles]
import unittest
import app/core/intake/external_intake

type Capture = ref object
  deepLinks: seq[string]
  browserTabs: seq[string]
  shares: seq[string]
  shareImagePaths: seq[seq[string]]
  discardedImagePaths: seq[seq[string]]
  openedFiles: seq[string]
  refusedFiles: seq[string]
  discardedFiles: seq[string]

proc newCapturingIntake(capture: Capture): ExternalIntake =
  result = newExternalIntake()
  result.onDeepLinkUrl = proc(url: string) =
    capture.deepLinks.add(url)
  result.onBrowserTabUrl = proc(url: string) =
    capture.browserTabs.add(url)
  result.onShare = proc(text: string, imagePaths: seq[string]) =
    capture.shares.add(text)
    capture.shareImagePaths.add(imagePaths)
  result.onShareImagesDiscarded = proc(imagePaths: seq[string]) =
    capture.discardedImagePaths.add(imagePaths)
  result.onOpenedFile = proc(fileUrl: string) =
    capture.openedFiles.add(fileUrl)
  result.onOpenedFileRefused = proc(fileUrl: string) =
    capture.refusedFiles.add(fileUrl)
  result.onOpenedFileDiscarded = proc(fileUrl: string) =
    capture.discardedFiles.add(fileUrl)

proc urlIntake(url: string): ExternalIntakeEvent =
  ExternalIntakeEvent(kind: ExternalIntakeUrl, url: url)

proc fileIntake(fileUrl: string, copied = false): ExternalIntakeEvent =
  ExternalIntakeEvent(kind: ExternalIntakeFile, fileUrl: fileUrl, copied: copied)

proc shareIntake(text: string, imagePaths: seq[string] = @[]): ExternalIntakeEvent =
  ExternalIntakeEvent(kind: ExternalIntakeShare, text: text, imagePaths: imagePaths)

suite "thread destination classification":
  test "existing parent routes recognize thread query keys across schemes":
    for prefix in ["https://status.app/", "http://status.app/", "status-app://"]:
      for path in ["p/", "p/peer", "g/", "cc/channel"]:
        for suffix in ["?thread-id=thread", "?a2=group&thread-id=", "?thread-id=%zz",
            "?%74hread-id=thread", "?thread-id"]:
          check isThreadDeepLink(prefix & path & suffix)

  test "parent links and fragment text are not thread destinations":
    for link in ["https://status.app/p/peer", "status-app://g/?a2=group",
        "https://status.app/cc/channel#key", "https://status.app/cc/channel?other=thread-id#key",
        "https://status.app/g/?a2=group#thread-id=thread", "https://status.app/u/key?thread-id=thread",
        "https://status.app.evil/p/peer?thread-id=thread", "https://example.org/g/?thread-id=thread",
        "https://status.app/t/chat?thread-id=thread"]:
      check not isThreadDeepLink(link)

suite "external_intake routing":

  test "status-app scheme routes as deep link":
    check routeForUrl("status-app://c/community-id") == UrlIntakeDeepLink
    check routeForUrl("status-app://u/user-key") == UrlIntakeDeepLink

  test "status.app web links route as deep link":
    check routeForUrl("https://status.app/c/community-id") == UrlIntakeDeepLink
    check routeForUrl("http://status.app/u/user-key") == UrlIntakeDeepLink
    check routeForUrl("https://status.app/") == UrlIntakeDeepLink

  test "status.app subdomains route as deep link":
    check routeForUrl("https://www.status.app/c/community-id") == UrlIntakeDeepLink

  test "arbitrary web urls route to a browser tab":
    check routeForUrl("https://example.com/article") == UrlIntakeBrowserTab
    check routeForUrl("http://example.com") == UrlIntakeBrowserTab
    check routeForUrl("https://notstatus.app/c/x") == UrlIntakeBrowserTab
    check routeForUrl("https://status.app.evil.com/") == UrlIntakeBrowserTab

  test "non-web schemes keep the historical deep-link path":
    check routeForUrl("mailto:someone@example.com") == UrlIntakeDeepLink

suite "external_intake status web url classification":
  ## Backs the unresolvable-deep-link fallback: a status.app web URL handed
  ## off externally routes straight back to Status when it holds the browser
  ## role, so the fallback must open it as an in-app browser tab instead.

  test "status.app web urls (incl. subdomains) are Status's own web urls":
    check isStatusWebUrl("https://status.app/c/invalid-community-key")
    check isStatusWebUrl("http://status.app/u/user-key")
    check isStatusWebUrl("https://status.app/")
    check isStatusWebUrl("https://www.status.app/c/community-id")

  test "other web urls are not Status's own":
    check not isStatusWebUrl("https://example.com/article")
    check not isStatusWebUrl("https://notstatus.app/c/x")
    check not isStatusWebUrl("https://status.app.evil.com/")

  test "non-web schemes are not renderable web urls":
    check not isStatusWebUrl("status-app://c/community-id")
    check not isStatusWebUrl("mailto:someone@example.com")
    check not isStatusWebUrl("")

suite "external_intake dispatch":

  test "deep-link url reaches the deep-link handler once ready":
    let capture = Capture()
    let intake = newCapturingIntake(capture)
    intake.setReady()

    intake.submit(urlIntake("https://status.app/c/community-id"))

    check capture.deepLinks == @["https://status.app/c/community-id"]
    check capture.browserTabs.len == 0

  test "arbitrary web url reaches the browser-tab handler once ready":
    let capture = Capture()
    let intake = newCapturingIntake(capture)
    intake.setReady()

    intake.submit(urlIntake("https://example.com/article"))

    check capture.browserTabs == @["https://example.com/article"]
    check capture.deepLinks.len == 0

  test "browser tab url is ignored when no browser-tab handler is wired":
    let capture = Capture()
    let intake = newExternalIntake()
    intake.onDeepLinkUrl = proc(url: string) =
      capture.deepLinks.add url
    intake.setReady()

    intake.submit(urlIntake("https://example.com/article"))

    check capture.browserTabs.len == 0
    check capture.deepLinks.len == 0

suite "external_intake share events":

  test "share text reaches the share handler once ready":
    let capture = Capture()
    let intake = newCapturingIntake(capture)
    intake.setReady()

    intake.submit(shareIntake("look at this https://example.com/article"))

    check capture.shares == @["look at this https://example.com/article"]
    check capture.deepLinks.len == 0
    check capture.browserTabs.len == 0

  test "share submitted before ready is buffered and delivered at ready":
    let capture = Capture()
    let intake = newCapturingIntake(capture)

    intake.submit(shareIntake("quote from another app"))
    check capture.shares.len == 0
    check intake.hasPending()

    intake.setReady()

    check capture.shares == @["quote from another app"]
    check not intake.hasPending()

  test "the pending slot is last-wins across intake kinds":
    let capture = Capture()
    let intake = newCapturingIntake(capture)

    intake.submit(urlIntake("https://example.com/article"))
    intake.submit(shareIntake("second share wins"))
    intake.setReady()

    check capture.browserTabs.len == 0
    check capture.shares == @["second share wins"]

  test "a later url intake overwrites a pending share":
    let capture = Capture()
    let intake = newCapturingIntake(capture)

    intake.submit(shareIntake("first share"))
    intake.submit(urlIntake("https://status.app/c/community-id"))
    intake.setReady()

    check capture.shares.len == 0
    check capture.deepLinks == @["https://status.app/c/community-id"]

  test "blank share text dispatches nothing":
    let capture = Capture()
    let intake = newCapturingIntake(capture)
    intake.setReady()

    intake.submit(shareIntake(""))
    intake.submit(shareIntake("   \n  "))

    check capture.shares.len == 0

  test "share image paths reach the share handler once ready":
    let capture = Capture()
    let intake = newCapturingIntake(capture)
    intake.setReady()

    intake.submit(shareIntake("caption",
      @["/cache/share-intake/a.png", "/cache/share-intake/b.jpg"]))

    check capture.shares == @["caption"]
    check capture.shareImagePaths ==
      @[@["/cache/share-intake/a.png", "/cache/share-intake/b.jpg"]]

  test "an image share with blank text dispatches with an empty caption":
    let capture = Capture()
    let intake = newCapturingIntake(capture)
    intake.setReady()

    intake.submit(shareIntake("", @["/cache/share-intake/screenshot.png"]))

    check capture.shares == @[""]
    check capture.shareImagePaths == @[@["/cache/share-intake/screenshot.png"]]

  test "an image share buffered before ready is delivered at ready":
    let capture = Capture()
    let intake = newCapturingIntake(capture)

    intake.submit(shareIntake("pre-login", @["/cache/share-intake/a.png"]))
    check capture.shares.len == 0
    check intake.hasPending()

    intake.setReady()

    check capture.shares == @["pre-login"]
    check capture.shareImagePaths == @[@["/cache/share-intake/a.png"]]
    check capture.discardedImagePaths.len == 0

  test "a pending image share overwritten in the slot reports its images as discarded":
    let capture = Capture()
    let intake = newCapturingIntake(capture)

    intake.submit(shareIntake("first", @["/cache/share-intake/old.png"]))
    intake.submit(shareIntake("second", @["/cache/share-intake/new.png"]))
    intake.setReady()

    check capture.discardedImagePaths == @[@["/cache/share-intake/old.png"]]
    check capture.shares == @["second"]
    check capture.shareImagePaths == @[@["/cache/share-intake/new.png"]]

  test "a url overwriting a pending image share reports the images as discarded":
    let capture = Capture()
    let intake = newCapturingIntake(capture)

    intake.submit(shareIntake("share", @["/cache/share-intake/img.png"]))
    intake.submit(urlIntake("https://status.app/c/community-id"))
    intake.setReady()

    check capture.discardedImagePaths == @[@["/cache/share-intake/img.png"]]
    check capture.shares.len == 0
    check capture.deepLinks == @["https://status.app/c/community-id"]

  test "overwriting a pending text-only share reports no discarded images":
    let capture = Capture()
    let intake = newCapturingIntake(capture)

    intake.submit(shareIntake("text only"))
    intake.submit(shareIntake("later", @["/cache/share-intake/a.png"]))
    intake.setReady()

    check capture.discardedImagePaths.len == 0

suite "external_intake pending slot":

  test "intake submitted before ready is buffered, not dispatched":
    let capture = Capture()
    let intake = newCapturingIntake(capture)

    intake.submit(urlIntake("https://example.com/article"))

    check capture.deepLinks.len == 0
    check capture.browserTabs.len == 0
    check intake.hasPending()

  test "pending intake is delivered at ready":
    let capture = Capture()
    let intake = newCapturingIntake(capture)

    intake.submit(urlIntake("https://example.com/article"))
    intake.setReady()

    check capture.browserTabs == @["https://example.com/article"]
    check not intake.hasPending()

  test "the slot is single and last-wins":
    let capture = Capture()
    let intake = newCapturingIntake(capture)

    intake.submit(urlIntake("https://first.example.com/"))
    intake.submit(urlIntake("https://status.app/c/community-id"))
    intake.setReady()

    check capture.browserTabs.len == 0
    check capture.deepLinks == @["https://status.app/c/community-id"]

  test "pending intake is delivered exactly once":
    let capture = Capture()
    let intake = newCapturingIntake(capture)

    intake.submit(urlIntake("https://example.com/article"))
    intake.setReady()
    intake.setReady()

    check capture.browserTabs == @["https://example.com/article"]

  test "ready with an empty slot dispatches nothing":
    let capture = Capture()
    let intake = newCapturingIntake(capture)

    intake.setReady()

    check capture.deepLinks.len == 0
    check capture.browserTabs.len == 0

  test "after ready, intakes dispatch immediately without buffering":
    let capture = Capture()
    let intake = newCapturingIntake(capture)
    intake.setReady()

    intake.submit(urlIntake("https://example.com/one"))
    intake.submit(urlIntake("https://example.com/two"))

    check capture.browserTabs == @["https://example.com/one", "https://example.com/two"]
    check not intake.hasPending()

  test "after the session ends, intakes wait for the next one":
    let capture = Capture()
    let intake = newCapturingIntake(capture)
    intake.setReady()
    intake.detachSession()

    intake.submit(urlIntake("status-app://c/community-id"))
    check capture.deepLinks.len == 0
    check intake.hasPending()

    intake.attachSession()
    intake.setReady()
    check capture.deepLinks == @["status-app://c/community-id"]
    check not intake.hasPending()

  test "ready without a session holds the pending intake for the next session":
    let capture = Capture()
    let intake = newCapturingIntake(capture)
    intake.submit(urlIntake("status-app://c/community-id"))

    intake.detachSession()
    intake.setReady()
    check capture.deepLinks.len == 0
    check intake.hasPending()

    intake.attachSession()
    intake.setReady()
    check capture.deepLinks == @["status-app://c/community-id"]
    check not intake.hasPending()

suite "external_intake opened files":

  test "a file url is told apart from other urls":
    check isOpenedFileUrl("file:///Users/me/a.pdf")
    check isOpenedFileUrl("FILE:///Users/me/a.pdf")
    check not isOpenedFileUrl("https://example.com/a.pdf")
    check not isOpenedFileUrl("status-app://c/x")

  test "a file reaches the opened-file handler with its path unchanged":
    let capture = Capture()
    let intake = newCapturingIntake(capture)
    intake.setReady()

    intake.submit(fileIntake("file:///Users/me/My Docs/a  b.pdf"))

    check capture.openedFiles == @["file:///Users/me/My Docs/a  b.pdf"]
    check capture.deepLinks.len == 0

  test "a burst opens ten files and refuses the rest once":
    let capture = Capture()
    let intake = newCapturingIntake(capture)
    var now = 100.0
    intake.clock = proc(): float = now
    intake.setReady()

    for i in 1 .. 12:
      intake.submit(fileIntake("file:///f" & $i & ".txt", copied = i == 12))
      now += 0.1

    check capture.openedFiles.len == OpenedFileBurstLimit
    check capture.openedFiles[^1] == "file:///f10.txt"
    check capture.refusedFiles == @[""]
    check capture.discardedFiles == @["file:///f11.txt", "file:///f12.txt"]

  test "a pause ends the burst":
    let capture = Capture()
    let intake = newCapturingIntake(capture)
    var now = 100.0
    intake.clock = proc(): float = now
    intake.setReady()

    for i in 1 .. OpenedFileBurstLimit:
      intake.submit(fileIntake("file:///a" & $i & ".txt"))
    now += OpenedFileBurstGap + 0.1
    intake.submit(fileIntake("file:///b.txt"))

    check capture.openedFiles.len == OpenedFileBurstLimit + 1
    check capture.refusedFiles.len == 0

  test "a copy over the size limit is refused and released":
    let dir = createTempDir("intake", "")
    defer: removeDir(dir)
    let big = dir / "big copy.pdf"
    writeFile(big, newString(64))
    let capture = Capture()
    let intake = newCapturingIntake(capture)
    intake.copyLimitBytes = 32
    intake.setReady()

    intake.submit(fileIntake("file://" & big, copied = true))

    check capture.openedFiles.len == 0
    check capture.refusedFiles == @["file://" & big]
    check capture.discardedFiles == @["file://" & big]

  test "the size limit applies to copies only":
    let dir = createTempDir("intake", "")
    defer: removeDir(dir)
    let big = dir / "big.pdf"
    writeFile(big, newString(64))
    let capture = Capture()
    let intake = newCapturingIntake(capture)
    intake.copyLimitBytes = 32
    intake.setReady()

    intake.submit(fileIntake("file://" & big))

    check capture.openedFiles == @["file://" & big]

  test "a copy that is gone is refused":
    let capture = Capture()
    let intake = newCapturingIntake(capture)
    intake.setReady()

    intake.submit(fileIntake("file:///nonexistent/intake-copy.pdf", copied = true))

    check capture.refusedFiles == @["file:///nonexistent/intake-copy.pdf"]

  test "while locked only the last intake waits, and a replaced copy is released":
    let capture = Capture()
    let intake = newCapturingIntake(capture)

    intake.submit(fileIntake("file:///first.pdf", copied = true))
    intake.submit(urlIntake("https://example.com/"))
    intake.submit(fileIntake("file:///last.pdf"))
    intake.setReady()

    check capture.openedFiles == @["file:///last.pdf"]
    check capture.browserTabs.len == 0
    check capture.discardedFiles == @["file:///first.pdf"]

  test "a pending file replaced while locked is released even when it is not a copy":
    let capture = Capture()
    let intake = newCapturingIntake(capture)

    intake.submit(fileIntake("content://provider/first.pdf"))
    intake.submit(fileIntake("content://provider/last.pdf"))
    intake.setReady()

    check capture.openedFiles == @["content://provider/last.pdf"]
    check capture.discardedFiles == @["content://provider/first.pdf"]

  test "a file replacing a pending image share releases the images":
    let capture = Capture()
    let intake = newCapturingIntake(capture)

    intake.submit(shareIntake("", @["/cache/a.jpg"]))
    intake.submit(fileIntake("file:///doc.pdf"))
    intake.setReady()

    check capture.discardedImagePaths == @[@["/cache/a.jpg"]]
    check capture.openedFiles == @["file:///doc.pdf"]

suite "external_intake held during the boot-login record refresh":
  # The adopt of a session holds the intake (detach) before that session's appReady:
  # a link or share arriving then reaches the next session, started by the relogin or,
  # when the relogin is ignored, by the transition already running. Never the adopted one.

  test "held, relogin: the next session receives it once":
    let capture = Capture()
    let intake = newCapturingIntake(capture)
    intake.detachSession()  # hold, at adopt
    intake.setReady()       # the adopted session's appReady
    intake.submit(urlIntake("status-app://c/community-id"))
    check capture.deepLinks.len == 0

    intake.detachSession()  # relogin: releaseUi
    intake.detachSession()  # relogin: dispose
    intake.attachSession()  # next session built
    check capture.deepLinks.len == 0
    intake.setReady()       # next session's appReady
    intake.setReady()
    check capture.deepLinks == @["status-app://c/community-id"]
    check not intake.hasPending()

  test "held, ignored relogin: the running transition's next session receives it once":
    let capture = Capture()
    let intake = newCapturingIntake(capture)
    intake.detachSession()  # hold, at adopt
    intake.setReady()       # the adopted session's appReady
    intake.submit(shareIntake("hello", @[]))
    check capture.shares.len == 0

    intake.detachSession()  # the running transition: dispose
    intake.attachSession()  # next session built
    check capture.shares.len == 0
    intake.setReady()       # next session's appReady
    intake.setReady()
    check capture.shares.len == 1
    check not intake.hasPending()

    intake.submit(urlIntake("status-app://c/community-id"))
    check capture.deepLinks == @["status-app://c/community-id"]
