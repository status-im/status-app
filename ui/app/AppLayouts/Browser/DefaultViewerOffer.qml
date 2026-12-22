import QtQuick

import StatusQ.Core

import utils

/// Offers to make Status the app that opens a file type while a Tab shows a file
/// of that type another app handed over. Only the user picks a default on
/// Android: the offer leads to the system's choice of app, and only while no app
/// opens the type. Elsewhere the platform says nothing and the offer never shows.
///
/// The user can put the offer off: "Never ask" for the shown type for good,
/// "Later" for every type until the next major upgrade of the app.
QtObject {
    id: root

    /// The current Tab's Opened File while the Tab shows it, else "".
    property string openedFile: ""
    /// The type the system was asked about in this run.
    property string askedType: ""
    /// The running app's version; "Later" holds for its release.
    property string appVersion: Qt.application.version

    property var fileTypeFn: file => SystemUtils.openedFileInfo(file).mimeType ?? ""
    property var defaultViewerFn: (type, file) => SystemUtils.defaultViewer(type, file)
    property var offerFn: (type, file) => SystemUtils.offerDefaultViewer(type, file)
    /// What the system says about the type, for the log.
    property var reportFn: (type, file) => SystemUtils.defaultViewerReport(type, file)
    /// Keeps what the user answered: whether they want the offer, the formats
    /// (DefaultViewerTypes.key) they said "Never ask" for and the release
    /// they said "Later" in.
    property BrowserPreferencesStoreBase preferences: BrowserPreferencesStoreBase {}

    /// What the platform last said about fileType: "self", "none", "once",
    /// "other:<app name>" or "". "once": the user picked Status in the
    /// system's dialog, but Android did not keep it as the default.
    property string defaultViewer: ""
    property bool suggested: true
    /// The user said "Never ask" for fileType.
    property bool neverAsked: false
    /// The user said "Later" in this release, or in this run.
    property bool postponed: false
    /// "Later" in a run whose version names no release.
    property bool postponedForRun: false

    /// The release appVersion belongs to, "2.40" for "2.40.1": the part that
    /// changes with a major upgrade. "" for a version without one.
    readonly property string release: {
        const match = /^v?(\d+)\.(\d+)/.exec(appVersion)
        return match ? match[1] + "." + match[2] : ""
    }
    readonly property string fileType: openedFile ? String(fileTypeFn(openedFile) || "").toLowerCase() : ""
    /// How the offer names fileType; "" for a type Status does not claim.
    readonly property string typeName: DefaultViewerTypes.name(fileType)
    readonly property bool shown: typeName !== "" && suggested && !neverAsked && !postponed
                                  && askedType !== fileType && defaultViewer === "none"

    /// Status opens the type now, after the user went through the offer.
    signal confirmed(string typeName)
    /// Android opened the type in Status just once; the offer is not made for it again.
    signal openedOnce(string typeName)

    // Reads fileType, not typeName: it runs on fileTypeChanged, maybe before typeName follows.
    function refresh() {
        suggested = preferences.getSuggestDefaultViewer()
        const format = DefaultViewerTypes.key(fileType)
        neverAsked = format !== "" && preferences.getDefaultViewerNeverAsked().includes(format)
        postponed = postponedForRun || (release !== "" && preferences.getDefaultViewerPostponedRelease() === release)
        const was = defaultViewer
        defaultViewer = format ? (defaultViewerFn(fileType, openedFile) || "") : ""
        log("state " + (defaultViewer || "unknown"))
        if (askedType && askedType === fileType && was !== "self" && defaultViewer === "self") {
            // One confirmation for an accepted offer, however often its type shows again.
            askedType = ""
            confirmed(DefaultViewerTypes.name(fileType))
        } else if (askedType && askedType === fileType && defaultViewer === "once") {
            // Android keeps "Always" only for the app at the top of its dialog; asking again would not help.
            askedType = ""
            neverAsk()
            openedOnce(DefaultViewerTypes.name(fileType))
        }
    }

    function accept() {
        // Only a shown system choice hides the offer; otherwise the user can choose again.
        const asked = offerFn(fileType, openedFile)
        if (asked)
            askedType = fileType
        log(asked ? "asked the system" : "the system was not asked", true)
    }

    // One line per change of what the system says, and one per offer.
    property string logged: ""
    function log(what, always = false) {
        if (!fileType || !DefaultViewerTypes.key(fileType))
            return
        const line = what + ": " + (reportFn(fileType, openedFile) || fileType)
        if (!always && line === logged)
            return
        logged = line
        console.info("default viewer:", line)
    }

    /// Not for this format again.
    function neverAsk() {
        const format = DefaultViewerTypes.key(fileType)
        if (!format)
            return
        neverAsked = true
        preferences.addDefaultViewerNeverAsked(format)
    }

    /// Not again before the next major upgrade; a version that names no
    /// release holds the offer back for this run.
    function postpone() {
        postponed = true
        if (release)
            preferences.setDefaultViewerPostponedRelease(release)
        else
            postponedForRun = true
    }

    onFileTypeChanged: refresh()
    Component.onCompleted: refresh()

    // The user comes back from the system screen or from the settings.
    readonly property Connections appState: Connections {
        target: Qt.application
        function onStateChanged() {
            if (Qt.application.state === Qt.ApplicationActive && root.typeName)
                root.refresh()
        }
    }
}
