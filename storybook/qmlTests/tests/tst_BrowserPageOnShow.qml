import QtQuick
import QtTest

import AppLayouts.Browser.adapters
import AppLayouts.Browser.provider.qml
import AppLayouts.Browser.webview

/// The dApp of a Tab is the page on show, whatever address the Tab goes to.
Item {
    id: root

    width: 400
    height: 400

    readonly property string dapp: "https://dapp.example"
    readonly property string other: "https://other.example"
    readonly property string account: "0xabc"

    Component {
        id: controllerComponent

        QtObject {
            signal connected(string payload)
            signal disconnected(string payload)
            signal connectorCallRPCResult(int requestId, string payload)
            signal chainIdSwitched(string payload)
            signal accountChanged(string payload)
            signal connectRequested(string requestId, string payload)
            signal sendTransaction(string requestId, string payload)
            signal sign(string requestId, string payload)

            property var calls: []

            function connectorCallRPC(requestId, json) { calls.push(JSON.parse(json)) }
        }
    }

    Component {
        id: contextComponent

        BrowserWebViewContext {
            thirdpartyServicesEnabled: true
            isDebugEnabled: false
            isMobile: true
            hasPopups: false
            browserSettings: QtObject { property bool devToolsEnabled: false }
            dappsEnabled: true
            hostStackLayout: root
            webViewAdapterPath: Qt.resolvedUrl("helpers/FakeWebViewAdapter.qml")
            tabsModel: QtObject {
                readonly property int count: 0
                property int currentIndex: -1
            }
            defaultProfileParams: ProfileParams {
                userId: "user-1"
                userAgent: ""
                scripts: []
                offTheRecord: false
            }
            otrProfileParams: ProfileParams {
                userId: "user-1"
                userAgent: ""
                scripts: []
                offTheRecord: true
            }
            bookmarksStore: null
            downloadsStore: null
            determineRealURLFn: url => url
            downloadRequestHandler: () => {}
            linkLongPressHandler: () => {}
            sslErrorHandler: () => {}
            jsDialogHandler: () => {}
            findTextFinishedHandler: () => {}
            savedSessionContext: null
        }
    }

    SignalSpy {
        id: answers
        signalName: "requestCompletedEvent"
    }

    SignalSpy {
        id: connects
        signalName: "connectEvent"
    }

    ProfileParams {
        id: previewParams
        userId: "user-1"
        userAgent: ""
        scripts: []
        offTheRecord: true
        localPreview: true
    }

    TestCase {
        name: "BrowserPageOnShow"

        property var controller: null
        property var context: null
        property var tab: null
        property var provider: null

        function init() {
            controller = createTemporaryObject(controllerComponent, root)
            controller.calls = []
            context = createTemporaryObject(contextComponent, root, { connectorController: controller })
            tab = context.webViewAdapterComponent.createObject(root, { profileParams: context.defaultProfileParams })
            provider = tab.bridge.eip1193ProviderAdapter
            answers.target = provider
            answers.clear()
            connects.target = provider
            open(dapp + "/")
        }

        function cleanup() {
            tab.destroy()
        }

        function open(url) {
            tab.loadUrl(url)
            tab.adapterItem.commitPage()
        }

        function siteOf(method, requestId) {
            provider.request({ method, requestId })
            return controller.calls[controller.calls.length - 1].url
        }

        function connect(url) {
            controller.connected(JSON.stringify({ url, clientId: tab.bridge.clientId,
                                                  sharedAccount: account, chainId: 1 }))
        }

        function test_requestIsOfThePageOnShow() {
            compare(siteOf("eth_accounts", 1), dapp)

            tab.loadUrl(other + "/")
            compare(tab.url.toString(), other + "/")
            compare(siteOf("eth_accounts", 2), dapp)

            tab.adapterItem.commitPage()
            compare(siteOf("eth_accounts", 3), other)
        }

        function test_requestAsksWhichPageIsOnShow() {
            tab.adapterItem.shownUrl = other + "/"
            compare(siteOf("eth_accounts", 1), other)

            tab.adapterItem.shownUrl = ""
            compare(siteOf("eth_accounts", 2), "")
        }

        function test_eventsAreForThePageOnShow() {
            tab.loadUrl(other + "/")
            connect(other)
            verify(!provider.connected)

            connect(dapp)
            verify(provider.connected)
            compare(provider.selectedAddress, account)
        }

        function test_siteStartsWithAStateOfItsOwn() {
            connect(dapp)
            compare(provider.accounts.length, 1)

            open(dapp + "/swap")
            compare(provider.accounts.length, 1)

            open(other + "/")
            compare(provider.accounts.length, 0)
            compare(provider.selectedAddress, "")
            verify(!provider.connected)
        }

        function test_requestKeepsTheChainOfTheSite() {
            controller.chainIdSwitched(JSON.stringify({ url: dapp, chainId: "0xa" }))
            compare(provider.chainId, "0xa")

            siteOf("eth_accounts", 1)
            tab.adapterItem.commitPage()
            compare(provider.chainId, "0xa")
        }

        function test_everySiteHearsItsFirstConnect() {
            connect(dapp)
            open(other + "/")
            connects.clear()
            connect(other)
            compare(connects.count, 1)
        }

        function test_fileOnShowIsNoSite() {
            const file = context.webViewAdapterComponent.createObject(root, { profileParams: previewParams })
            file.loadUrl(dapp + "/")
            file.adapterItem.commitPage()
            compare(file.bridge.dappOrigin, "")
            file.destroy()
        }

        function test_answerIsForTheSiteThatAsked() {
            siteOf("personal_sign", 1)
            open(dapp + "/swap")
            controller.connectorCallRPCResult(1, "{}")
            compare(answers.count, 1)

            siteOf("personal_sign", 2)
            verify(tab.bridge.connectorManager.hasPendingRequests)
            open(other + "/")
            verify(!tab.bridge.connectorManager.hasPendingRequests)
            controller.connectorCallRPCResult(2, "{}")
            compare(answers.count, 1)
        }
    }
}
