import QtQuick
import QtTest

import mainui

Item {
    id: root

    // Never shown: the test emits its render signals
    Window {
        id: fakeWindow

        function renderFrame() {
            afterSynchronizing()
            frameSwapped()
        }
    }

    Component {
        id: releaseComponent

        NativeSplashRelease {
            property var reasons: []

            destinationReady: false
            window: fakeWindow
            frameTimeout: 60000
            watchdogTimeout: 60000

            onReleased: reason => reasons.push(reason)
        }
    }

    TestCase {
        name: "NativeSplashRelease"

        function make(properties) {
            const release = createTemporaryObject(releaseComponent, root, properties ?? {})
            verify(!!release)
            return release
        }

        function test_defaultTimeouts() {
            const release = createTemporaryObject(releaseComponentWithDefaults, root)
            compare(release.frameTimeout, 250)
            compare(release.watchdogTimeout, 15000)
        }

        function test_keepsTheLogoUntilTheDestinationIsReady() {
            const release = make({ frameTimeout: 20 })

            fakeWindow.renderFrame()
            fakeWindow.renderFrame()
            wait(60)

            compare(release.reasons.length, 0)
            compare(release.pending, true)
        }

        function test_releasesOnTheFrameSynchronizedWithTheDestination() {
            const release = make()
            release.destinationReady = true

            fakeWindow.afterSynchronizing()
            wait(20)
            compare(release.reasons.length, 0)

            fakeWindow.frameSwapped()
            tryCompare(release, "pending", false)
            compare(release.reasons, ["frame"])
        }

        // The render thread keeps swapping the loading screen while the app loads
        function test_framesNotSynchronizedWithTheDestinationAreStale() {
            const release = make()
            release.destinationReady = true

            fakeWindow.frameSwapped()
            fakeWindow.frameSwapped()
            fakeWindow.frameSwapped()
            wait(20)
            compare(release.reasons.length, 0)
        }

        function test_aSynchronizationBeforeTheDestinationDoesNotCount() {
            const release = make()
            fakeWindow.afterSynchronizing()
            release.destinationReady = true

            fakeWindow.frameSwapped()
            wait(20)
            compare(release.reasons.length, 0)
        }

        function test_aSynchronizationOfAnAbandonedDestinationDoesNotCount() {
            const release = make()
            release.destinationReady = true
            fakeWindow.afterSynchronizing()
            release.destinationReady = false
            release.destinationReady = true

            fakeWindow.frameSwapped()
            wait(20)
            compare(release.reasons.length, 0)
        }

        // Its frame is told on a later turn of the event loop
        function test_aFrameOfAnAbandonedDestinationDoesNotCount() {
            const release = make()
            release.destinationReady = true
            fakeWindow.renderFrame()
            release.destinationReady = false
            release.destinationReady = true

            wait(20)
            compare(release.reasons.length, 0)
        }

        function test_releasesWithoutFrames() {
            const release = make({ frameTimeout: 20 })
            release.destinationReady = true

            tryCompare(release, "pending", false)
            compare(release.reasons, ["timer"])
        }

        // A slow first frame of the app is still the next thing on screen
        function test_theFrameTimeoutDoesNotBeatAFrameBeingRendered() {
            const release = make({ frameTimeout: 20 })
            release.destinationReady = true
            fakeWindow.afterSynchronizing()
            wait(200)
            compare(release.reasons.length, 0)

            fakeWindow.frameSwapped()
            tryCompare(release, "pending", false)
            compare(release.reasons, ["frame"])
        }

        // At a cold start the destination is ready long before the first frame can be rendered
        function test_theFrameTimeoutCountsFromTheRunningEventLoop() {
            const release = make({ frameTimeout: 500 })
            release.destinationReady = true
            const start = Date.now()
            while (Date.now() - start < 700) {}
            wait(0)

            compare(release.reasons.length, 0)
            tryCompare(release, "pending", false)
            compare(release.reasons, ["timer"])
        }

        // Loading the app blocks the event loop: the frames it held back get their chance first
        function test_aBlockedEventLoopDoesNotUseUpTheFrameTimeout() {
            const release = make({ frameTimeout: 500 })
            release.destinationReady = true
            wait(10)
            const start = Date.now()
            while (Date.now() - start < 700) {}
            wait(30)

            compare(release.reasons.length, 0)
            tryCompare(release, "pending", false)
            compare(release.reasons, ["timer"])
        }

        function test_watchdogReleasesWhenTheDestinationNeverComes() {
            const release = make({ watchdogTimeout: 20 })

            tryCompare(release, "pending", false)
            compare(release.reasons, ["watchdog"])
        }

        // The platform's own limit counts from there too, and must not come first
        function test_theWatchdogCountsFromWhenTheLogoAppeared() {
            const release = make({ watchdogTimeout: 60000, heldMs: 59980 })

            tryCompare(release, "pending", false)
            compare(release.reasons, ["watchdog"])
        }

        // QML timers fall behind the clock while the event loop is blocked; the platform's limit doesn't
        function test_theWatchdogKeepsToTheClock() {
            const release = make({ watchdogTimeout: 600 })
            wait(20)
            const start = Date.now()
            while (Date.now() - start < 700) {}

            tryCompare(release, "pending", false, 300)
            compare(release.reasons, ["watchdog"])
        }

        function test_aLogoHeldPastTheWatchdogGoesAtOnce() {
            const release = make({ watchdogTimeout: 1000, heldMs: 5000 })

            tryCompare(release, "pending", false, 500)
            compare(release.reasons, ["watchdog"])
        }

        function test_releasesOnce() {
            const release = make({ frameTimeout: 20, watchdogTimeout: 40 })
            release.destinationReady = true
            for (let i = 0; i < 5; i++)
                fakeWindow.renderFrame()
            wait(100)

            compare(release.reasons, ["frame"])
        }
    }

    Component {
        id: releaseComponentWithDefaults

        NativeSplashRelease {
            destinationReady: false
            window: fakeWindow
        }
    }
}
