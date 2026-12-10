import QtQuick
import QtTest

import AppLayouts.Browser.adapters
import AppLayouts.Browser.webview

Item {
    id: root

    width: 400
    height: 400

    readonly property url fakeAdapterPath: Qt.resolvedUrl("helpers/FakeWebViewAdapter.qml")

    Component {
        id: hostStackComponent

        Item { width: 1; height: 1 }
    }

    Component {
        id: tabsModelComponent

        QtObject {
            property int currentIndex: -1
            property int count: 0

            function createEmptyTab(createAsStartPage, focusOnNewTab) {
                count += 1
                if (focusOnNewTab || createAsStartPage)
                    currentIndex = count - 1
            }
        }
    }

    Component {
        id: downloadsStoreComponent

        QtObject {
            readonly property bool hasNonTerminalDownloads: false

            function viewHasNonTerminalDownloads(view) { return false }
        }
    }

    Component {
        id: contextComponent

        BrowserWebViewContext {
            required property Item hostStack
            required property var tabsModelRef
            required property var downloadsStoreRef
            required property url adapterPath

            thirdpartyServicesEnabled: true
            isDebugEnabled: false
            isMobile: true
            hasPopups: false
            browserSettings: QtObject {}
            connectorController: null
            dappsEnabled: false
            hostStackLayout: hostStack
            tabsModel: tabsModelRef
            webViewAdapterPath: adapterPath
            defaultProfileParams: ProfileParams {
                userId: "user-1"
                userAgent: ""
                scripts: []
                offTheRecord: false
            }
            otrProfileParams: ProfileParams {
                userId: ""
                userAgent: ""
                scripts: []
                offTheRecord: true
            }
            bookmarksStore: null
            downloadsStore: downloadsStoreRef
            determineRealURLFn: function(url) { return url }
            downloadRequestHandler: function() {}
            linkLongPressHandler: function() {}
            sslErrorHandler: function() {}
            jsDialogHandler: function() {}
            findTextFinishedHandler: function() {}
            savedSessionContext: QtObject {
                function seedWebView() {}
            }
        }
    }

    TestCase {
        name: "BrowserClearData"
        when: windowShown

        function fakeCalls(lazyView) {
            const fake = lazyView?.adapterItem
            return {
                site: fake ? fake.clearSiteDataCalls : 0,
                browsing: fake ? fake.clearBrowsingDataCalls : 0,
                reload: fake ? fake.forceReloadCalls : 0,
            }
        }

        function compareFakeCalls(lazyView, site, browsing, reload) {
            const calls = fakeCalls(lazyView)
            compare(calls.site, site)
            compare(calls.browsing, browsing)
            compare(calls.reload, reload)
        }

        function openContext() {
            const hostStack = createTemporaryObject(hostStackComponent, root)
            const tabsModel = createTemporaryObject(tabsModelComponent, root)
            const context = createTemporaryObject(contextComponent, root, {
                hostStack: hostStack,
                tabsModelRef: tabsModel,
                downloadsStoreRef: createTemporaryObject(downloadsStoreComponent, root),
                adapterPath: root.fakeAdapterPath
            })
            return { context, tabsModel }
        }

        function test_clearDataReachesOnlyTheCurrentTab() {
            const opened = openContext()
            const context = opened.context
            const params = context.defaultProfileParams

            context.createEmptyTab(params, false, true, "https://first.example/")
            context.createEmptyTab(params, false, false, "https://second.example/")

            const first = context.getWebView(0)
            const second = context.getWebView(1)
            verify(!!first && !!second)
            verify(!!first.adapterItem)
            verify(!second.adapterItem)

            context.clearSiteDataCurrent()
            context.clearBrowsingDataCurrent()
            context.forceReloadCurrent()

            compareFakeCalls(first, 1, 1, 1)
            compareFakeCalls(second, 0, 0, 0)

            opened.tabsModel.currentIndex = 1
            context.clearSiteDataCurrent()
            compareFakeCalls(first, 1, 1, 1)
            compareFakeCalls(second, 1, 0, 0)
        }

        function test_clearDataLoadsTheCurrentTabWhenItWasNotLoadedYet() {
            const opened = openContext()
            const context = opened.context
            const params = context.defaultProfileParams

            context.createEmptyTab(params, false, true)

            const view = context.getWebView(0)
            verify(!!view)
            verify(!view.adapterItem)

            context.clearBrowsingDataCurrent()

            verify(!!view.adapterItem)
            compareFakeCalls(view, 0, 1, 0)
        }

        function test_clearDataDoesNothingWithoutACurrentTab() {
            const opened = openContext()
            const context = opened.context

            compare(opened.tabsModel.count, 0)
            compare(opened.tabsModel.currentIndex, -1)
            compare(context.hostStackLayout.children.length, 0)
            verify(!context.currentWebView)

            context.clearSiteDataCurrent()
            context.clearBrowsingDataCurrent()
            context.forceReloadCurrent()
        }
    }
}