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
    property var defaultViewerFn: type => SystemUtils.defaultViewer(type)
    property var offerFn: type => SystemUtils.offerDefaultViewer(type)
    /// Whether the user wants the offer; the host keeps it.
    property var suggestedFn: () => true
    /// The formats (DefaultViewerTypes.key) the user said "Never ask" for; the host keeps them.
    property var neverAskedFn: () => []
    property var neverAskFn: format => {}
    /// The release (DefaultViewerTypes.release) the user said "Later" in; the host keeps it.
    property var postponedReleaseFn: () => ""
    property var postponeFn: release => {}

    /// What the platform last said about fileType: "self", "none", "other:<app name>" or "".
    property string defaultViewer: ""
    property bool suggested: true
    /// The user said "Never ask" for fileType.
    property bool neverAsked: false
    /// The user said "Later" in this release, or in this run.
    property bool postponed: false
    property bool postponedInRun: false

    readonly property string fileType: openedFile ? String(fileTypeFn(openedFile) || "").toLowerCase() : ""
    /// How the offer names fileType; "" for a type Status does not claim.
    readonly property string typeName: DefaultViewerTypes.name(fileType)
    readonly property bool shown: typeName !== "" && suggested && !neverAsked && !postponed
                                  && askedType !== fileType && defaultViewer === "none"

    /// Status opens the type now, after the user went through the offer.
    signal confirmed(string typeName)

    // Reads fileType, not typeName: it runs on fileTypeChanged, maybe before typeName follows.
    function refresh() {
        suggested = !!suggestedFn()
        const format = DefaultViewerTypes.key(fileType)
        neverAsked = format !== "" && (neverAskedFn() ?? []).includes(format)
        const release = DefaultViewerTypes.release(appVersion)
        postponed = postponedInRun || (release !== "" && postponedReleaseFn() === release)
        const was = defaultViewer
        defaultViewer = format ? (defaultViewerFn(fileType) || "") : ""
        if (askedType && askedType === fileType && was !== "self" && defaultViewer === "self")
            confirmed(DefaultViewerTypes.name(fileType))
    }

    function accept() {
        // Only a shown system choice hides the offer; otherwise the user can choose again.
        if (offerFn(fileType))
            askedType = fileType
    }

    /// Not for this format again.
    function neverAsk() {
        const format = DefaultViewerTypes.key(fileType)
        if (!format)
            return
        neverAsked = true
        neverAskFn(format)
    }

    /// Not again before the next major upgrade; a version that names no
    /// release holds the offer back for this run.
    function postpone() {
        postponedInRun = true
        postponed = true
        const release = DefaultViewerTypes.release(appVersion)
        if (release)
            postponeFn(release)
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
