import QtQuick
import QtTest

import StatusQ.Controls
import StatusQ.Core.Utils

Item {
    id: root
    width: 600
    height: 200

    Component {
        id: componentUnderTest
        StatusChatInfoButton {
            x: 20
            y: 20
            width: 120
        }
    }

    TestCase {
        name: "StatusChatInfoButton"
        when: windowShown

        function tooltipOf(label) {
            return label.children.find(child => child.hasOwnProperty("textProvider"))
        }

        function test_truncatedTextTooltipShowsTheFullText_data() {
            return [
                { tag: "title with markup characters", label: "statusChatInfoButtonNameText",
                  title: "R&D <team> a<b & c 🎉", subTitle: "", shown: "R&D <team> a<b & c 🎉" },
                { tag: "title with an entity", label: "statusChatInfoButtonNameText",
                  title: "x &amp; y but a much longer name", subTitle: "", shown: "x &amp; y but a much longer name" },
                { tag: "html subtitle", label: "statusChatInfoButtonSubTitleText",
                  title: "Group", subTitle: "use &lt;b&gt; for a long bold description", shown: "use <b> for a long bold description" }
            ]
        }

        function test_truncatedTextTooltipShowsTheFullText(data) {
            const control = createTemporaryObject(componentUnderTest, root,
                                                  { title: data.title, subTitle: data.subTitle })
            verify(!!control)
            waitForRendering(control)

            const label = findChild(control, data.label)
            verify(!!label)
            tryVerify(() => label.truncated)

            const tooltip = tooltipOf(label)
            verify(!!tooltip)
            mouseMove(label, 5, label.height / 2)
            tryVerify(() => tooltip.text !== "", 2000)

            // The tooltip renders its text as rich text.
            compare(StringUtils.plainText(tooltip.text), data.shown)
            mouseMove(root, 0, 0)
        }
    }
}
