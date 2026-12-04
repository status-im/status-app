import QtQuick
import QtTest

import StatusQ

import AppLayouts.stores as AppStores
import AppLayouts.Profile.stores as ProfileStores
import shared.stores
import mainui

Item {
    id: root

    width: 800
    height: 600

    // Read by SessionRoot as the context properties Nim sets
    property bool skipOnboardingContextProperty: true
    property string resumedBootLoginRecordContextProperty: root.record
    readonly property QtObject localAppSettings: QtObject {
        property string selectedProfileKeyUid: "uid_1"
    }

    readonly property string record: JSON.stringify({ version: 1, keyUid: "uid_1", versionCode: 2 })

    property bool fromOtherVersion: true
    property int credentialReadStatus: SecureStorage.StatusSuccess
    property string storedCredential: "dek:" + "a".repeat(64)
    property int reloginCalls: 0
    property int holdIntakeCalls: 0
    property int appLoadSkipCalls: 0
    property bool unrequestedRelogin: false

    // Like the JNI one: true once per process, then false
    property bool loginInterruptedPending: true
    property int consumeCalls: 0

    function consumeLoginInterrupted() {
        root.consumeCalls++
        const value = root.loginInterruptedPending
        root.loginInterruptedPending = false
        return value
    }

    Component {
        id: sessionComponent

        SessionRoot {
            anchors.fill: parent

            featureFlagsStore: AppStores.FeatureFlagsStore {
                resumeAfterRestartEnabled: true
            }
            languageStore: ProfileStores.LanguageStore {}
            utilsStore: UtilsStore {}
            secureStorage: SecureStorage {
                id: storage

                function isBootLoginRecordFromOtherVersion() {
                    return root.fromOtherVersion
                }
                function hasCredential(keyUid) {
                    return SecureStorage.StatusSuccess
                }
                function getCredential(keyUid) {
                    return { status: root.credentialReadStatus, credential: root.storedCredential }
                }
                function setBootLoginRecord(record) {
                    root.fromOtherVersion = false
                    return SecureStorage.StatusSuccess
                }
            }
            bootLoginRecordGuard: BootLoginRecordGuard {
                secureStorage: storage
                resumeAfterRestartEnabled: true
            }
            systemTrayIconAvailable: false
            portraitLayout: false
            startupOnboardingFlowUrl: Qt.resolvedUrl("helpers/FakeStartupOnboardingFlow.qml")
            appMainUrl: Qt.resolvedUrl("helpers/FakeAppMain.qml")
            selectedProfileKeyUid: root.localAppSettings.selectedProfileKeyUid
            allowsAutoLogin: (keyUid) => true
            unrequestedRelogin: root.unrequestedRelogin
            consumeLoginInterrupted: () => root.consumeLoginInterrupted()

            onReloginRequested: root.reloginCalls++
            onIntakeHoldRequested: root.holdIntakeCalls++
            onAppLoadSkipRequested: root.appLoadSkipCalls++
        }
    }

    Component {
        id: emptyModelComponent
        ListModel {}
    }

    TestCase {
        name: "SessionRoot"
        when: windowShown

        function init() {
            root.skipOnboardingContextProperty = true
            root.fromOtherVersion = true
            root.reloginCalls = 0
            root.holdIntakeCalls = 0
            root.appLoadSkipCalls = 0
            root.credentialReadStatus = SecureStorage.StatusSuccess
            root.storedCredential = "dek:" + "a".repeat(64)
            root.localAppSettings.selectedProfileKeyUid = "uid_1"
            root.unrequestedRelogin = false
            root.loginInterruptedPending = true
            root.consumeCalls = 0
        }

        // A boot login still in progress adopted by the login screen
        function createInProgressAdopt() {
            root.skipOnboardingContextProperty = false
            const session = createTemporaryObject(sessionComponent, root)
            const flow = findChild(session, "fakeStartupOnboardingFlow")
            verify(!!flow)
            return { session, flow }
        }

        // Logged in at start: the adopt runs within engine.load, so the relogin follows
        // once it has finished, and the session never moves to the app
        function test_loggedInAtStartRecordFromOtherVersionRelogsInAfterTheAdopt() {
            const session = createTemporaryObject(sessionComponent, root)
            compare(root.holdIntakeCalls, 1)
            compare(root.appLoadSkipCalls, 1)
            compare(root.reloginCalls, 0)
            compare(session.appMainRequested, false)

            tryCompare(root, "reloginCalls", 1)
            compare(session.appMainRequested, false)
        }

        function test_loggedInAtStartRecordFromThisVersionMovesToTheApp() {
            root.fromOtherVersion = false
            const session = createTemporaryObject(sessionComponent, root)
            compare(session.appMainRequested, true)
            compare(root.holdIntakeCalls, 0)
            compare(root.appLoadSkipCalls, 0)
            compare(root.reloginCalls, 0)
        }

        // The next session's silent login would not log in: the relogin would sign the user out
        function test_loggedInAtStartNoReloginWhenTheSilentLoginCannotRun_data() {
            return [
                { tag: "unreadable credential", readStatus: SecureStorage.StatusGenericError,
                  credential: "", selected: "uid_1" },
                { tag: "non-DEK credential", readStatus: SecureStorage.StatusSuccess,
                  credential: "password", selected: "uid_1" },
                { tag: "other selected profile", readStatus: SecureStorage.StatusSuccess,
                  credential: "dek:" + "a".repeat(64), selected: "uid_2" }
            ]
        }

        function test_loggedInAtStartNoReloginWhenTheSilentLoginCannotRun(data) {
            root.credentialReadStatus = data.readStatus
            root.storedCredential = data.credential
            root.localAppSettings.selectedProfileKeyUid = data.selected

            ignoreWarning(/no relogin: the silent login can't log in this profile/)
            const session = createTemporaryObject(sessionComponent, root)
            compare(session.appMainRequested, true)
            compare(root.holdIntakeCalls, 0)
            compare(root.appLoadSkipCalls, 0)
            compare(root.reloginCalls, 0)
        }

        // The onboarding flow moves to the app itself (appShellReady, a callLater queued
        // after the adopt's)
        function test_inProgressAdoptRecordFromOtherVersionKeepsTheSessionFromTheApp() {
            const { session, flow } = createInProgressAdopt()

            flow.bootLoginRecordKeepCurrentRequested(root.record)
            compare(root.holdIntakeCalls, 1)
            compare(root.appLoadSkipCalls, 1)
            Qt.callLater(() => flow.requestMoveToAppMain())

            tryCompare(root, "reloginCalls", 1)
            compare(session.appMainRequested, false)
        }

        // The move to the app arriving before the adopt has finished must not load it
        // either: the relogin decides
        function test_inProgressAdoptMoveToTheAppBeforeTheAdoptFinishedWaitsForIt() {
            const { session, flow } = createInProgressAdopt()

            flow.bootLoginRecordKeepCurrentRequested(root.record)
            flow.requestMoveToAppMain()
            compare(session.appMainRequested, false)

            tryCompare(root, "reloginCalls", 1)
            compare(session.appMainRequested, false)
            flow.requestMoveToAppMain()
            compare(session.appMainRequested, false)
        }

        // The login screen's silent login logs in only a profile it lists: an unlisted one
        // would land on the login screen, signed out
        function test_inProgressAdoptNoReloginWhenTheProfileIsNotListed() {
            const { session, flow } = createInProgressAdopt()
            flow.loginAccountsModel = createTemporaryObject(emptyModelComponent, root)

            ignoreWarning(/no relogin: the silent login can't log in this profile/)
            flow.bootLoginRecordKeepCurrentRequested(root.record)
            compare(root.holdIntakeCalls, 0)
            compare(root.appLoadSkipCalls, 0)
            flow.requestMoveToAppMain()
            compare(session.appMainRequested, true)
            compare(root.reloginCalls, 0)
        }

        // The zero-onboarded profile is never listed: the silent login opens it without the list
        function test_inProgressAdoptOfTheZeroOnboardedProfileRelogsIn() {
            const { session, flow } = createInProgressAdopt()
            flow.loginAccountsModel = createTemporaryObject(emptyModelComponent, root)
            flow.zeroOnboardedKeyUid = "uid_1"

            flow.bootLoginRecordKeepCurrentRequested(root.record)
            compare(root.holdIntakeCalls, 1)
            compare(root.appLoadSkipCalls, 1)
            Qt.callLater(() => flow.requestMoveToAppMain())

            tryCompare(root, "reloginCalls", 1)
            compare(session.appMainRequested, false)
        }

        // Fixed at load: the window's flag is cleared once the login screen is shown,
        // before the silent login's result arrives
        function test_onboardingFlowKnowsItsSessionIsAnUnrequestedRelogin_data() {
            return [
                { tag: "unrequested relogin", unrequested: true },
                { tag: "any other session", unrequested: false }
            ]
        }

        function test_onboardingFlowKnowsItsSessionIsAnUnrequestedRelogin(data) {
            root.unrequestedRelogin = data.unrequested
            const { flow } = createInProgressAdopt()
            compare(flow.unrequestedRelogin, data.unrequested)
            // Before the storage, whose assignment may already start the silent login
            compare(flow.unrequestedReloginAtStorage, data.unrequested)

            root.unrequestedRelogin = !data.unrequested
            compare(flow.unrequestedRelogin, data.unrequested)
        }

        function test_inProgressAdoptRecordFromThisVersionMovesToTheAppWhenAsked() {
            root.fromOtherVersion = false
            const { session, flow } = createInProgressAdopt()

            flow.bootLoginRecordKeepCurrentRequested(root.record)
            compare(root.holdIntakeCalls, 0)
            compare(root.appLoadSkipCalls, 0)
            compare(session.appMainRequested, false)
            flow.requestMoveToAppMain()
            compare(session.appMainRequested, true)
            compare(root.reloginCalls, 0)
        }

        function test_theLoginInterruptedReasonIsConsumedAtCreationEvenOnAResumeStart() {
            root.fromOtherVersion = false
            const session = createTemporaryObject(sessionComponent, root)
            verify(!!session)
            compare(session.skipOnboarding, true)

            compare(root.consumeCalls, 1)
            compare(root.loginInterruptedPending, false)
        }

        function test_aReloginAfterAResumeStartDoesNotSeeTheReason() {
            root.fromOtherVersion = false
            // The resume start's session takes it; the relogin's session gets a fresh read.
            // The relogin session's value is what its login screen gets (see onLoaded)
            const resumed = createTemporaryObject(sessionComponent, root)
            compare(root.consumeCalls, 1)
            compare(root.loginInterruptedPending, false)
            resumed.destroy()

            root.skipOnboardingContextProperty = false
            const relogin = createTemporaryObject(sessionComponent, root)
            const flow = findChild(relogin, "fakeStartupOnboardingFlow")
            verify(!!flow)
            compare(flow.loginInterrupted, false)
            compare(root.consumeCalls, 2)
        }
    }
}
