import QtQuick
import QtTest

import AppLayouts.Wallet.controls
import shared.controls

Item {
    id: root

    width: 600
    height: 400

    readonly property string communityId: "0x02aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"

    Component {
        id: tagComponent

        ManageTokensCommunityTag {}
    }

    Component {
        id: rowComponent

        TokenDelegate {
            width: root.width

            name: "Community asset"
            icon: "https://example.invalid/asset.png"
            balance: "1 CA"
            communityId: root.communityId
        }
    }

    SignalSpy {
        id: clickedSpy

        signalName: "communityClicked"
    }

    TestCase {
        name: "ManageTokensCommunityTag"
        when: windowShown

        function cleanup() {
            clickedSpy.target = null
            clickedSpy.clear()
        }

        function test_label_data() {
            return [
                { tag: "known", id: root.communityId, name: "Kitties", label: "Kitties" },
                { tag: "noName", id: root.communityId, name: "", label: "Unknown community" },
                { tag: "nameIsTheId", id: root.communityId, name: root.communityId, label: "Unknown community" },
                { tag: "notACommunity", id: "", name: "5", label: "5" },
                { tag: "iconOnly", id: "", name: "", label: "" }
            ]
        }

        function test_label(data) {
            const tag = createTemporaryObject(tagComponent, root, { communityId: data.id, communityName: data.name })
            verify(!!tag)
            const label = findChild(tag, "communityTagLabel")
            verify(!!label)
            compare(label.text, data.label)
            compare(label.visible, !!data.label)
        }

        function test_onlyKnownCommunityOpens_data() {
            return [
                { tag: "known", name: "Kitties", clicks: 1 },
                { tag: "unknown", name: "", clicks: 0 },
                { tag: "nameIsTheId", name: root.communityId, clicks: 0 }
            ]
        }

        function test_onlyKnownCommunityOpens(data) {
            const row = createTemporaryObject(rowComponent, root, { communityName: data.name })
            verify(!!row)
            clickedSpy.target = row
            const label = findChild(row, "communityTagLabel")
            verify(!!label)
            waitForRendering(row)
            mouseClick(label)
            compare(clickedSpy.count, data.clicks)
        }
    }
}
