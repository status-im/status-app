import QtQuick

import utils

QtObject {
    id: root

    virtual property var snapshotsCache: ({})

    function put(category, key, value) {}

    function get(category, key) {
        return ""
    }

    function purge(category, validKeys) {}

    function getRestoreOpenTabs() {
        return get(BrowserPreferenceKeys.settingsCategory, BrowserPreferenceKeys.keyRestoreOpenTabs) === "true"
    }

    function setRestoreOpenTabs(value) {
        put(BrowserPreferenceKeys.settingsCategory, BrowserPreferenceKeys.keyRestoreOpenTabs, value ? "true" : "false")
    }

    // On unless the user turned it off.
    function getSuggestDefaultViewer() {
        return get(BrowserPreferenceKeys.settingsCategory, BrowserPreferenceKeys.keySuggestDefaultViewer) !== "false"
    }

    // Turning the offer on forgets every "Never ask" and "Later".
    function setSuggestDefaultViewer(value) {
        put(BrowserPreferenceKeys.settingsCategory, BrowserPreferenceKeys.keySuggestDefaultViewer, value ? "true" : "false")
        if (!value)
            return
        put(BrowserPreferenceKeys.settingsCategory, BrowserPreferenceKeys.keyDefaultViewerNeverAsked, "[]")
        put(BrowserPreferenceKeys.settingsCategory, BrowserPreferenceKeys.keyDefaultViewerPostponedRelease, "")
    }

    // The formats (DefaultViewerTypes.key) the user does not want the offer for.
    function getDefaultViewerNeverAsked() {
        try {
            const parsed = JSON.parse(get(BrowserPreferenceKeys.settingsCategory,
                                          BrowserPreferenceKeys.keyDefaultViewerNeverAsked) || "[]")
            return Array.isArray(parsed) ? parsed.filter(format => typeof format === "string") : []
        } catch (e) {
            return []
        }
    }

    function addDefaultViewerNeverAsked(format) {
        const formats = getDefaultViewerNeverAsked()
        if (!format || formats.includes(format))
            return
        put(BrowserPreferenceKeys.settingsCategory, BrowserPreferenceKeys.keyDefaultViewerNeverAsked,
            JSON.stringify(formats.concat([format])))
    }

    // The release (DefaultViewerOffer.release) the user put the offer off in.
    function getDefaultViewerPostponedRelease() {
        return get(BrowserPreferenceKeys.settingsCategory, BrowserPreferenceKeys.keyDefaultViewerPostponedRelease) || ""
    }

    function setDefaultViewerPostponedRelease(release) {
        put(BrowserPreferenceKeys.settingsCategory, BrowserPreferenceKeys.keyDefaultViewerPostponedRelease, release || "")
    }

    function getOpenTabs() {
        const raw = get(BrowserPreferenceKeys.settingsCategory, BrowserPreferenceKeys.keyOpenTabs)
        if (!raw)
            return []
        try {
            const parsed = JSON.parse(raw)
            if (!Array.isArray(parsed))
                return []
            return parsed.filter(t => t && String(t.url || "").trim() !== "")
        } catch (e) {
            return []
        }
    }

    function setOpenTabs(tabsArray) {
        put(BrowserPreferenceKeys.settingsCategory, BrowserPreferenceKeys.keyOpenTabs, JSON.stringify(tabsArray || []))
    }

    function getCurrentTabIndex() {
        return parseInt(get(BrowserPreferenceKeys.settingsCategory, BrowserPreferenceKeys.keyCurrentTabIndex)) || 0
    }

    function setCurrentTabIndex(idx) {
        put(BrowserPreferenceKeys.settingsCategory, BrowserPreferenceKeys.keyCurrentTabIndex, String(idx | 0))
    }

    function clearOpenTabsSession() {
        setOpenTabs([])
        setCurrentTabIndex(0)
    }

    function getSnapshot(uid) {
        if (!uid)
            return ""

        if (snapshotsCache[uid])
            return snapshotsCache[uid]

        const snapshot = get(BrowserPreferenceKeys.snapshotsCategory, uid)
        if (snapshot)
            snapshotsCache[uid] = snapshot
        return snapshot || ""
    }

    function setSnapshot(uid, dataUri) {
        if (!uid || !dataUri)
            return

        snapshotsCache[uid] = dataUri
        put(BrowserPreferenceKeys.snapshotsCategory, uid, dataUri)
    }

    function purgeSnapshots(validUids) {
        const list = Array.isArray(validUids) ? validUids.filter(uid => !!uid) : []
        const keep = {}
        for (const uid of list) {
            keep[uid] = true
        }

        const nextCache = {}
        for (const uid in snapshotsCache) {
            if (keep[uid])
                nextCache[uid] = snapshotsCache[uid]
        }
        snapshotsCache = nextCache
        purge(BrowserPreferenceKeys.snapshotsCategory, list)
    }

    function getDownloadHistoryRaw() {
        return get(BrowserPreferenceKeys.downloadsHistoryCategory,
                   BrowserPreferenceKeys.keyDownloadRecords)
    }

    function setDownloadHistoryRaw(raw) {
        put(BrowserPreferenceKeys.downloadsHistoryCategory,
            BrowserPreferenceKeys.keyDownloadRecords,
            raw || "[]")
    }

    function clearDownloadHistoryRaw() {
        setDownloadHistoryRaw("[]")
    }
}
