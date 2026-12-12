pragma ComponentBehavior: Bound

import QtQuick
import QtQml.Models
import QtModelsToolkit

import StatusQ.Core.Utils

// Resolves the profile URLs among the given links.
QObject {
    id: root

    // The links to resolve, as Utils.bareStatusUrls() picks them. A list
    // property notifies only when its content changes, so handing over an
    // equal list keeps the pending requests.
    required property list<string> urls
    property var contactsModel: null
    // A profile value of false defers the request until a batch frees capacity.
    property QtObject profileUrlResolver: null
    readonly property var links: {
        d.revision
        const result = {}
        for (let i = 0; i < entries.count; ++i) {
            const entry = entries.objectAt(i)
            if (entry && entry.profile.title)
                result[entry.modelData.url] = entry.profile
        }
        return result
    }

    onUrlsChanged: d.scheduleRefresh()
    onProfileUrlResolverChanged: d.scheduleRefresh()
    Component.onCompleted: Qt.callLater(d.refresh)
    Component.onDestruction: { d.alive = false; d.releasePending() }

    QtObject {
        id: d
        property QtObject requestResolver: null
        property var candidateUrls: []
        property var profiles: ({})
        readonly property var pendingUrls: candidateUrls.filter(url => !(url in profiles))
        readonly property var deferredUrls: candidateUrls.filter(url => profiles[url] === false)
        readonly property var rows: Object.keys(profiles).filter(url => !!profiles[url]?.publicKey).map(url => ({
            url,
            publicKey: profiles[url].publicKey,
            name: profiles[url].displayName || ""
        }))
        property int revision: 0
        // False once the context is torn down: a deferred refresh can still run
        // then, but none of the QML functions here can be called.
        property bool alive: true

        function releasePending() {
            if (d.requestResolver && d.pendingUrls.length)
                d.requestResolver.releaseProfileUrls(JSON.stringify(d.pendingUrls))
            d.requestResolver = null
        }

        function scheduleRefresh() {
            d.releasePending()
            d.candidateUrls = []
            d.profiles = {}
            Qt.callLater(d.refresh)
        }

        function refresh() {
            if (!d.alive || !root.profileUrlResolver)
                return

            d.candidateUrls = root.urls.filter(url => /\/u(?:\/|#)/.test(url))
            if (d.candidateUrls.length) {
                d.requestResolver = root.profileUrlResolver
                d.profiles = d.requestProfiles(d.candidateUrls)
            }
        }

        function requestProfiles(urls) {
            return JSON.parse(d.requestResolver.resolveProfileUrls(JSON.stringify(urls)))
        }

        function invalidate() { ++d.revision }
    }

    Connections {
        target: d.pendingUrls.length || d.deferredUrls.length ? d.requestResolver : null

        function onProfileUrlsResolved(profilesJson) {
            const resolved = JSON.parse(profilesJson)
            const updated = d.pendingUrls.filter(url => url in resolved)
            const deferred = d.deferredUrls
            if (!updated.length && !deferred.length)
                return

            let changed = updated.length > 0
            const profiles = Object.assign({}, d.profiles)
            for (const url of updated)
                profiles[url] = resolved[url]
            if (deferred.length) {
                const retried = d.requestProfiles(deferred)
                for (const url of deferred) {
                    if (!(url in retried)) {
                        delete profiles[url]
                        changed = true
                    } else if (retried[url] !== false) {
                        profiles[url] = retried[url]
                        changed = true
                    }
                }
            }
            if (changed)
                d.profiles = profiles
        }
    }

    Instantiator {
        id: entries
        model: d.rows
        delegate: ModelEntry {
            id: entry
            required property var modelData
            sourceModel: root.contactsModel
            key: "pubKey"
            value: entry.modelData.publicKey
            readonly property var profile: ({
                title: entry.item?.preferredDisplayName || entry.item?.displayName || entry.modelData.name,
                image: entry.item?.thumbnailImage || entry.item?.icon || ""
            })
            onProfileChanged: Qt.callLater(d.invalidate)
        }
        onObjectAdded: Qt.callLater(d.invalidate)
        onObjectRemoved: Qt.callLater(d.invalidate)
    }
}
