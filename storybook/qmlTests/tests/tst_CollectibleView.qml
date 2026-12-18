import QtQuick
import QtTest

import AppLayouts.Wallet.views.collectibles

Item {
    id: root

    width: 600
    height: 400

    readonly property string communityId: "0x02aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"

    Component {
        id: viewComponent

        CollectibleView {
            width: 200
            height: 300
            title: "Collectible"
            communityId: root.communityId
        }
    }

    SignalSpy {
        id: switchSpy

        signalName: "switchToCommunityRequested"
    }

    TestCase {
        name: "CollectibleView"
        when: windowShown

        function cleanup() {
            switchSpy.target = null
            switchSpy.clear()
        }

        function test_communityTagOpensOnlyKnownCommunities_data() {
            return [
                { tag: "known", name: "Kitties", opens: 1 },
                { tag: "noName", name: "", opens: 0 },
                { tag: "nameIsTheId", name: root.communityId, opens: 0 }
            ]
        }

        function test_communityTagOpensOnlyKnownCommunities(data) {
            const view = createTemporaryObject(viewComponent, root, { communityName: data.name })
            switchSpy.target = view
            const label = findChild(view, "communityTagLabel")
            verify(!!label)
            waitForRendering(label)
            mouseClick(label)
            compare(switchSpy.count, data.opens)
        }
    }
}
