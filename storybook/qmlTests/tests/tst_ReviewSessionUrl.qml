import QtQuick
import QtTest

import AppLayouts.Browser.adapters

import "helpers"

/// Saving the page a Tab shows keeps that page as the Tab's session url.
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
        name: "ReviewSessionUrl"
        when: windowShown

        function makeLoadedView() {
            const view = createTemporaryObject(lazyViewComponent, root)
            view.loadUrl("https://status.app/")
            const fake = view.adapterItem
            fake.title = "Status"
            fake.htmlPageLoaded = true
            return { view: view, fake: fake }
        }

        function test_savingTheOnlyPageKeepsItAsTheTabsUrl() {
            const { view, fake } = makeLoadedView()
            compare(String(view.sessionUrl), "https://status.app/")

            fake.downloadRequested({ url: "https://status.app/" }, "")

            compare(String(view.sessionUrl), "https://status.app/")
        }

        function test_savingTheSecondPageKeepsItAsTheTabsUrl() {
            const { view, fake } = makeLoadedView()
            fake.url = "https://status.app/b"
            compare(String(view.sessionUrl), "https://status.app/b")

            fake.downloadRequested({ url: "https://status.app/b" }, "")

            compare(String(view.sessionUrl), "https://status.app/b")
        }
    }
}
