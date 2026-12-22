import QtQml
import QtQuick

import StatusQ.Core
import StatusQ.Core.Utils as SQUtils
import StatusQ.Internal

import utils

import shared.stores as SharedStores
import shared.stores.send

import AppLayouts.stores as AppStores
import AppLayouts.Profile.stores as ProfileStores
import AppLayouts.Browser.stores as BrowserStores
import AppLayouts.Wallet.stores as WalletStores
import AppLayouts.Browser.webview

StatusSectionLoader {
    id: root

    required property AppStores.RootStore rootStore
    required property AppStores.FeatureFlagsStore featureFlagsStore
    required property ProfileStores.AdvancedStore advancedStore
    required property SharedStores.NetworksStore networksStore
    required property SharedStores.CurrenciesStore currencyStore
    required property TransactionStore transactionStore

    required property HandlersManagerLoader popupHandler
    property bool addressRevealNeedsPassword: false

    /// The Browser is turned on (settings and feature flag).
    property bool sectionEnabled: true
    /// The Browser section is the current one.
    property bool sectionCurrent: false
    /// Suspended or Hidden (the owner's one notion of background).
    property bool appInBackground: Qt.application.state === Qt.ApplicationSuspended
                                   || Qt.application.state === Qt.ApplicationHidden

    /// The Backend brings a dropped Browser back as it was: history and audible
    /// Tabs (a Keep-alive reason). Without it the layout stays from the first
    /// visit on.
    property bool dropSupported: BrowserBackendCapabilities.stateRestoreSupported
                                 && BrowserBackendCapabilities.playingAudioSupported

    /// The layout was unloaded: the owner may give the memory back.
    signal uiReleased()

    /// Whether the layout should exist. With dropSupported it is given back
    /// when inactive (BrowserDropPolicy), else kept from the first visit on.
    readonly property bool keepLoaded: dropPolicy.keepLoaded

    /// Opens `url` in a new Tab, now or as soon as the layout is there (it may
    /// be dropped, or not loaded until the app comes to the front).
    function openUrlInNewTab(url) {
        d.open({ url: url })
    }

    /// Opens an Opened File in a Tab, now or as soon as the layout is there.
    function openOpenedFile(fileUrl, refused) {
        d.open({ fileUrl: fileUrl, refused: refused })
    }

    active: root.keepLoaded
    asynchronous: false

    LoggingCategory {
        id: dropLog
        name: "status.browser.drop"
        defaultLogLevel: LoggingCategory.Warning
    }

    BrowserDropPolicy {
        id: dropPolicy

        enabled: root.dropSupported

        shown: root.sectionEnabled && root.sectionCurrent && !root.appInBackground
        current: root.sectionEnabled && root.sectionCurrent
        inBackground: root.appInBackground
        hasLivePage: root.item?.hasLivePage ?? false
        keepAlive: root.item?.keepAlive ?? false

        onDropIdleViewsRequested: {
            console.info(dropLog, "idle Web Views (a Keep-alive reason holds the layout)")
            root.item?.dropIdleTabs?.()
        }
        onDropping: {
            root.item?.captureSession?.()
            root.item?.terminateRenderers?.()
            console.info(dropLog, "Tabs kept in memory:", d.sessionCache.tabs.length)
        }
        onKeepLoadedChanged: console.info(dropLog, "layout", keepLoaded ? "kept" : "dropped")
        onShownChanged: if (shown) root.item?.resumeCurrentTab?.()
    }

    Connections {
        target: SystemUtils
        function onMemoryPressure() { dropPolicy.memoryPressure() }
    }

    QtObject {
        id: d

        readonly property url realUrl: QmlCompiler.browserUrl
        readonly property url privacyWallUrl: QmlCompiler.browserPrivacyWallUrl
        readonly property url targetUrl: rootStore.thirdpartyServicesEnabled ? realUrl : privacyWallUrl

        // Holder for the per-load store instances; rebuilt on each privacy-wall toggle.
        property QtObject storeParent: null

        // Urls and Opened Files waiting for the layout, in arrival order.
        property var pendingOpens: []

        function open(request) {
            if (root.item && root.status === Loader.Ready)
                d.deliver(root.item, request)
            else
                d.pendingOpens = d.pendingOpens.concat([request])
        }

        // BrowserPrivacyWall (privacy mode) opens nothing.
        function deliver(layout, request) {
            if (request.fileUrl === undefined)
                layout.openUrlInNewTab?.(request.url)
            else if (layout.openOpenedFile)
                layout.openOpenedFile(request.fileUrl, request.refused)
            else
                SystemUtils.releaseOpenedFileUrl(request.fileUrl)
        }

        // The Tab set, back/forward histories and Download Records (private
        // ones are in no History) across layout unloads.
        readonly property QtObject sessionCache: QtObject {
            property var tabs: []
            property int currentIndex: 0
            property var downloads: null
        }
    }

    Component { id: bookmarksStoreComp; BrowserStores.BookmarksStore {} }
    Component { id: downloadsStoreComp; BrowserStores.DownloadsStore {} }
    Component { id: browserRootStoreComp; BrowserStores.BrowserRootStore {} }
    Component { id: browserWalletStoreComp; BrowserStores.BrowserWalletStore {} }
    Component { id: browserActivityStoreComp; BrowserStores.BrowserActivityStore {} }
    Component { id: browserPreferencesStoreComp; BrowserStores.BrowserPreferencesStore {} }
    Component { id: storeParentComp; QtObject {} }

    Component.onCompleted: {
        Qt.callLater(() => QmlCompiler.precompile(d.targetUrl))
        loadSection()
    }

    function loadSection() {
        if (!root.active)
            return

        if (!!root.item && root.source === d.targetUrl)
            return

        if (d.storeParent) {
            d.storeParent.destroy()
            d.storeParent = null
        }

        if (d.targetUrl === d.privacyWallUrl) {
            setSource(d.targetUrl, {
                          userUID:                    root.userUID,
                          sectionName:                root.sectionName,
                      })
            return
        }

        d.storeParent = storeParentComp.createObject(root)
        const browserWalletStore = browserWalletStoreComp.createObject(d.storeParent)
        const browserActivityStore = browserActivityStoreComp.createObject(d.storeParent, {
            browserWalletStore: browserWalletStore,
        })
        const bookmarksStore = bookmarksStoreComp.createObject(d.storeParent)
        const downloadsStore = downloadsStoreComp.createObject(d.storeParent)
        const browserRootStore = browserRootStoreComp.createObject(d.storeParent)
        const browserPreferencesStore = browserPreferencesStoreComp.createObject(d.storeParent)
        downloadsStore.preferencesStore = browserPreferencesStore
        if (d.sessionCache.downloads) {
            downloadsStore.restoreRecords(d.sessionCache.downloads)
            d.sessionCache.downloads = null
        } else {
            downloadsStore.restoreDownloadHistory()
        }

        setSource(d.targetUrl, {
            isMobile:                   SQUtils.Utils.isMobile,
            visible:                    false,
            userUID:                    root.userUID,
            sectionName:                root.sectionName,
            bookmarksStore:             bookmarksStore,
            downloadsStore:             downloadsStore,
            browserRootStore:           browserRootStore,
            browserPreferencesStore:    browserPreferencesStore,
            browserWalletStore:         browserWalletStore,
            browserActivityStore:       browserActivityStore,
            thirdpartyServicesEnabled:  Qt.binding(() => root.rootStore.thirdpartyServicesEnabled),
            dappsEnabled:               Qt.binding(() => root.featureFlagsStore.dappsEnabled),
            currencyStore:              Qt.binding(() => root.currencyStore),
            networksStore:              Qt.binding(() => root.networksStore),
            connectorController:        Qt.binding(() => WalletStores.RootStore.dappsConnectorController),
            isDebugEnabled:             Qt.binding(() => root.advancedStore.isDebugEnabled),
            addressRevealNeedsPassword: Qt.binding(() => root.addressRevealNeedsPassword),
            transactionStore:           Qt.binding(() => root.transactionStore),
            leftPanelWidthOverride:     Qt.binding(() => root.leftPanelWidthOverride),
            sessionCache:               d.sessionCache,
            "anchors.fill":             root,
        })
    }

    onActiveChanged: {
        if (root.active) {
            loadSection()
            return
        }
        // Otherwise reactivation rebuilds the layout from the old initial
        // properties, i.e. the stores destroyed below.
        root.source = ""
        if (d.storeParent) {
            d.storeParent.destroy()
            d.storeParent = null
        }
        root.uiReleased()
    }
    onLoaded: {
        item.visible = true
        const requests = d.pendingOpens
        d.pendingOpens = []
        requests.forEach(request => d.deliver(item, request))
    }

    Connections {
        target: root.rootStore
        function onThirdpartyServicesEnabledChanged() { root.loadSection() }
    }

    Connections {
        target: typeof browserSection !== "undefined" ? browserSection : null
        function onOpenUrl(url: string) { root.openUrlInNewTab(url) }
    }

    Connections {
        target: root.item
        ignoreUnknownSignals: true

        function onSendToRecipientRequested(address) {
            root.popupHandler.sendToRecipient(address)
        }
        function onOpenThirdpartyServicesInfoPopupRequested() {
            root.popupHandler.openThirdpartyServicesPopup()
        }
        function onOpenDiscussPageRequested() {
            Global.openLinkWithConfirmation(Constants.statusDiscussPageUrl,
                                            SQUtils.StringUtils.extractDomainFromLink(Constants.statusDiscussPageUrl))
        }
    }
}
