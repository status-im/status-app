import QtQuick
import QtTest

import mainui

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
            chatViewOpen: false
            notificationsEnabled: false
            permissionGranted: false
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

        function openChatView(trigger) {
            trigger.chatViewOpen = true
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

        function test_freshProfileIsAskedWhenChatViewOpens() {
            const trigger = createTrigger(createSettings())
            compare(requests.count, 0)

            openChatView(trigger)
            compare(requests.count, 1)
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
            openChatView(trigger)
            trigger.recordCommunityJoinRequest()
            compare(requests.count, 1)
        }

        function test_restoredChatViewAsksAfterSessionReady() {
            const trigger = createTrigger(createSettings(), {
                sessionReady: false,
                chatViewOpen: true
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
            openChatView(trigger)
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

            openChatView(trigger)
            compare(requests.count, 1)
        }

        function test_competingPrompt_data() {
            return [
                { tag: "fresh, first ask pending", seen: false, lastShown: "", chatViewOpen: true, expected: 1 },
                { tag: "re-ask due", seen: true, lastShown: "2.39", chatViewOpen: true, expected: 1 },
                { tag: "decided this version", seen: true, lastShown: "2.40", chatViewOpen: true, expected: 0 },
                { tag: "fresh, chat view closed", seen: false, lastShown: "", chatViewOpen: false, expected: 0 },
                { tag: "re-ask due, chat view closed", seen: true, lastShown: "2.39", chatViewOpen: false, expected: 0 }
            ]
        }

        function test_competingPrompt(data) {
            const settings = createSettings({
                enablePushNotificationsFreshInstallSeen: data.seen,
                enablePushNotificationsLastShownVersion: data.lastShown
            })
            const trigger = createTrigger(settings)
            trigger.chatViewOpen = data.chatViewOpen
            trigger.recordCompetingPrompt()
            compare(requests.count, data.expected)
        }

        function test_competingPromptRequestsSynchronously() {
            const trigger = createTrigger(createSettings())
            trigger.chatViewOpen = true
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
            openChatView(trigger)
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
            openChatView(trigger)
            compare(requests.count, 0)
        }

        function test_notDueIsNotRequested_data() {
            return [
                { tag: "first ask, notifications on and granted", seen: false, lastShown: "",
                  notificationsEnabled: true, permissionGranted: true, version: "2.40" },
                { tag: "re-ask, in-app notifications on", seen: true, lastShown: "2.39",
                  notificationsEnabled: true, permissionGranted: false, version: "2.40" },
                { tag: "re-ask, below 2.38", seen: true, lastShown: "2.36",
                  notificationsEnabled: false, permissionGranted: false, version: "2.37" }
            ]
        }

        function test_notDueIsNotRequested(data) {
            const settings = createSettings({
                enablePushNotificationsFreshInstallSeen: data.seen,
                enablePushNotificationsLastShownVersion: data.lastShown
            })
            const trigger = createTrigger(settings, {
                freshProfile: false,
                currentMinorVersion: data.version,
                notificationsEnabled: data.notificationsEnabled,
                permissionGranted: data.permissionGranted
            })
            trigger.freshProfile = true
            trigger.recordCommunityJoinRequest()
            openChatView(trigger)
            trigger.recordCompetingPrompt()
            compare(requests.count, 0)
        }

        function test_becomingDueIsReevaluated() {
            const trigger = createTrigger(createSettings(), {
                freshProfile: false,
                notificationsEnabled: true,
                permissionGranted: true
            })
            compare(requests.count, 0)

            trigger.permissionGranted = false
            tryCompare(requests, "count", 1)
        }
    }
}
