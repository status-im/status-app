import QtQuick
import QtTest

import StatusQ

Item {
    id: root

    width: 200
    height: 200

    Rectangle {
        id: content

        anchors.fill: parent
    }

    SyncedFrameNotifier {
        id: notifier

        window: root.Window.window
    }

    SignalSpy {
        id: shown

        target: notifier
        signalName: "frameShown"
    }

    SignalSpy {
        id: swapped

        target: root.Window.window
        signalName: "frameSwapped"
    }

    // Frames of the scene graph itself, unlike the stand-in thread of the C++ test
    TestCase {
        name: "SyncedFrameNotifier"
        when: windowShown

        function init() {
            notifier.armed = false
            wait(50)
            shown.clear()
            swapped.clear()
        }

        function test_tellsOfTheFrameRenderedAfterArming() {
            notifier.armed = true
            content.color = "red"

            tryVerify(() => shown.count > 0)
            compare(notifier.frameSynced, true)
        }

        function test_tellsNothingUnlessArmed() {
            content.color = "blue"

            tryVerify(() => swapped.count > 0)
            wait(50)
            compare(shown.count, 0)
            compare(notifier.frameSynced, false)
        }
    }
}
