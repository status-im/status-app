import QtQuick
import QtTest

import shared.status

Item {
    id: root
    width: 500
    height: 300

    Component {
        id: inputComponent
        StatusChatInput {
            anchors.fill: parent
            usersModel: ListModel {}
        }
    }

    Component {
        id: paymentRequestComponent
        ListModel {
            ListElement { receiver: "0xabc"; amount: "1"; tokenKey: "1-0x0"; symbol: "ETH"; logoUri: "" }
        }
    }

    SignalSpy {
        id: sendSpy
        signalName: "sendMessageRequested"
    }

    TestCase {
        name: "StatusChatInputSendEnabled"
        when: windowShown

        function init() { sendSpy.clear() }

        function test_sendEnabledFalseDisablesSendButton() {
            const input = createTemporaryObject(inputComponent, root, { sendEnabled: false })
            sendSpy.target = input
            waitForRendering(input)
            input.setText("hello")
            const sendButton = findChild(input, "statusChatInputSendButton")
            verify(sendButton)
            verify(!sendButton.enabled)
            input.tryFinalizeMessage()
            compare(sendSpy.count, 0)

            input.sendEnabled = true
            tryVerify(() => sendButton.enabled)
            input.tryFinalizeMessage()
            compare(sendSpy.count, 1)
        }

        function test_newThreadNeedsNameOrText_data() {
            return [
                { tag: "payment request only", text: "", threadName: "", placeholder: "", enabled: false },
                { tag: "whitespace text", text: "   ", threadName: "", placeholder: "", enabled: false },
                { tag: "typed thread name", text: "", threadName: "payday", placeholder: "", enabled: true },
                { tag: "name placeholder", text: "", threadName: "", placeholder: "parent", enabled: true },
                { tag: "message text", text: "hello", threadName: "", placeholder: "", enabled: true },
                { tag: "images only", text: "", threadName: "", placeholder: "", images: ["file:///a.png"], enabled: false },
                { tag: "name not required", text: "", threadName: "", placeholder: "", required: false, enabled: true },
            ]
        }

        function test_newThreadNeedsNameOrText(data) {
            const input = createTemporaryObject(inputComponent, root, {
                threadsEnabled: true,
                newThreadNamePlaceholder: data.placeholder,
                requireThreadNameOrText: data.required ?? true,
                fileUrlsAndSources: data.images ?? [],
                paymentRequestModel: paymentRequestComponent.createObject(root)
            })
            sendSpy.target = input
            waitForRendering(input)
            input.startNewThread = true
            if (data.text)
                input.setText(data.text)
            const threadNameInput = findChild(input, "threadNameInput")
            tryVerify(() => !!threadNameInput.item)
            threadNameInput.item.text = data.threadName

            const sendButton = findChild(input, "statusChatInputSendButton")
            tryCompare(sendButton, "enabled", data.enabled)
            input.tryFinalizeMessage()
            compare(sendSpy.count, data.enabled ? 1 : 0)
        }
    }
}
