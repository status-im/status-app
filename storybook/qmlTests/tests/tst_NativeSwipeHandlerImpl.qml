import QtQuick
import QtTest

import StatusQ.Controls

Item {
    id: root
    width: 400
    height: 400

    Component {
        id: componentUnderTest
        NativeSwipeHandlerImpl {
            anchors.fill: parent
        }
    }

    SignalSpy {
        id: startedSpy
        signalName: "swipeStarted"
    }

    SignalSpy {
        id: endedSpy
        signalName: "swipeEnded"
    }

    TestCase {
        name: "NativeSwipeHandlerImpl"
        when: windowShown

        property NativeSwipeHandlerImpl controlUnderTest: null

        function init() {
            controlUnderTest = createTemporaryObject(componentUnderTest, root)
            startedSpy.target = controlUnderTest
            endedSpy.target = controlUnderTest
            startedSpy.clear()
            endedSpy.clear()
        }

        function test_tap_is_not_a_swipe() {
            mouseClick(controlUnderTest, 100, 100)
            compare(startedSpy.count, 0)
            compare(endedSpy.count, 0)
        }

        function test_tap_with_slight_movement_is_not_a_swipe() {
            const jitter = Application.styleHints.startDragDistance - 1
            mousePress(controlUnderTest, 100, 100)
            mouseMove(controlUnderTest, 100 + jitter, 100)
            mouseRelease(controlUnderTest, 100 + jitter, 100)
            compare(startedSpy.count, 0)
            compare(endedSpy.count, 0)
        }

        function test_drag_starts_and_ends_once() {
            mousePress(controlUnderTest, 100, 100)
            for (let y = 110; y <= 150; y += 10)
                mouseMove(controlUnderTest, 100, y)
            mouseMove(controlUnderTest, 160, 150)
            mouseRelease(controlUnderTest, 160, 150)

            compare(startedSpy.count, 1)
            compare(endedSpy.count, 1)
            compare(endedSpy.signalArguments[0][0], 60)
            compare(endedSpy.signalArguments[0][2], false)
        }
    }
}
