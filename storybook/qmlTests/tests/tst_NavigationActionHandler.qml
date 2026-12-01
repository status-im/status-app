import QtQuick
import QtTest

import StatusQ.Core.Utils as SQUtils

import mainui.Handlers

Item {
    id: root

    Component {
        id: handlerComponent

        NavigationActionHandler {
            walletEnabled: true
            swapEnabled: true
            buyEnabled: true
        }
    }

    readonly property var signalNames: ["profileRequested", "sendRequested", "swapRequested",
                                        "buyRequested", "receiveRequested", "unavailable"]

    Component {
        id: spyComponent

        SignalSpy {}
    }

    TestCase {
        name: "NavigationActionHandler"

        function createHandler(properties) {
            const handler = createTemporaryObject(handlerComponent, root, properties)
            const spies = {}
            root.signalNames.forEach(signalName => {
                spies[signalName] = createTemporaryObject(spyComponent, root,
                                                          { target: handler, signalName: signalName })
                verify(spies[signalName].valid)
            })
            return { handler, spies }
        }

        function verifyOnly(spies, expectedSignal) {
            root.signalNames.forEach(signalName => {
                compare(spies[signalName].count, signalName === expectedSignal ? 1 : 0, signalName)
            })
        }

        function test_actionOpensItsFeature_data() {
            return [
                {tag: "profile", expected: "profileRequested"},
                {tag: "send", expected: "sendRequested"},
                {tag: "swap", expected: "swapRequested"},
                {tag: "buy", expected: "buyRequested"},
                {tag: "receive", expected: "receiveRequested"},
                {tag: "unknown-action", expected: "unavailable"},
                {tag: "", expected: "unavailable"}
            ]
        }

        function test_actionOpensItsFeature(data) {
            const { handler, spies } = createHandler({})
            handler.open(data.tag)
            verifyOnly(spies, data.expected)
        }

        function test_disabledFeatureIsUnavailable_data() {
            return [
                {tag: "send without wallet", action: "send", properties: {walletEnabled: false}},
                {tag: "receive without wallet", action: "receive", properties: {walletEnabled: false}},
                {tag: "swap without wallet", action: "swap", properties: {walletEnabled: false}},
                {tag: "swap disabled", action: "swap", properties: {swapEnabled: false}},
                {tag: "buy without wallet", action: "buy", properties: {walletEnabled: false}},
                {tag: "buy disabled", action: "buy", properties: {buyEnabled: false}}
            ]
        }

        function test_disabledFeatureIsUnavailable(data) {
            const { handler, spies } = createHandler(data.properties)
            handler.open(data.action)
            verifyOnly(spies, "unavailable")
        }

        function test_actionsModelDescribesEveryAction() {
            const { handler } = createHandler({})
            for (const key of ["profile", "send", "swap", "buy", "receive"]) {
                const action = SQUtils.ModelUtils.getByKey(handler.actionsModel, "key", key)
                verify(!!action, key)
                verify(action.name.length > 0, key)
                verify(action.icon.length > 0, key)
                compare(action.parentPath, key === "profile" ? "" : "wallet", key)
                compare(action.available, true, key)
            }
        }

        function test_actionsModelFollowsTheFlags() {
            const { handler } = createHandler({})
            handler.swapEnabled = false
            tryVerify(() => !SQUtils.ModelUtils.getByKey(handler.actionsModel, "key", "swap", "available"))
            compare(handler.isAvailable("swap"), false)
            compare(handler.isAvailable("send"), true)
        }

        function test_profileNeedsNoWallet() {
            const { handler, spies } = createHandler({walletEnabled: false, swapEnabled: false, buyEnabled: false})
            handler.open("profile")
            verifyOnly(spies, "profileRequested")
        }
    }
}
