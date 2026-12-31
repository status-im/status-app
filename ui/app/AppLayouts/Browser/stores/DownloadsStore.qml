import QtCore
import QtQuick

import StatusQ
import StatusQ.Core
import StatusQ.Core.Utils as SQUtils
import StatusQ.Internal

import utils

import AppLayouts.Browser.adapters

/**
 * Owns Download Records for the browser (see Browser CONTEXT / ADR 0006).
 * Live Backend downloads attach to Records; the list identity is the Record.
 * Download History persists via preferencesStore (create + terminal only).
 *
 * downloadModel is a JS array of DownloadRecord objects (not ObjectModel):
 * ObjectModel treats entries as visual QQuickItems and crashes ListView.
 */
QtObject {
    id: root

    // Array of DownloadRecord; reassigned on change so ListView refreshes.
    property var downloadModel: []

    // Session-only Download Pill strip. Never restored from Download History (ADR 0006).
    property var downloadStripModel: []

    /// Newest-first list for the Downloads overview. Recomputes when downloadModel
    /// changes so an open TabsBookmarksOverviewModal stays live (not a createObject snapshot).
    readonly property var downloadsListModel: {
        const src = downloadModel
        const list = []
        for (let i = src.length - 1; i >= 0; --i)
            list.push(src[i])
        return list
    }

    // Browser preferences (same mechanism as Tab Session). Optional in unit tests.
    property var preferencesStore: null

    property int historyCap: 200
    property int historySaveDebounceMs: 700

    // Host Download Target policy: platform downloads location (overridable in tests).
    property string downloadsDirectory: {
        const loc = StandardPaths.writableLocation(StandardPaths.DownloadLocation)
        return loc ? UrlUtils.convertUrlToLocalPath(loc) : ""
    }

    /// The one platform seam: filesystem, share/clipboard, and the two platform
    /// facts the store branches on. Production injects nothing — the default
    /// wraps SystemUtils / ShareUtils / ClipboardUtils; tests inject one fake:
    /// - fileExists(path) → bool — disk existence probe (Missing File, collisions)
    /// - ensureDirectory(path) → bool — create the downloads directory
    /// - sharePaths([path]) — mobile share sheet for files
    /// - shareText(text) — mobile share sheet for text/URL
    /// - copyText(text) — desktop Copy file path / Copy URL
    /// - openFile(url) → bool — hand a file to the OS; false when no app took it
    /// - showInFolder(path) — desktop reveals file; Android opens system Downloads UI
    /// - preferShareSheet: bool — mobile → share sheet; desktop → copy
    /// - showInFolderSupported: bool — Desktop + Android; hidden on iOS
    ///   (ADR 0006)
    property var platform: ({
        fileExists: function(path) { return SystemUtils.fileExists(path) },
        ensureDirectory: function(path) { return SystemUtils.ensureDirectory(path) },
        sharePaths: function(paths) { SystemUtils.sharePaths(paths) },
        shareText: function(text) { ShareUtils.shareText(text) },
        copyText: function(text) { ClipboardUtils.setText(text) },
        openFile: function(url) { return Qt.openUrlExternally(url) },
        showInFolder: function(path) { SystemUtils.showInFolder(path) },
        preferShareSheet: SQUtils.Utils.isMobile,
        showInFolderSupported: !SQUtils.Utils.isIOS
    })

    /// Emitted when a host Web View no longer owns any non-terminal Downloads.
    /// BrowserWebViewContext destroys Retained Views on this signal (ADR 0006 §6).
    signal viewDownloadsCleared(var view)

    readonly property QtObject d: QtObject {

        readonly property url downloadRecordUrl: Qt.resolvedUrl("DownloadRecord.qml")

        readonly property Timer historySaveTimer: Timer {
            interval: Math.max(0, root.historySaveDebounceMs)
            repeat: false
            onTriggered: root.saveDownloadHistoryNow()
        }

        // Records armed for Retry, keyed by the token handed to the Backend. No
        // expiry: an entry only ever matches the re-issue it was minted for, so an
        // unanswered arm captures nothing — it is dropped when it goes stale.
        readonly property var pendingRetries: ({})
        property int lastRetryToken: 0

        // Replaces the list with Records built from `dtos`; the dropped ones
        // die unless still running.
        function restore(dtos) {
            const component = Qt.createComponent(downloadRecordUrl)
            if (component.status !== Component.Ready) {
                console.error("DownloadsStore: failed to load DownloadRecord:", component.errorString())
                return
            }

            const restored = []
            for (let i = 0; i < dtos.length; ++i) {
                const dto = dtos[i]
                if (!dto)
                    continue
                const record = component.createObject(root)
                root.applyDto(record, dto)
                record.offTheRecord = !!dto.offTheRecord
                if (!record.isTerminal) {
                    record.state = AbstractWebView.DownloadState.DownloadInterrupted
                    record.isPaused = false
                }
                record.terminalReached.connect(function() {
                    root.scheduleSaveDownloadHistory()
                })
                restored.push(record)
            }

            const kept = []
            for (let i = 0; i < root.downloadModel.length; ++i) {
                const previous = root.downloadModel[i]
                if (previous && !destroyRecord(previous))
                    kept.push(previous)
            }
            root.downloadModel = restored.concat(kept)
            root.enforceHistoryCap()
            return restored
        }

        // A Record that is running again, or no longer retryable, can no longer be
        // the target of an arm; swept on the next armRetry.
        function dropStaleRetries() {
            for (const token in d.pendingRetries) {
                const record = d.pendingRetries[token]
                if (!record || !root.canRetryFromMenu(record))
                    delete d.pendingRetries[token]
            }
        }

        function forgetPendingRetry(record) {
            for (const token in d.pendingRetries) {
                if (d.pendingRetries[token] === record)
                    delete d.pendingRetries[token]
            }
        }

        function maybeEmitViewDownloadsCleared(view) {
            if (!view)
                return
            if (!root.viewHasNonTerminalDownloads(view))
                root.viewDownloadsCleared(view)
        }

        /// Sanitize a suggested file name and resolve a free Download Target under downloadsDirectory.
        /// Collisions with existing files or in-session Records get "(1)", "(2)", … suffixes;
        /// the path of `ownRecord` is not one.
        function resolveDownloadTarget(suggestedFileName, ownRecord) {
            const dir = root.downloadsDirectory.replace(/[/\\]+$/, "")
            if (root.platform && root.platform.ensureDirectory)
                root.platform.ensureDirectory(dir)

            let name = String(suggestedFileName || "").trim()
            if (!name)
                name = "download.bin"
            name = name.replace(/[\\/]/g, "_")

            let candidate = d.joinPath(dir, name)
            let n = 1
            while (d.pathTaken(candidate, ownRecord)) {
                candidate = d.joinPath(dir, d.withCollisionSuffix(name, n))
                n += 1
                if (n > 1000)
                    break
            }
            return candidate
        }

        /// Destroy a Record: as createObject(root) children they outlive removal
        /// from downloadModel. Returns false for one still driving a Download.
        function destroyRecord(record) {
            if (!record || !record.isTerminal)
                return false
            d.forgetPendingRetry(record)
            root.dismissRecordFromStrip(record)
            record.detach()
            record.destroy()
            return true
        }

        function pathTaken(path, ownRecord) {
            if (root.platform && root.platform.fileExists && root.platform.fileExists(path))
                return true
            for (let i = 0; i < root.downloadModel.length; ++i) {
                const record = root.downloadModel[i]
                if (record && record !== ownRecord && record.targetPath === path)
                    return true
            }
            return false
        }

        function joinPath(dir, fileName) {
            if (!dir)
                return fileName
            if (dir.endsWith("/") || dir.endsWith("\\"))
                return dir + fileName
            return dir + "/" + fileName
        }

        function splitPath(path) {
            const s = String(path)
            const slash = Math.max(s.lastIndexOf("/"), s.lastIndexOf("\\"))
            if (slash < 0)
                return { dir: "", fileName: s }
            return { dir: s.substring(0, slash), fileName: s.substring(slash + 1) }
        }

        function withCollisionSuffix(fileName, n) {
            const dot = fileName.lastIndexOf(".")
            if (dot <= 0)
                return fileName + " (" + n + ")"
            return fileName.substring(0, dot) + " (" + n + ")" + fileName.substring(dot)
        }
    }

    /// hostView is the host Web View (LazyWebViewAdapter) that owns this Download.
    /// Required for Retained View ownership; Backend download.view is unreliable on mobile.
    function addDownload(download, hostView) {
        const component = Qt.createComponent(d.downloadRecordUrl)
        if (component.status !== Component.Ready) {
            console.error("DownloadsStore: failed to load DownloadRecord:", component.errorString())
            return null
        }
        const record = component.createObject(root)
        record.attach(download)
        if (hostView)
            record.originatingView = hostView
        else if (download && download.view)
            record.originatingView = download.view

        if (hostView && hostView.offTheRecord !== undefined)
            record.offTheRecord = !!hostView.offTheRecord
        else if (download) {
            if (download.offTheRecord !== undefined)
                record.offTheRecord = !!download.offTheRecord
            else if (download.view && download.view.offTheRecord !== undefined)
                record.offTheRecord = !!download.view.offTheRecord
        }
        record.terminalReached.connect(function() {
            root.scheduleSaveDownloadHistory()
            d.maybeEmitViewDownloadsCleared(record.originatingView)
        })
        downloadModel = downloadModel.concat([record])
        // Newest pills first — strip shifts existing items right (animated in the view).
        downloadStripModel = [record].concat(downloadStripModel)
        root.enforceHistoryCap()
        root.scheduleSaveDownloadHistory()
        return record
    }

    /// Arm a Retry for `record` and return the opaque token to pass to the
    /// Backend's downloadUrl. The Download Request carrying it back reattaches
    /// onto this Record instead of starting a new History row.
    function armRetry(record) {
        d.dropStaleRetries()
        if (!record)
            return ""
        const token = "retry-" + (++d.lastRetryToken)
        d.pendingRetries[token] = record
        return token
    }

    /// Bind a live Backend download to a Record and accept it: the Record armed
    /// under `token` when there is one, a new Record otherwise. Returns the Record.
    function attachDownload(download, hostView, token) {
        if (!download)
            return null

        let record = null
        const pending = token ? d.pendingRetries[token] : null
        if (pending) {
            delete d.pendingRetries[token]
            record = reattachForRetry(pending, download, hostView)
        }
        // No arm, or reattach declined (Record already dropped from History):
        // track as new rather than accept untracked — a duplicate History row
        // beats a lost Download.
        if (!record)
            record = addDownload(download, hostView)

        acceptLiveDownload(download, record)
        return record
    }

    /// Retry: re-bind a new live Backend Download onto an existing Interrupted/Cancelled
    /// Record so History / overview keep one identity (no duplicate Cancelled + InProgress).
    function reattachForRetry(record, download, hostView) {
        if (!record || !download)
            return null
        // Dropped by clear/evict, so already queued for destroy() — reattaching
        // would resurrect a dying QObject. The caller starts a fresh Record.
        if (downloadModel.indexOf(record) < 0)
            return null

        record.errorString = ""
        record.missingFile = false
        record.startTime = new Date()
        record.receivedBytes = 0
        record.isPaused = false
        record.state = AbstractWebView.DownloadState.DownloadRequested

        if (hostView)
            record.originatingView = hostView
        else if (download.view)
            record.originatingView = download.view

        if (hostView && hostView.offTheRecord !== undefined)
            record.offTheRecord = !!hostView.offTheRecord

        record.attach(download)

        // Newest in History (oldest-first array → append).
        const rest = []
        for (let i = 0; i < downloadModel.length; ++i) {
            if (downloadModel[i] !== record)
                rest.push(downloadModel[i])
        }
        downloadModel = rest.concat([record])

        // Front of the session strip.
        dismissRecordFromStrip(record)
        downloadStripModel = [record].concat(downloadStripModel)

        return record
    }

    /// True while any Download Record is still non-terminal.
    readonly property bool hasNonTerminalDownloads: {
        for (let i = 0; i < downloadModel.length; ++i) {
            const record = downloadModel[i]
            if (record && !record.isTerminal)
                return true
        }
        return false
    }

    /// True while any Download Record for this host Web View is still non-terminal.
    function viewHasNonTerminalDownloads(view) {
        if (!view)
            return false
        for (let i = 0; i < downloadModel.length; ++i) {
            const record = downloadModel[i]
            if (!record || record.originatingView !== view)
                continue
            // Read state via isTerminalState — isTerminal can lag behind
            // onStateChanged when called from a terminalReached handler.
            if (record.isTerminalState) {
                if (!record.isTerminalState(record.state))
                    return true
            } else if (!record.isTerminal) {
                return true
            }
        }
        return false
    }

    /// Remove a Record from the Download Pill strip only (History / downloadModel unchanged).
    function dismissRecordFromStrip(record) {
        if (!record)
            return
        for (let i = 0; i < downloadStripModel.length; ++i) {
            if (downloadStripModel[i] === record) {
                const next = downloadStripModel.slice()
                next.splice(i, 1)
                downloadStripModel = next
                return
            }
        }
    }

    function clearDownloadStrip() {
        downloadStripModel = []
    }

    function openRecord(record) {
        if (!record || record.missingFile)
            return
        if (root.platform.openFile(UrlUtils.urlFromUserInput(record.targetPath)))
            return
        // No app took the file: show it in the system Downloads instead.
        if (root.platform.showInFolderSupported)
            root.platform.showInFolder(record.targetPath)
    }

    function openDirectoryForRecord(record) {
        if (!record || !canShowInFolder(record))
            return
        // Prefer the file path so desktop can reveal/select it; Android opens
        // the system Downloads UI and ignores the path.
        const path = record.targetPath || record.downloadDirectory
        if (!path)
            return
        if (root.platform && root.platform.showInFolder)
            root.platform.showInFolder(path)
    }

    /// Lazy Missing File probe for Completed Records (list shown / app foreground).
    function refreshMissingFiles() {
        for (let i = 0; i < downloadModel.length; ++i) {
            const record = downloadModel[i]
            if (!record)
                continue
            if (record.state !== AbstractWebView.DownloadState.DownloadCompleted) {
                record.missingFile = false
                continue
            }
            const path = record.targetPath
            record.missingFile = !(path && root.platform && root.platform.fileExists
                                   && root.platform.fileExists(path))
        }
    }

    function canRetryFromMenu(record) {
        if (!record || record.isInline)
            return false
        return record.state === AbstractWebView.DownloadState.DownloadInterrupted
            || record.state === AbstractWebView.DownloadState.DownloadCancelled
    }

    function canRetryFromTap(record) {
        if (!record || record.isInline)
            return false
        return record.state === AbstractWebView.DownloadState.DownloadInterrupted
    }

    function canShareFile(record) {
        if (!record || record.missingFile)
            return false
        return record.state === AbstractWebView.DownloadState.DownloadCompleted
            && !!record.targetPath
    }

    function canShowInFolder(record) {
        if (!root.platform || !root.platform.showInFolderSupported || !record || record.missingFile)
            return false
        return record.state === AbstractWebView.DownloadState.DownloadCompleted
            && !!record.targetPath
    }

    function canShareUrl(record) {
        return canShareUrlString(sourceUrlString(record))
    }

    /// blob: and data: URLs address memory in the page that made them.
    function canShareUrlString(url) {
        const text = String(url || "")
        return text.length > 0 && !/^(blob|data):/i.test(text)
    }

    function sourceUrlString(record) {
        if (!record || record.url === undefined || record.url === null)
            return ""
        // String(url) is QUrl's pretty form, which decodes %20 into a space; a
        // URL parser re-encodes it so the link survives being shared as text.
        const text = String(record.url)
        try {
            return new URL(text).href
        } catch (e) {
            return text
        }
    }

    /// Mobile: system share sheet. Desktop: copy the Download Target path.
    function shareFile(record) {
        if (!canShareFile(record))
            return false
        return sharePath(record.targetPath)
    }

    /// Same share-vs-copy policy for a local file (an Opened File's Tab).
    function sharePath(path) {
        if (!path)
            return false
        if (root.platform.preferShareSheet) {
            if (root.platform.sharePaths)
                root.platform.sharePaths([path])
        } else if (root.platform.copyText) {
            root.platform.copyText(path)
        }
        return true
    }

    /// Mobile: system share sheet. Desktop: copy the source URL.
    function shareUrl(record) {
        return shareUrlString(sourceUrlString(record))
    }

    /// Same share-vs-copy policy for a raw URL (link long-press menu).
    function shareUrlString(url) {
        const text = String(url || "")
        if (!canShareUrlString(text))
            return false
        if (root.platform.preferShareSheet) {
            if (root.platform.shareText)
                root.platform.shareText(text)
        } else if (root.platform.copyText) {
            root.platform.copyText(text)
        }
        return true
    }

    // Formatting lives with the pill: elideFileName in
    // webview/DownloadFormatUtils.js, the status wording in DownloadPill.qml.

    /// Accept the live Backend download into a resolved Download Target and update the Record.
    /// Mobile-shaped: accept(path). WebEngine-shaped: set downloadDirectory/fileName then accept().
    /// Returns the resolved Download Target path.
    function acceptLiveDownload(download, record) {
        if (!download)
            return ""

        const isWebEngine = download.downloadDirectory !== undefined
        const suggested = download.suggestedFileName || download.downloadFileName || "download.bin"
        // The Record already has the path that WebEngine suggests. On phones it can only have the one of
        // an earlier attempt, and a cancelled transfer may still delete the file there.
        const target = d.resolveDownloadTarget(suggested, isWebEngine ? record : null)
        const parts = d.splitPath(target)

        if (record) {
            record.downloadDirectory = parts.dir
            record.fileName = parts.fileName
        }

        if (isWebEngine) {
            download.downloadDirectory = parts.dir
            download.downloadFileName = parts.fileName
            download.accept()
        } else {
            // MobileWebViewDownload
            download.accept(target)
        }

        if (record)
            record.syncFromLive()

        return target
    }

    function scheduleSaveDownloadHistory() {
        if (!preferencesStore)
            return
        if (historySaveDebounceMs <= 0) {
            saveDownloadHistoryNow()
            return
        }
        d.historySaveTimer.restart()
    }

    function saveDownloadHistoryNow() {
        if (!preferencesStore || !preferencesStore.setDownloadHistoryRaw)
            return

        let persistable = []
        for (let i = 0; i < downloadModel.length; ++i) {
            const record = downloadModel[i]
            if (!record || record.offTheRecord)
                continue
            persistable.push(serializeRecord(record))
        }
        if (persistable.length > historyCap)
            persistable = persistable.slice(persistable.length - historyCap)

        preferencesStore.setDownloadHistoryRaw(JSON.stringify(persistable))
    }

    function restoreDownloadHistory() {
        if (!preferencesStore || !preferencesStore.getDownloadHistoryRaw)
            return

        const raw = preferencesStore.getDownloadHistoryRaw()
        if (!raw)
            return

        let parsed = []
        try {
            parsed = JSON.parse(raw)
        } catch (e) {
            console.warn("DownloadsStore: invalid Download History JSON")
            return
        }
        if (!Array.isArray(parsed))
            return

        d.restore(parsed)
    }

    /// Every Record as plain data, private ones included, for the store a
    /// later layout builds (memory only: see restoreRecords). A History write
    /// still pending is made now, as this store is about to go.
    function captureRecords() {
        if (d.historySaveTimer.running) {
            d.historySaveTimer.stop()
            saveDownloadHistoryNow()
        }
        const records = []
        for (let i = 0; i < downloadModel.length; ++i) {
            const record = downloadModel[i]
            if (record)
                records.push(Object.assign(serializeRecord(record), {
                    offTheRecord: !!record.offTheRecord,
                    stripIndex: downloadStripModel.indexOf(record)
                }))
        }
        return records
    }

    /// Replaces the list with captureRecords() of an earlier store.
    function restoreRecords(records) {
        if (!Array.isArray(records))
            return
        const dtos = records.filter(dto => !!dto)
        const restored = d.restore(dtos) ?? []
        downloadStripModel = restored
            .map((record, i) => ({ record, at: dtos[i].stripIndex ?? -1 }))
            .filter(entry => entry.record && entry.at >= 0)
            .sort((a, b) => a.at - b.at)
            .map(entry => entry.record)
    }

    /// Clear Download History Records only — files on disk are left alone (ADR 0006).
    function clearDownloadHistory() {
        // Non-terminal Records stay — they still drive a Retained View (§6).
        const kept = []
        for (let i = 0; i < downloadModel.length; ++i) {
            const record = downloadModel[i]
            if (record && !d.destroyRecord(record))
                kept.push(record)
        }
        downloadModel = kept
        downloadStripModel = []
        if (preferencesStore && preferencesStore.clearDownloadHistoryRaw)
            preferencesStore.clearDownloadHistoryRaw()
        else if (preferencesStore && preferencesStore.setDownloadHistoryRaw)
            preferencesStore.setDownloadHistoryRaw("[]")
    }

    function enforceHistoryCap() {
        // Only terminal Records are evictable — a running Download keeps its Record.
        let persistableIndexes = []
        for (let i = 0; i < downloadModel.length; ++i) {
            const record = downloadModel[i]
            if (record && !record.offTheRecord && record.isTerminal)
                persistableIndexes.push(i)
        }
        if (persistableIndexes.length <= historyCap)
            return

        const removeCount = persistableIndexes.length - historyCap
        const drop = {}
        for (let r = 0; r < removeCount; ++r)
            drop[persistableIndexes[r]] = true

        const next = []
        for (let i = 0; i < downloadModel.length; ++i) {
            if (drop[i])
                d.destroyRecord(downloadModel[i])
            else
                next.push(downloadModel[i])
        }
        downloadModel = next
    }

    function serializeRecord(record) {
        return {
            url: String(record.url || ""),
            fileName: record.fileName || "",
            downloadDirectory: record.downloadDirectory || "",
            mimeType: record.mimeType || "",
            isInline: !!record.isInline,
            startTime: record.startTime instanceof Date
                       ? record.startTime.toISOString()
                       : String(record.startTime || ""),
            state: record.state,
            totalBytes: record.totalBytes,
            errorString: record.errorString || ""
            // receivedBytes intentionally omitted — progress is never persisted
        }
    }

    function applyDto(record, dto) {
        record.url = dto.url || ""
        record.fileName = dto.fileName || ""
        record.downloadDirectory = dto.downloadDirectory || ""
        record.mimeType = dto.mimeType || ""
        record.isInline = !!dto.isInline
        record.startTime = dto.startTime ? new Date(dto.startTime) : new Date()
        record.state = dto.state !== undefined
                      ? dto.state
                      : AbstractWebView.DownloadState.DownloadInterrupted
        record.totalBytes = dto.totalBytes !== undefined ? dto.totalBytes : -1
        record.errorString = dto.errorString || ""
        record.receivedBytes = 0
        record.isPaused = false
        record.offTheRecord = false
        record.liveDownload = null
    }

}
