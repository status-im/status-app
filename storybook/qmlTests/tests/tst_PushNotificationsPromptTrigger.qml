import QtQuick
import QtTest

import mainui
import utils

Item {
    id: root

    Component {
        id: settingsComponent

        QtObject {
            property bool enablePushNotificationsFreshInstallSeen: false
            property string enablePushNotificationsLastShownVersion: ""
            property bool enablePushNotificationsDontAskAgain: false
        }
    }

    Component {
        id: triggerComponent

        PushNotificationsPromptTrigger {
            sessionReady: true
            freshProfile: true
            currentMinorVersion: "2.40"
            sectionType: Constants.appSection.wallet
            chatCount: 0
        }
    }

    SignalSpy {
        id: requests

        signalName: "promptRequested"
    }

    TestCase {
        name: "PushNotificationsPromptTrigger"

        function createSettings(properties = {}) {
            return createTemporaryObject(settingsComponent, root, properties)
        }

        function createTrigger(settings, properties = {}) {
            const trigger = createTemporaryObject(triggerComponent, root,
                                                  Object.assign({ settings }, properties))
            verify(trigger)
            requests.target = trigger
            requests.clear()
            wait(0) // Process the deferred evaluation.
            return trigger
        }

        function enterMessenger(trigger, chatCount) {
            trigger.chatCount = chatCount
            trigger.sectionType = Constants.appSection.chat
            wait(0)
        }

        function test_freshProfileIsNotAskedAtLogin() {
            createTrigger(createSettings())
            compare(requests.count, 0)
        }

        function test_existingProfileIsAskedAtLogin() {
            createTrigger(createSettings(), { freshProfile: false })
            compare(requests.count, 1)
        }

        function test_existingProfileIsAskedOnceSessionIsReady() {
            const trigger = createTrigger(createSettings(), { freshProfile: false, sessionReady: false })
            compare(requests.count, 0)

            trigger.sessionReady = true
            tryCompare(requests, "count", 1)
        }

        function test_freshProfileIsAskedOnMessengerWithChats() {
            const trigger = createTrigger(createSettings())
            enterMessenger(trigger, 0)
            compare(requests.count, 0)

            trigger.sectionType = Constants.appSection.wallet
            wait(0)
            enterMessenger(trigger, 1)
            compare(requests.count, 1)
        }

        function test_freshProfileIsAskedWhenFirstChatAppearsInMessenger() {
            const trigger = createTrigger(createSettings())
            enterMessenger(trigger, 0)
            compare(requests.count, 0)

            trigger.chatCount = 1
            wait(0)
            compare(requests.count, 1)
        }

        function test_communitySectionDoesNotCount() {
            const trigger = createTrigger(createSettings())
            trigger.chatCount = 3
            trigger.sectionType = Constants.appSection.community
            wait(0)
            compare(requests.count, 0)
        }

        function test_freshProfileIsAskedOnCommunityJoinRequest() {
            const trigger = createTrigger(createSettings())
            trigger.recordCommunityJoinRequest()
            compare(requests.count, 1)
        }

        function test_joinRequestIgnoredBeforeSessionReady() {
            const trigger = createTrigger(createSettings(), { sessionReady: false })
            trigger.recordCommunityJoinRequest()
            compare(requests.count, 0)
        }

        function test_requestsOncePerSession() {
            const trigger = createTrigger(createSettings())
            trigger.recordCommunityJoinRequest()
            enterMessenger(trigger, 2)
            trigger.recordCommunityJoinRequest()
            compare(requests.count, 1)
        }

        function test_restoredMessengerAsksAfterSessionReady() {
            const trigger = createTrigger(createSettings(), {
                sessionReady: false,
                sectionType: Constants.appSection.chat,
                chatCount: 2
            })
            compare(requests.count, 0)

            trigger.sessionReady = true
            tryCompare(requests, "count", 1)
        }

        function test_decided_data() {
            return [
                { tag: "fresh", freshProfile: true },
                { tag: "existing", freshProfile: false }
            ]
        }

        function test_decided(data) {
            const settings = createSettings({
                enablePushNotificationsFreshInstallSeen: true,
                enablePushNotificationsLastShownVersion: "2.40"
            })
            const trigger = createTrigger(settings, { freshProfile: data.freshProfile })
            compare(requests.count, 0)

            trigger.recordCommunityJoinRequest()
            enterMessenger(trigger, 2)
            compare(requests.count, 0)
        }

        function test_reAskAfterMinorUpgrade_data() {
            return [
                { tag: "fresh", freshProfile: true },
                { tag: "existing", freshProfile: false }
            ]
        }

        function test_reAskAfterMinorUpgrade(data) {
            const settings = createSettings({
                enablePushNotificationsFreshInstallSeen: true,
                enablePushNotificationsLastShownVersion: "2.39"
            })
            const trigger = createTrigger(settings, { freshProfile: data.freshProfile })
            compare(requests.count, 0)

            trigger.recordCommunityJoinRequest()
            compare(requests.count, 0)

            enterMessenger(trigger, 1)
            compare(requests.count, 1)
        }

        function test_competingPrompt_data() {
            return [
                { tag: "fresh, first ask pending", seen: false, lastShown: "", expected: 1 },
                { tag: "re-ask due", seen: true, lastShown: "2.39", expected: 1 },
                { tag: "decided this version", seen: true, lastShown: "2.40", expected: 0 }
            ]
        }

        function test_competingPrompt(data) {
            const settings = createSettings({
                enablePushNotificationsFreshInstallSeen: data.seen,
                enablePushNotificationsLastShownVersion: data.lastShown
            })
            const trigger = createTrigger(settings)
            trigger.recordCompetingPrompt()
            compare(requests.count, data.expected)
        }

        function test_competingPromptRequestsSynchronously() {
            const trigger = createTrigger(createSettings())
            const order = []
            trigger.promptRequested.connect(() => order.push("push"))
            trigger.recordCompetingPrompt()
            order.push("backup")
            compare(order, ["push", "backup"])
        }

        function test_competingPromptIgnoredBeforeSessionReady() {
            const trigger = createTrigger(createSettings(), { sessionReady: false })
            trigger.recordCompetingPrompt()
            compare(requests.count, 0)
        }

        function test_dontAskAgainBlocksReAsk() {
            const settings = createSettings({
                enablePushNotificationsFreshInstallSeen: true,
                enablePushNotificationsLastShownVersion: "2.39",
                enablePushNotificationsDontAskAgain: true
            })
            const trigger = createTrigger(settings)
            enterMessenger(trigger, 1)
            trigger.recordCompetingPrompt()
            compare(requests.count, 0)
        }

        function test_freshProfileChangeIsReevaluated() {
            const trigger = createTrigger(createSettings())
            compare(requests.count, 0)
            trigger.freshProfile = false
            tryCompare(requests, "count", 1)
        }

        function test_unknownVersionDoesNotReAsk() {
            const settings = createSettings({
                enablePushNotificationsFreshInstallSeen: true,
                enablePushNotificationsLastShownVersion: "2.39"
            })
            const trigger = createTrigger(settings, { currentMinorVersion: "" })
            enterMessenger(trigger, 1)
            compare(requests.count, 0)
        }
    }
}
