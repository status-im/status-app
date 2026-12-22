import QtQuick
import QtTest

import shared.controls

Item {
    id: root
    width: 400
    height: 200

    Component {
        id: componentUnderTest
        Column {
            readonly property alias searchBox: searchBox
            readonly property alias other: other
            width: 300

            SearchBox {
                id: searchBox
                width: parent.width
            }
            TextInput {
                id: other
                width: parent.width
                height: 30
            }
        }
    }

    TestCase {
        name: "SearchBox"
        when: windowShown

        function test_clearButtonStaysWhileThereIsText() {
            const column = createTemporaryObject(componentUnderTest, root)
            verify(!!column)
            const searchBox = column.searchBox
            const clearButton = findChild(searchBox, "searchBoxClearButton")
            verify(!!clearButton)

            verify(!clearButton.visible, "no text, no clear button")

            searchBox.forceActiveFocus()
            keyClick(Qt.Key_A)
            tryVerify(() => clearButton.visible)

            column.other.forceActiveFocus()
            verify(!searchBox.activeFocus)
            tryVerify(() => clearButton.visible, 1000, "the clear button stays after the field loses focus")

            mouseClick(clearButton)
            compare(searchBox.text, "")
            verify(!clearButton.visible)
        }
    }
}
