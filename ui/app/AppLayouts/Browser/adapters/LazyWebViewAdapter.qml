import QtQuick

import StatusQ
import StatusQ.Core.Utils as SQUtils

// Thin AbstractWebView that loads a per-platform WebViewAdapter on demand via
// a Loader, so the heavy WebEngineView (or the native MobileWebViewBackend)
// is not constructed for empty tabs. Activation is imperative and one-shot:
// BrowserWebViewContext calls ensureLoaded() when switching to or loading a
// tab. Capability flags and proxied state default while loader.item is null
// and pick up the per-platform values once loaded — so reported flags such
// as supportsDevTools/supportsIncognito/hasNativeFindPanel match the
// underlying adapter automatically.

AbstractWebView {
    id: root

    // Desktop-only: WebEngineProfile owner injected from BrowserWebViewContext.
    // Null on mobile (MobileWebViewAdapter doesn't need it).
    // WARN: needs to remain a var to avoid mixing platform-specific types
    property var profileManager: null

    // Relative paths resolve against this file. Settable so tests can
    // substitute a fake: QmlTests links no Qt::WebView.
    property url adapterPath: SQUtils.Utils.isMobile
        ? "MobileWebViewAdapter.qml"
        : "WebViewAdapter.qml"

    readonly property Item adapterItem: loader.item

    // Nothing reloads on its own: a page that dies on a timer would be reloaded
    // forever. Cleared when the next navigation starts, whatever asked for it.
    crashed: d.crashed
    onLoadingChanged: {
        if (loading) {
            d.crashed = false
            // A Download the host asked for comes before the next navigation.
            d.hostDownloads = []
            // The url moved to what is now loading: no page was shown there.
            if (d.pageByUrlMove && d.pageUrl.toString() === root.url.toString())
                d.pageUrl = d.previousPageUrl
            d.pageByUrlMove = false
        } else {
            d.recordPage()
        }
    }

    /// A local file shown with a read grant to this directory (loadFileUrl):
    /// every later load of the Tab's url goes through the grant again.
    property string fileReadAccessUrl: ""
    /// The url to load the Tab's file through its read grant, as loadFileUrl()
    /// was given it (a content:// grant matches only the same encoding).
    readonly property string localFileUrl: root.url.toString() === d.fileUrl.toString() && d.fileUrlText
        ? d.fileUrlText : root.url.toString()

    readonly property QtObject d: QtObject {
        property bool crashed: false
        // A file to open once the view is built: [fileUrl, readAccessUrl].
        property var pendingFile: null
        // Back/forward history to rebuild on the next load (see drop()), for
        // the url it was taken at: loading any other url discards it.
        property var pendingState: null
        property string pendingUrl: ""
        // The last committed page, and the last url that became a Download.
        property url pageUrl: ""
        property url previousPageUrl: ""
        // pageUrl came from a url move with no load: a same-document move, or
        // the url a Backend moves to just before it starts loading it.
        property bool pageByUrlMove: false
        property string downloadUrl: ""
        // The url shown when the Backend last took its history: as the view
        // hid or lost its renderer.
        property string stateUrl: ""
        // Downloads the host asked for (downloadUrl()): the url never moved.
        property var hostDownloads: []
        // Kept across a Drop: the next Backend starts at 100%.
        property real zoomFactor: 1.0
        // Set on the next page loaded: a Backend may zoom only the page it shows.
        property bool zoomPending: false
        // The file loadFileUrl() was given, as given.
        property url fileUrl: ""
        property string fileUrlText: ""

        function setPage(u) {
            if (u.toString() === d.pageUrl.toString())
                return
            d.previousPageUrl = d.pageUrl
            d.pageUrl = u
        }

        // Settled on a page (also a same-document move): what the Tab shows.
        function recordPage(byUrlMove) {
            if (root.htmlPageLoaded && !root.loading && root.url.toString() !== d.downloadUrl) {
                d.setPage(root.url)
                d.pageByUrlMove = !!byUrlMove
            }
        }
    }

    onVisibleChanged: if (!visible && loader.item) d.stateUrl = root.url.toString()

    function _handleRenderProcessTerminated(willRevive) {
        d.stateUrl = root.url.toString()
        // No Tab left to show a crashed page in (ADR 0006 §6).
        if (root.retained || willRevive)
            return

        d.crashed = true
    }

    supportsZoom:           loader.item ? loader.item.supportsZoom           : false
    supportsDevTools:       loader.item ? loader.item.supportsDevTools       : false
    supportsFindInPage:     loader.item ? loader.item.supportsFindInPage     : false
    supportsIncognito:      loader.item ? loader.item.supportsIncognito      : false
    supportsHistory:        loader.item ? loader.item.supportsHistory        : false
    hasNativeFindPanel:     loader.item ? loader.item.hasNativeFindPanel     : false
    clearSiteDataSupported: loader.item ? loader.item.clearSiteDataSupported : false
    clearing:               loader.item ? loader.item.clearing               : false

    property string title: ""
    property url icon: ""
    property bool htmlPageLoaded: false
    // A committed page load ends "pristine" for good — from here the Tab shows a
    // page of its own, so no Download may close it.
    onHtmlPageLoadedChanged: {
        if (!htmlPageLoaded)
            return
        root.pristinePopup = false
        d.setPage(root.url)
        d.pageByUrlMove = false
        if (d.zoomPending && loader.item) {
            d.zoomPending = false
            loader.item.changeZoomFactor(d.zoomFactor)
        }
    }

    /// What the Tab comes back to: its url, unless that url turned into a
    /// Download (no page to show), then the page it still shows, if any.
    readonly property url sessionUrl: root.url.toString() === d.downloadUrl ? d.pageUrl : root.url
    readonly property bool loading: loader.item ? loader.item.loading : false
    readonly property bool playingAudio: loader.item ? !!loader.item.playingAudio : false
    readonly property bool canGoBack: loader.item ? loader.item.canGoBack : false
    readonly property bool canGoForward: loader.item ? loader.item.canGoForward : false
    readonly property real loadProgress: loader.item ? loader.item.loadProgress : 0
    readonly property real zoomFactor: loader.item ? loader.item.zoomFactor : d.zoomFactor
    readonly property var history: loader.item ? loader.item.history : null
    readonly property var scrollPosition: loader.item ? loader.item.scrollPosition : Qt.point(0, 0)

    function syncFromAdapterItem() {
        const item = loader.item
        if (!item)
            return

        // An Opened File's Tab is named by its file while it shows the file.
        const nextTitle = item.title || ""
        const showsOpenedFile = !!root.openedFilePath && !item.canGoBack
        if (nextTitle && !showsOpenedFile && root.title !== nextTitle)
            root.title = nextTitle

        const nextIcon = item.icon || ""
        if (nextIcon && String(root.icon) !== String(nextIcon))
            root.icon = nextIcon

        const nextLoaded = !!item.htmlPageLoaded
        if (root.htmlPageLoaded !== nextLoaded)
            root.htmlPageLoaded = nextLoaded
    }

    function ensureLoaded() {
        if (loader.status !== Loader.Null)
            return
        const props = {
            profileParams:                 Qt.binding(() => root.profileParams),
            uid:                           Qt.binding(() => root.uid),
            bookmarksStore:                Qt.binding(() => root.bookmarksStore),
            webChannel:                    Qt.binding(() => root.webChannel),
            enableJsLogs:                  Qt.binding(() => root.enableJsLogs),
            localAccountSettings: Qt.binding(() => root.localAccountSettings),
            devToolsEnabled:               Qt.binding(() => root.devToolsEnabled),
            freeze:                        Qt.binding(() => root.freeze),
        }
        if (!SQUtils.Utils.isMobile)
            props.profileManager = Qt.binding(() => root.profileManager)
        loader.setSource(root.adapterPath, props)
    }

    /// Back/forward history to rebuild when the Backend next loads, instead of
    /// a plain load of `url`. Ignored by Backends that cannot restore it.
    function setPendingState(state) {
        d.pendingState = state || null
        d.pendingUrl = root.url.toString()
    }

    /// The newest back/forward history: the live Backend's, else a pending one.
    /// None once the page has moved on from where the Backend took it.
    function saveState() {
        if (loader.item && typeof loader.item.saveState === "function") {
            const state = loader.item.saveState()
            if (state && (state.byteLength ?? state.length) > 0)
                return root.url.toString() === d.stateUrl ? state : null
        }
        return d.pendingState
    }

    /// Drop: destroy the Backend, keep the Tab. The next
    /// ensureLoaded() brings the page back with its history.
    function drop() {
        if (!loader.item)
            return
        const comesBackTo = root.sessionUrl
        d.pendingUrl = comesBackTo.toString()
        d.pendingState = root.saveState()
        d.zoomFactor = loader.item.zoomFactor
        d.hostDownloads = []
        loader.item.detachView()
        loader.source = ""
        // Loading a Download url again would download it again.
        if (root.url.toString() !== comesBackTo.toString())
            root.url = comesBackTo
        root.htmlPageLoaded = false
        d.crashed = false
    }

    /// Ends the renderer behind this Tab's Backend, shared by its profile.
    function terminateRenderer() {
        if (loader.item && typeof loader.item.terminateRenderer === "function")
            loader.item.terminateRenderer()
    }

    function pageUrl() { return loader.item ? loader.item.pageUrl() : root.url }
    function loadUrl(u) {
        root.fileReadAccessUrl = ""
        d.fileUrlText = ""
        root.url = u
        if (u && u.toString())
            ensureLoaded()
    }
    /// Local-file load with a directory read grant; url syncs back via Connections.
    /// A Tab not built yet opens the file when ensureLoaded() builds it.
    function loadFileUrl(fileUrl, readAccessUrl) {
        d.pendingState = null
        root.fileReadAccessUrl = readAccessUrl || ""
        d.fileUrlText = String(fileUrl)
        d.fileUrl = fileUrl
        if (!loader.item) {
            d.pendingFile = [fileUrl, readAccessUrl || ""]
            root.url = fileUrl
            return
        }
        if (loader.item.loadFileUrl)
            loader.item.loadFileUrl(fileUrl, readAccessUrl || "")
        else
            console.warn("LazyWebViewAdapter: loadFileUrl unavailable")
    }
    function goBack()             { if (loader.item) loader.item.goBack() }
    function goForward()          { if (loader.item) loader.item.goForward() }
    function goBackOrForward(o)   { if (loader.item) loader.item.goBackOrForward(o) }
    function reload() {
        ensureLoaded()
        if (loader.item)
            loader.item.reload()
    }
    function stop()               { if (loader.item) loader.item.stop() }
    function forceReload() {
        ensureLoaded()
        if (loader.item)
            loader.item.forceReload()
    }
    function clearSiteData() {
        ensureLoaded()
        if (loader.item)
            loader.item.clearSiteData()
    }
    function clearBrowsingData() {
        ensureLoaded()
        if (loader.item)
            loader.item.clearBrowsingData()
    }
    function runJavaScript(script, callback) {
        ensureLoaded()
        if (loader.item)
            loader.item.runJavaScript(script, callback)
    }
    function findText(text, flags){ if (loader.item) loader.item.findText(text, flags) }
    function showFindPanel()      { if (loader.item) loader.item.showFindPanel() }
    function hideFindPanel()      { if (loader.item) loader.item.hideFindPanel() }
    function changeZoomFactor(f) {
        d.zoomFactor = f
        if (loader.item)
            loader.item.changeZoomFactor(f)
    }
    function acceptAsNewWindow(req){ if (loader.item) loader.item.acceptAsNewWindow(req) }
    function triggerWebAction(a)  { if (loader.item) loader.item.triggerWebAction(a) }
    function grabToImage(callback, targetSize) {
        ensureLoaded()
        if (loader.item && typeof loader.item.grabToImage === "function") {
            loader.item.grabToImage(callback, targetSize)
            return
        }
        if (callback)
            callback({ url: "", image: null })
    }

    function detachView() {
        if (loader.item)
            loader.item.detachView()
    }

    /// Host-side Retry — ensure the Backend is loaded, then forward.
    function downloadUrl(url, suggestedFileName, token) {
        d.hostDownloads = d.hostDownloads.concat([url.toString()])
        ensureLoaded()
        if (loader.item && loader.item.downloadUrl)
            loader.item.downloadUrl(url, suggestedFileName || "", token || "")
        else
            console.warn("LazyWebViewAdapter: downloadUrl unavailable")
    }

    onUrlChanged: {
        if (d.pendingState && url.toString() !== d.pendingUrl)
            d.pendingState = null
        if (loader.item && loader.item.url !== url)
            loader.item.url = url
        d.recordPage(true)
    }

    Loader {
        id: loader
        anchors.fill: parent
        onLoaded: {
            const file = d.pendingFile
            d.pendingFile = null
            const isLocal = UrlUtils.isLocalUrl(root.url.toString())
            if (d.zoomFactor !== 1.0 && typeof loader.item.changeZoomFactor === "function") {
                loader.item.changeZoomFactor(d.zoomFactor)
                d.zoomPending = true
            }
            // A local file's history holds no read grant: the grant goes first.
            // A restore loads its own current entry; the url only backs it up.
            if (file)
                root.loadFileUrl(file[0], file[1])
            else if (isLocal && root.fileReadAccessUrl && typeof loader.item.loadFileUrl === "function")
                loader.item.loadFileUrl(root.localFileUrl, root.fileReadAccessUrl)
            else if (d.pendingState && typeof loader.item.restoreState === "function")
                loader.item.restoreState(d.pendingState, root.url)
            else if (root.url.toString())
                loader.item.url = root.url
            d.pendingState = null
            root.syncFromAdapterItem()
        }

        onStatusChanged: {
            if (status === Loader.Error) {
                console.error("Failed to load WebViewAdapter")
            }
        }
    }

    Connections {
        target: loader.item
        function onUrlChanged() {
            if (root.url !== loader.item.url) root.url = loader.item.url
        }
        function onLinkHovered(hoveredUrl)             { root.linkHovered(hoveredUrl) }
        function onWindowCloseRequested()              { root.windowCloseRequested() }
        function onDownloadRequested(download, token)  {
            const url = download?.url?.toString() ?? ""
            const hostIndex = d.hostDownloads.indexOf(url)
            if (hostIndex >= 0) {
                d.hostDownloads = d.hostDownloads.filter((_, i) => i !== hostIndex)
                root.downloadRequested(download, token)
                return
            }
            // Elsewhere the url never moves to a Download: one of the page
            // shown (a PDF viewer's download button) keeps it as the page.
            const moves = !!loader.item.navigationDownloadMovesUrl
            // The url moved off the page shown is what turned into the
            // Download, also when the Download names where a redirect ended.
            const moved = moves && root.url.toString() !== d.pageUrl.toString()
            d.downloadUrl = moved ? root.url.toString() : url
            // The url may have moved to the Download before it was announced.
            if (moves && d.downloadUrl && d.pageUrl.toString() === d.downloadUrl)
                d.pageUrl = d.previousPageUrl
            root.downloadRequested(download, token)
        }
        function onLinkLongPressed(linkUrl, imageUrl, position) {
            root.linkLongPressed(linkUrl, imageUrl, position)
        }
        function onNewWindowRequested(makeCurrent, requestedUrl, callback) {
            root.newWindowRequested(makeCurrent, requestedUrl, callback)
        }
        function onCertificateError(error)             { root.certificateError(error) }
        function onJavaScriptDialogRequested(request)  { root.javaScriptDialogRequested(request) }
        function onFindTextFinished(result)            { root.findTextFinished(result) }
        function onDevToolsToggled(enabled)            { root.devToolsToggled(enabled) }
        function onRenderProcessTerminated(status, exitCode, willRevive) {
            root._handleRenderProcessTerminated(willRevive)
            root.renderProcessTerminated(status, exitCode, willRevive)
        }
        function onPageCommitted()                     { root.pageCommitted() }
        function onTitleChanged()                      { root.syncFromAdapterItem() }
        function onIconChanged()                       { root.syncFromAdapterItem() }
        function onHtmlPageLoadedChanged()             { root.syncFromAdapterItem() }
    }
}
