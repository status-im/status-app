import QtQuick

import StatusQ
import StatusQ.Core.Utils

// Tells when to let go of a held native launch logo: once the launch destination is rendered
QObject {
    id: root

    // The login/onboarding UI when the user has to act, else the app
    required property bool destinationReady
    required property Window window

    // No frame arrives while the app is inactive
    property int frameTimeout: 250
    // The loading screen underneath beats a logo that never goes
    property int watchdogTimeout: 15000
    // The logo was up for that long already: the watchdog counts from its start
    property int heldMs: 0

    readonly property bool pending: !d.released

    signal released(string reason)

    onDestinationReadyChanged: d.timeoutTicks = 0

    QtObject {
        id: d

        // A blocked event loop adds one tick however long it was blocked
        readonly property int timeoutTickCount: 5
        readonly property double createdAt: Date.now()

        property bool released: false
        property int timeoutTicks: 0

        function release(reason: string) : void {
            if (!root.pending)
                return
            d.released = true
            root.released(reason)
        }
    }

    // Render-thread animations keep swapping the previous screen while the app loads
    SyncedFrameNotifier {
        id: destinationFrame

        window: root.window
        armed: root.pending && root.destinationReady
        onFrameShown: d.release("frame")
    }

    // Not while the destination is being rendered: a slow first frame still comes
    Timer {
        interval: root.frameTimeout / d.timeoutTickCount
        repeat: true
        running: root.pending && root.destinationReady && !destinationFrame.frameSynced
        onTriggered: {
            if (++d.timeoutTicks >= d.timeoutTickCount)
                d.release("timer")
        }
    }

    // Against the clock: QML timers fall behind it while the app loads, the platform's limit doesn't
    Timer {
        interval: 100
        repeat: true
        running: root.pending
        onTriggered: {
            if (Date.now() - d.createdAt + root.heldMs >= root.watchdogTimeout)
                d.release("watchdog")
        }
    }
}
