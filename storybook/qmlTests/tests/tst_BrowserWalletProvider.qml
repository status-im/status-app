import QtQuick
import QtTest

import StatusQ.Core.Utils as SQUtils

import AppLayouts.Browser.provider.qml

/// The scripts that put the Status wallet on a page, taken from BrowserConfig and run on
/// a stand-in for the page. The test runs its timers and says when the web channel answers.
Item {
    id: root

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

            function connectorCallRPC(requestId, json) {
                calls.push(JSON.parse(json))
            }

            function answer(index, result) {
                const id = calls[index].id
                connectorCallRPCResult(id, JSON.stringify({ jsonrpc: "2.0", id: id, result: result }))
            }
        }
    }

    Component {
        id: bridgeComponent

        ConnectorBridge {
            tabUrl: "https://dapp.example/"
            tabIncognito: false
        }
    }

    BrowserConfig {
        id: browserConfig
        userUID: "uid"
    }

    TestCase {
        name: "BrowserWalletProvider"

        property var controller: null
        property var bridge: null

        function init() {
            controller = createTemporaryObject(controllerComponent, root)
            controller.calls = []
            bridge = createTemporaryObject(bridgeComponent, root, { connectorController: controller })
        }

        function openPage({ isFrame = false, hasVariable = false, ethereum = undefined } = {}) {
            let timers = []
            let now = 0
            const scripts = browserConfig.scriptPaths
                .filter(script => /(ethereum_wrapper|eip6963_announcer|ethereum_injector)\.js$/.test(script.path))
                .filter(script => !isFrame || script.runOnSubFrames)
            compare(scripts.length, isFrame ? 2 : 3)

            class Target {
                constructor() { this.handlers = [] }
                addEventListener(type, handler) { this.handlers.push({ type, handler }) }
                dispatchEvent(event) {
                    this.handlers.filter(h => h.type === event.type).forEach(h => h.handler(event))
                }
            }
            class PageEvent {
                constructor(type, init) { Object.assign(this, { type }, init) }
            }

            const page = { window: new Target(), document: new Target(), channels: [] }
            page.window.top = isFrame ? {} : page.window
            page.document.readyState = "loading"
            if (hasVariable) // as `var ethereum` does
                Object.defineProperty(page.window, "ethereum", { value: undefined, writable: true })
            if (ethereum)
                page.window.ethereum = ethereum

            const globals = {
                window: page.window,
                document: page.document,
                EventTarget: Target,
                Event: PageEvent,
                CustomEvent: PageEvent,
                qt: {},
                QWebChannel: function(transport, onAnswer) {
                    page.channels.push(this)
                    this.transport = transport
                    transport.onmessage = onAnswer
                },
                setTimeout: (callback, delay, ...args) => timers.push({ due: now + delay, run: () => callback(...args) }),
                setInterval: () => 0,
                clearInterval: () => {}
            }
            const source = scripts.map(script => SQUtils.StringUtils.readTextFile(script.path)).join("\n")

            page.makeTransport = () => {
                page.transport = globals.qt.webChannelTransport = {}
                page.window.dispatchEvent({ type: "qtWebChannelReady" })
            }
            page.runScripts = () => new Function(...Object.keys(globals), source)(...Object.values(globals))
            page.passTime = ms => {
                now += ms
                const due = timers.filter(timer => timer.due <= now)
                timers = timers.filter(timer => timer.due > now)
                due.forEach(timer => timer.run())
            }
            page.answerWebChannel = () => page.transport.onmessage(
                { objects: { ethereumProvider: bridge.eip1193ProviderAdapter } })
            page.makeTransport()
            page.runScripts()
            return page
        }

        function outcomeOf(promise) {
            const outcome = { settled: false }
            promise.then(value => Object.assign(outcome, { settled: true, value }),
                         error => Object.assign(outcome, { settled: true, error }))
            return outcome
        }

        function test_walletIsThereBeforeTheScriptsOfThePage() {
            const page = openPage()
            const wallet = page.window.ethereum
            verify(wallet.isStatus)

            // As the SDK of a dApp does with a provider of its own. An exception would stop it.
            new Function("window", "'use strict'; window.ethereum = { isMetaMask: true }")(page.window)

            verify(page.window.ethereum === wallet)
        }

        function test_pageWithAVariableOfThisNameGetsTheWallet() {
            const page = openPage({ hasVariable: true })
            verify(page.window.ethereum.isStatus)
        }

        function test_requestsWaitForTheWebChannel() {
            const page = openPage()
            const call = { method: "eth_accounts" }
            const accounts = outcomeOf(page.window.ethereum.request(call))
            call.method = "eth_chainId"
            const chainId = outcomeOf(page.window.ethereum.request(call))
            wait(50)
            compare(controller.calls.length, 0)

            page.answerWebChannel()
            tryVerify(() => controller.calls.length === 2)
            compare(controller.calls.map(call => call.method).join(), "eth_accounts,eth_chainId")

            controller.answer(1, "0x1")
            controller.answer(0, ["0xabc"])
            tryVerify(() => accounts.settled && chainId.settled)
            compare(accounts.value[0], "0xabc")
            compare(chainId.value, "0x1")
        }

        function test_requestsFailWhenTheWebChannelStaysSilent() {
            const page = openPage()
            const early = outcomeOf(page.window.ethereum.request({ method: "eth_accounts" }))

            page.passTime(29000)
            wait(50)
            verify(!early.settled)

            page.passTime(1000)
            tryVerify(() => early.settled)
            compare(early.error.code, 4900)

            const later = outcomeOf(page.window.ethereum.request({ method: "eth_accounts" }))
            tryVerify(() => later.settled)
            compare(later.error.code, 4900)
        }

        // beforeunload also comes before a download or a mailto link, and then the page stays.
        function test_walletGoesOnWhenThePageStays() {
            const page = openPage()
            page.answerWebChannel()
            const wallet = page.window.ethereum
            const chains = []
            wallet.on("chainChanged", chainId => chains.push(chainId))
            const signature = outcomeOf(wallet.request({ method: "personal_sign" }))

            page.window.dispatchEvent({ type: "beforeunload" })
            const accounts = outcomeOf(wallet.request({ method: "eth_accounts" }))
            tryVerify(() => controller.calls.length === 2)

            controller.answer(0, "0x5160")
            controller.answer(1, ["0xabc"])
            bridge.eip1193ProviderAdapter.chainChangedEvent("0xa")
            tryVerify(() => signature.settled && accounts.settled)
            compare(signature.value, "0x5160")
            compare(accounts.value[0], "0xabc")
            compare(chains.join(), "0xa")
        }

        function test_announcesTheStatusWalletAndNoOther() {
            const other = { isMetaMask: true }
            const page = openPage({ ethereum: other })
            const announced = []
            page.window.addEventListener("eip6963:announceProvider", event => announced.push(event.detail))

            page.document.dispatchEvent({ type: "DOMContentLoaded" })
            page.window.dispatchEvent({ type: "eip6963:requestProvider" })

            compare(announced.map(detail => detail.info.name).join(), "Status,Status")
            verify(announced.every(detail => detail.provider.isStatus))
            verify(page.window.ethereum === other)
        }

        // The app may never answer a frame: a wallet there would be a dead one.
        function test_frameGetsTheWalletWithTheWebChannel() {
            const page = openPage({ isFrame: true })
            verify(!page.window.ethereum)

            page.answerWebChannel()
            verify(page.window.ethereum.isStatus)
        }

        // A second web channel would take the answers that the first one waits for.
        function test_secondRunKeepsTheWalletAndItsWebChannel() {
            const page = openPage()
            const wallet = page.window.ethereum
            const chainId = outcomeOf(wallet.request({ method: "eth_chainId" }))

            page.makeTransport()
            verify(page.transport.onmessage, "the page hears the app before the scripts run again")
            page.runScripts()
            verify(page.window.ethereum === wallet)
            compare(page.channels.length, 1)
            verify(page.channels[0].transport === page.transport)

            const announced = []
            page.window.addEventListener("eip6963:announceProvider", event => announced.push(event.detail.provider))
            page.window.dispatchEvent({ type: "eip6963:requestProvider" })
            verify(announced.length > 0 && announced.every(provider => provider === wallet))

            page.answerWebChannel()
            tryVerify(() => controller.calls.length === 1)
            controller.answer(0, "0x1")
            tryVerify(() => chainId.settled)
            compare(chainId.value, "0x1")
        }
    }
}
