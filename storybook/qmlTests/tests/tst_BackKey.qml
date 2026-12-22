import QtQuick
import QtQuick.Controls
import QtTest

import StatusQ.Layout
import Storybook.Testing

// The iOS edge swipe is delivered as a Back key press.
Item {
    id: root

    width: 390
    height: 700

    BackKeySender {
        id: backKey
    }

    Component {
        id: layoutComponent

        StatusSectionLayoutPortrait {
            anchors.fill: parent
            leftPanel: Rectangle {}
            centerPanel: Rectangle {}
        }
    }

    Component {
        id: popupComponent

        Popup {
            parent: root
            width: 100
            height: 100
            modal: true
            focus: true
        }
    }

    SignalSpy {
        id: backSpy
        signalName: "backButtonClicked"
    }

    TestCase {
        name: "BackKey"
        when: windowShown

        property var layout: null

        function init() {
            layout = createTemporaryObject(layoutComponent, root)
            verify(!!layout)
            layout.jumpToIndex(1)
            backSpy.target = layout
            backSpy.clear()
        }

        function test_innerPageGoesBackInsideThePanel() {
            layout.backButtonName = "Wallet"

            backKey.send(root)

            compare(backSpy.count, 1)
            compare(layout.currentIndex, 1)
        }

        function test_pageWithoutBackActionGoesToThePreviousPanel() {
            backKey.send(root)

            compare(backSpy.count, 0)
            compare(layout.currentIndex, 0)
        }

        function test_focusedPopupClosesFirst() {
            layout.backButtonName = "Wallet"
            const popup = createTemporaryObject(popupComponent, root)
            popup.open()
            tryCompare(popup, "opened", true)

            backKey.send(root)

            tryCompare(popup, "visible", false)
            compare(backSpy.count, 0)
            compare(layout.currentIndex, 1)
        }
    }
}
