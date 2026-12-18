import QtQuick
import QtTest

import StatusQ.Controls.private
import StatusQ.Core.Theme

Item {
    id: root
    width: 80
    height: 80

    Component {
        id: indicatorComponent

        StatusCheckIndicator {
            width: 24
            height: 24
            mirrored: false
            hovered: false
        }
    }

    TestCase {
        name: "StatusCheckIndicator"
        when: windowShown

        function makeIndicator(checkState, enabled) {
            const indicator = createTemporaryObject(indicatorComponent, root, {
                checkState: checkState,
                enabled: enabled
            })
            verify(!!indicator)
            return indicator
        }

        function test_uncheckedEnabledOutlineUsesContrastColor() {
            const indicator = makeIndicator(Qt.Unchecked, true)
            compare(indicator.border.color, Theme.palette.directColor7)
        }

        function test_disabledOutlineIsTransparent() {
            const indicator = makeIndicator(Qt.Unchecked, false)
            compare(indicator.border.color, Theme.palette.transparent)
        }
    }
}
