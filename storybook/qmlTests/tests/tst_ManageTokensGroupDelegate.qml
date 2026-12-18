import QtQuick
import QtTest

import AppLayouts.Wallet.controls

Item {
    id: root

    width: 600
    height: 400

    readonly property string communityId: "0x02aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"

    QtObject {
        id: controllerStub

        readonly property ListModel collectionGroupsModel: ListModel {}
        readonly property ListModel communityTokenGroupsModel: ListModel {}
    }

    ListModel {
        id: groupsModel
    }

    ListView {
        id: groupsView

        anchors.fill: parent
        model: groupsModel
        delegate: ManageTokensGroupDelegate {
            width: ListView.view.width
            controller: controllerStub
            dragParent: root
        }
    }

    TestCase {
        name: "ManageTokensGroupDelegate"
        when: windowShown

        function cleanup() {
            groupsModel.clear()
        }

        function test_title_data() {
            return [
                { tag: "known", name: "Kitties", title: "Kitties" },
                { tag: "noName", name: "", title: "Unknown community" },
                { tag: "nameIsTheId", name: root.communityId, title: "Unknown community" }
            ]
        }

        function test_title(data) {
            groupsModel.append({ communityId: root.communityId, communityName: data.name, communityImage: "",
                                 collectionUid: "", collectionName: "", imageUrl: "",
                                 enabledNetworkBalance: 1, backgroundColor: "transparent" })
            groupsView.forceLayout()
            const delegate = groupsView.itemAtIndex(0)
            verify(!!delegate)
            compare(delegate.title, data.title)
        }
    }
}
