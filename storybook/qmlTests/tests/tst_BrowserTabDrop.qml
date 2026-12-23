import QtQuick
import QtTest

import AppLayouts.Browser.adapters

import "helpers"

/// Drop: a Tab gives its Backend back and keeps everything else; the
/// next load brings the page back with its history.
Item {
    id: root

    width: 400
    height: 400

    Component {
        id: lazyViewComponent

        LazyWebViewAdapter {
            adapterPath: Qt.resolvedUrl("helpers/FakeWebViewAdapter.qml")

            profileParams: ProfileParams {
                userId: "user-1"
                userAgent: ""
                scripts: []
                offTheRecord: false
            }
            bookmarksStore: null
            localAccountSettings: QtObject {}
            webChannel: null
            devToolsEnabled: false
            enableJsLogs: false
        }
    }

    TestCase {
        name: "BrowserTabDrop"
        when: windowShown

        function makeLoadedView() {
            const view = createTemporaryObject(lazyViewComponent, root)
            verify(!!view)
            view.loadUrl("https://status.app/")
            const fake = view.adapterItem
            verify(!!fake)
            fake.title = "Status"
            fake.htmlPageLoaded = true
            return { view: view, fake: fake }
        }

        // The Backend takes its history as the view hides (or loses its
        // renderer), at the url it shows then.
        function takeHistory(view, fake, state) {
            view.visible = false
            fake.savedState = state
        }

        function test_dropDestroysTheBackendAndKeepsTheTab() {
            const { view } = makeLoadedView()

            view.drop()

            verify(view.adapterItem === null)
            compare(view.title, "Status")
            compare(String(view.url), "https://status.app/")
            verify(!view.htmlPageLoaded, "nothing on screen until it loads again")
        }

        function test_theNextLoadRestoresTheHistory() {
            const { view, fake } = makeLoadedView()
            takeHistory(view, fake, "history")

            view.drop()
            view.ensureLoaded()

            const revived = view.adapterItem
            verify(!!revived)
            compare(revived.restoredStates, ["history"])
            compare(String(revived.url), "https://status.app/")
        }

        // The url set first would load before the history it is meant to back up.
        function test_theRestoreReachesTheBackendBeforeTheUrl() {
            const { view, fake } = makeLoadedView()
            takeHistory(view, fake, "history")

            view.drop()
            view.ensureLoaded()

            compare(view.adapterItem.calls, ["restore", "url:https://status.app/"])
        }

        // A hidden page that moved on (a redirect, a script) is past the
        // history taken at the hide: the Tab comes back to its url instead.
        function test_historyTakenBeforeTheTabMovedOnIsNotRestored() {
            const { view, fake } = makeLoadedView()
            takeHistory(view, fake, "history")
            fake.url = "https://status.app/later"

            view.drop()
            view.ensureLoaded()

            compare(view.adapterItem.restoredStates, [])
            compare(String(view.adapterItem.url), "https://status.app/later")
        }

        function test_historyTakenAtARendererLossIsRestored() {
            const { view, fake } = makeLoadedView()
            fake.simulateKill(true)
            fake.savedState = "history"

            view.drop()
            view.ensureLoaded()

            compare(view.adapterItem.restoredStates, ["history"])
        }

        function test_aPendingStateIsUsedOnce() {
            const { view, fake } = makeLoadedView()
            takeHistory(view, fake, "history")
            view.drop()
            view.ensureLoaded()
            view.adapterItem.savedState = null

            view.drop()
            view.ensureLoaded()

            compare(view.adapterItem.restoredStates, [])
        }

        function test_aStateSetBeforeTheFirstLoadIsRestored() {
            const view = createTemporaryObject(lazyViewComponent, root)
            view.url = "https://status.app/"
            view.setPendingState("history")

            view.ensureLoaded()

            compare(view.adapterItem.restoredStates, ["history"])
        }

        function test_saveStatePrefersTheLiveBackend() {
            const { view, fake } = makeLoadedView()
            view.setPendingState("old")
            compare(view.saveState(), "old", "nothing captured yet")

            takeHistory(view, fake, "new")
            compare(view.saveState(), "new")
        }

        function test_terminateRendererReachesTheBackend() {
            const { view, fake } = makeLoadedView()
            view.terminateRenderer()
            compare(fake.terminateRendererCalls, 1)
        }

        // A url that turned into a Download is no page: bringing the Tab back
        // must not download it again (B10).
        function test_aDownloadUrlIsNotLoadedAgainAfterADrop() {
            const view = createTemporaryObject(lazyViewComponent, root)
            view.loadUrl("https://example.com/file.bin")
            view.adapterItem.downloadRequested({ url: "https://example.com/file.bin" }, "")

            view.drop()
            view.ensureLoaded()

            compare(view.adapterItem.loadedUrls, [])
            compare(String(view.adapterItem.url), "")
            compare(String(view.sessionUrl), "")
        }

        // The page the Tab still shows is what comes back, not the Download.
        function test_aDownloadFromAPageKeepsThePageAsTheTabsUrl() {
            const { view, fake } = makeLoadedView()
            view.loadUrl("https://status.app/file.bin")
            fake.downloadRequested({ url: "https://status.app/file.bin" }, "")

            compare(String(view.sessionUrl), "https://status.app/")
            view.drop()
            compare(String(view.url), "https://status.app/")
        }

        // Save file / Download link on the page shown: the host asked for the
        // Download, the url never moved to it.
        function test_savingThePageShownKeepsItAsTheTabsUrl() {
            const { view, fake } = makeLoadedView()

            view.downloadUrl("https://status.app/", "")
            fake.downloadRequested({ url: "https://status.app/" }, "")

            compare(String(view.sessionUrl), "https://status.app/")
        }

        function test_savingASecondPageShownKeepsItAsTheTabsUrl() {
            const { view, fake } = makeLoadedView()
            fake.url = "https://status.app/b"

            view.downloadUrl("https://status.app/b", "")
            fake.downloadRequested({ url: "https://status.app/b" }, "")

            compare(String(view.sessionUrl), "https://status.app/b")
            view.drop()
            compare(String(view.url), "https://status.app/b")
        }

        function test_aNavigationDownloadAfterASaveStillFallsBack() {
            const { view, fake } = makeLoadedView()
            view.downloadUrl("https://status.app/a.pdf", "")
            fake.downloadRequested({ url: "https://status.app/a.pdf" }, "")

            fake.url = "https://status.app/file.bin"
            fake.downloadRequested({ url: "https://status.app/file.bin" }, "")

            compare(String(view.sessionUrl), "https://status.app/")
        }

        // Where the url never moves to a Download, one the engine starts for
        // the page shown (a PDF viewer's download button) keeps that page.
        function test_aDownloadOfThePageShownKeepsItWhereDownloadsDoNotMoveTheUrl() {
            const { view, fake } = makeLoadedView()
            fake.navigationDownloadMovesUrl = false
            fake.url = "https://status.app/doc.pdf"

            fake.downloadRequested({ url: "https://status.app/doc.pdf" }, "")

            compare(String(view.sessionUrl), "https://status.app/doc.pdf")
        }

        // The Download names where the redirect ended, not the link opened.
        function test_aRedirectedNavigationDownloadFallsBackToThePage() {
            const { view, fake } = makeLoadedView()
            fake.htmlPageLoaded = false
            fake.loading = true
            view.loadUrl("https://status.app/get")

            fake.downloadRequested({ url: "https://cdn.example/file.bin" }, "")
            fake.loading = false

            compare(String(view.sessionUrl), "https://status.app/")
            view.drop()
            compare(String(view.url), "https://status.app/")
        }

        // A Backend moves the url to the link before it starts loading it.
        function test_aRedirectedNavigationDownloadFallsBackToThePageWhenTheUrlMovesFirst() {
            const { view, fake } = makeLoadedView()
            fake.url = "https://status.app/get"
            fake.loading = true

            fake.downloadRequested({ url: "https://cdn.example/file.bin" }, "")
            fake.loading = false

            compare(String(view.sessionUrl), "https://status.app/")
            view.drop()
            compare(String(view.url), "https://status.app/")
        }

        function test_aHostDownloadNeverAnnouncedIsForgottenAtTheNextNavigation() {
            const { view, fake } = makeLoadedView()
            view.downloadUrl("https://status.app/file.bin", "")

            fake.url = "https://status.app/file.bin"
            fake.loading = true
            fake.downloadRequested({ url: "https://status.app/file.bin" }, "")
            fake.loading = false

            compare(String(view.sessionUrl), "https://status.app/")
        }

        // The Backend that was asked is gone: its Download will not come.
        function test_aHostDownloadNeverAnnouncedIsForgottenAtADrop() {
            const { view } = makeLoadedView()
            view.downloadUrl("https://status.app/file.bin", "")
            view.drop()
            view.ensureLoaded()
            const fake = view.adapterItem

            view.loadUrl("https://status.app/file.bin")
            fake.downloadRequested({ url: "https://status.app/file.bin" }, "")

            compare(String(view.sessionUrl), "https://status.app/")
        }

        function test_aRealNavigationAfterADownloadIsTheTabsUrl() {
            const { view, fake } = makeLoadedView()
            fake.downloadRequested({ url: "https://status.app/file.bin" }, "")
            view.loadUrl("https://status.app/next")

            compare(String(view.sessionUrl), "https://status.app/next")
        }

        // A new url replaces the history the Tab was dropped with.
        function test_aNewUrlOnADroppedTabLoadsThatUrl() {
            const { view, fake } = makeLoadedView()
            takeHistory(view, fake, "history")
            view.drop()

            view.loadUrl("https://example.org/")

            compare(view.adapterItem.restoredStates, [])
            compare(String(view.adapterItem.url), "https://example.org/")
        }

        function test_aNewUrlBeforeTheFirstLoadDiscardsAPendingState() {
            const view = createTemporaryObject(lazyViewComponent, root)
            view.url = "https://status.app/"
            view.setPendingState("history")

            view.url = "https://example.org/"
            view.ensureLoaded()

            compare(view.adapterItem.restoredStates, [])
            compare(String(view.adapterItem.url), "https://example.org/")
        }

        // Same-document moves keep the page loaded: each one is the page shown.
        function test_aDropKeepsTheLastSameDocumentPage() {
            const { view, fake } = makeLoadedView()
            fake.url = "https://status.app/b"
            fake.url = "https://status.app/c"
            fake.url = "https://status.app/file.bin"
            fake.downloadRequested({ url: "https://status.app/file.bin" }, "")

            compare(String(view.sessionUrl), "https://status.app/c")
            view.drop()
            compare(String(view.url), "https://status.app/c")
        }

        function test_aLoadInFlightIsNotThePageShown() {
            const { view, fake } = makeLoadedView()
            fake.loading = true
            fake.url = "https://status.app/file.bin"
            fake.downloadRequested({ url: "https://status.app/file.bin" }, "")
            fake.loading = false

            compare(String(view.sessionUrl), "https://status.app/")
        }

        function makeLoadedPreview() {
            const { view, fake } = makeLoadedView()
            view.loadFileUrl("file:///docs/a.pdf", "file:///docs/")
            compare(String(view.url), "file:///docs/a.pdf")
            return { view: view, fake: fake }
        }

        // A local preview comes back through its read grant, not a plain load.
        function test_aDroppedLocalFileReloadsWithItsReadGrant() {
            const { view } = makeLoadedPreview()

            view.drop()
            view.ensureLoaded()

            compare(view.adapterItem.fileLoads, ["file:///docs/a.pdf|file:///docs/"])
        }

        // Its history holds no read grant: the restored view could not show it.
        function test_aDroppedLocalFileWithHistoryReloadsWithItsReadGrant() {
            const { view, fake } = makeLoadedPreview()
            takeHistory(view, fake, "history")

            view.drop()
            view.ensureLoaded()

            compare(view.adapterItem.restoredStates, [])
            compare(view.adapterItem.fileLoads, ["file:///docs/a.pdf|file:///docs/"])
        }

        function test_aDroppedContentFileReloadsWithItsReadGrant() {
            const { view } = makeLoadedView()
            view.loadFileUrl("content://media/doc/1", "content://media/doc/1")

            view.drop()
            view.ensureLoaded()

            compare(view.adapterItem.fileLoads, ["content://media/doc/1|content://media/doc/1"])
        }

        // A content:// grant matches only the url as it was given.
        function test_aDroppedContentFileKeepsItsEncodedUrl() {
            const { view } = makeLoadedView()
            const uri = "content://media/doc/My%20Report.pdf"
            view.loadFileUrl(uri, uri)

            view.drop()
            view.ensureLoaded()

            compare(view.adapterItem.fileLoads, [uri + "|" + uri])
            compare(view.localFileUrl, uri)
        }

        // A Backend may zoom only the page it shows, not the one it loads next.
        function test_theZoomIsAppliedAgainOnceTheRestoredPageLoads() {
            const { view } = makeLoadedView()
            view.changeZoomFactor(1.5)
            view.drop()
            view.ensureLoaded()
            const fake = view.adapterItem
            compare(fake.zoomCalls, [1.5])

            fake.htmlPageLoaded = true
            compare(fake.zoomCalls, [1.5, 1.5])

            fake.htmlPageLoaded = false
            fake.htmlPageLoaded = true
            compare(fake.zoomCalls, [1.5, 1.5], "once")
        }

        function test_aDropKeepsTheZoom() {
            const { view } = makeLoadedView()
            view.changeZoomFactor(1.5)

            view.drop()
            compare(view.zoomFactor, 1.5)
            view.ensureLoaded()

            compare(view.adapterItem.zoomFactor, 1.5)
        }

        function test_aZoomSetOnADroppedTabReachesTheNextBackend() {
            const { view } = makeLoadedView()
            view.drop()

            view.changeZoomFactor(2)
            view.ensureLoaded()

            compare(view.adapterItem.zoomFactor, 2)
        }

        function test_aLocalFileOpenedBeforeTheFirstLoadUsesItsReadGrant() {
            const view = createTemporaryObject(lazyViewComponent, root)
            view.loadFileUrl("file:///docs/a.pdf", "file:///docs/")

            view.ensureLoaded()

            compare(view.adapterItem.fileLoads, ["file:///docs/a.pdf|file:///docs/"])
        }

        function test_droppingAnUnloadedTabDoesNothing() {
            const view = createTemporaryObject(lazyViewComponent, root)
            view.drop()
            verify(view.adapterItem === null)
        }
    }
}
