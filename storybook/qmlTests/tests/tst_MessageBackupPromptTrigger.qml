import QtQuick
import QtTest

import mainui

Item {
    id: root

    property int destroyedQueues: 0

    Component {
        id: triggerComponent

        MessageBackupPromptTrigger {
            sessionReady: true
        }
    }

    Component {
        id: queueComponent

        DeferredActionQueue {
            Component.onDestruction: ++root.destroyedQueues
        }
    }

    SignalSpy {
        id: requests

        signalName: "promptRequested"
    }

    TestCase {
        name: "MessageBackupPromptTrigger"

        function createTrigger(properties = {}) {
            const trigger = createTemporaryObject(triggerComponent, root, properties)
            verify(trigger)
            requests.target = trigger
            requests.clear()
            return trigger
        }

        function test_readyProfileOnlyPromptsOnceChatBecomesVisible() {
            const trigger = createTrigger({ sessionReady: false, freshProfile: true })
            trigger.sessionReady = true
            wait(0)
            compare(requests.count, 0)

            trigger.messengerChatVisible = true
            tryCompare(requests, "count", 1)
        }

        function test_visibleChatRequiresFreshReadyProfile() {
            const trigger = createTrigger({
                sessionReady: false,
                freshProfile: true,
                messengerChatVisible: true
            })
            wait(0)
            compare(requests.count, 0)
            trigger.sessionReady = true
            tryCompare(requests, "count", 1)

            trigger.messengerChatVisible = false
            trigger.messengerChatVisible = true
            wait(0)
            compare(requests.count, 1)

            const existing = createTrigger({ messengerChatVisible: true })
            wait(0)
            compare(requests.count, 0)
            existing.freshProfile = true
            tryCompare(requests, "count", 1)
        }

        function test_restoredVisibleChatRequestsPrompt() {
            createTrigger({ freshProfile: true, messengerChatVisible: true })
            tryCompare(requests, "count", 1)
        }

        function test_joinRequestRequiresFreshReadyProfile() {
            const trigger = createTrigger()
            trigger.recordSuccessfulCommunityRequest()
            compare(requests.count, 0)
            trigger.freshProfile = true
            trigger.sessionReady = false
            trigger.recordSuccessfulCommunityRequest()
            compare(requests.count, 0)
            trigger.sessionReady = true
            trigger.recordSuccessfulCommunityRequest()
            compare(requests.count, 1)
        }

        function test_bothTriggersShareOneQueuedPrompt() {
            const trigger = createTrigger({ freshProfile: true })
            const queue = createTemporaryObject(queueComponent, trigger, { busy: true })
            let shown = 0
            trigger.promptRequested.connect(() => queue.schedule("backup", () => ++shown, true))

            trigger.recordSuccessfulCommunityRequest()
            trigger.messengerChatVisible = true
            tryCompare(requests, "count", 2)
            compare(queue.pendingCount, 1)
            compare(shown, 0)

            queue.busy = false
            tryVerify(() => shown === 1)
        }

        function test_signOutDropsPendingCommunityPrompt() {
            const trigger = createTrigger({ freshProfile: true })
            const queue = createTemporaryObject(queueComponent, trigger, { blocked: true })
            trigger.promptRequested.connect(() => queue.schedule("backup",
                                                                 () => fail("Prompt shown after sign-out"), true))
            trigger.recordSuccessfulCommunityRequest()
            compare(queue.pendingCount, 1)

            const destroyedBefore = root.destroyedQueues
            trigger.destroy()
            tryCompare(root, "destroyedQueues", destroyedBefore + 1)
            createTrigger({ freshProfile: true })
            wait(0)
            compare(requests.count, 0)
        }
    }
}
