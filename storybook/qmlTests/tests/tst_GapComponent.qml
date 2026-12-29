import QtQuick
import QtTest

import StatusQ.Core

import shared.controls.chat
import utils

Item {
    id: root
    width: 400
    height: 200

    Component {
        id: gapComponent
        GapComponent {
            width: root.width
            gapFrom: 1700000000
            gapTo: 1700086400
        }
    }

    TestCase {
        name: "GapComponent"
        when: windowShown

        function texts(item) {
            const found = []
            const visit = node => {
                if (node.text !== undefined && node.text !== "")
                    found.push(node.text)
                for (const child of node.children)
                    visit(child)
            }
            visit(item)
            return found
        }

        function clickable(item) {
            if (item instanceof MouseArea)
                return item
            for (const child of item.children) {
                const found = clickable(child)
                if (found)
                    return found
            }
            return null
        }

        function test_showsFetchMessagesAndTheGapDates() {
            const gap = createTemporaryObject(gapComponent, root)
            verify(!!gap)
            waitForRendering(gap)

            const labels = texts(gap)
            verify(labels.indexOf(qsTr("Fetch messages")) >= 0)
            const expectedDates = qsTr("Between %1 and %2")
                .arg(LocaleUtils.formatDate(gap.gapFrom * 1000))
                .arg(LocaleUtils.formatDate(gap.gapTo * 1000))
            verify(labels.indexOf(expectedDates) >= 0)
        }

        function test_clickAsksToFillTheGap() {
            const gap = createTemporaryObject(gapComponent, root)
            const spy = createTemporaryQmlObject("import QtTest; SignalSpy {}", root)
            spy.target = gap
            spy.signalName = "clicked"

            const area = clickable(gap)
            verify(!!area)
            mouseClick(area)
            compare(spy.count, 1)
        }
    }
}
