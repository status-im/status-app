import QtQuick
import QtTest

import AppLayouts.Communities.views

Item {
    id: root
    width: 1
    height: 1

    TestCase {
        name: "TokenHolderMessageName"
        when: windowShown

        function test_preferredNameWins() {
            compare(MemberMessageName.memberMessageDisplayName(
                        "alice.eth", "Holder", "Wobbly Otter"), "alice.eth")
        }

        function test_holderNameWhenPreferredEmpty_data() {
            return [
                { tag: "empty", preferred: "" },
                { tag: "missing", preferred: undefined }
            ]
        }

        function test_holderNameWhenPreferredEmpty(data) {
            compare(MemberMessageName.memberMessageDisplayName(
                        data.preferred, "chris.eth", "Wobbly Otter"), "chris.eth")
        }

        function test_aliasWhenBothNamesEmpty() {
            compare(MemberMessageName.memberMessageDisplayName(
                        "", "", "Wobbly Otter"), "Wobbly Otter")
        }
    }
}
