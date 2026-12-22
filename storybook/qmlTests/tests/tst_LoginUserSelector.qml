import QtQuick
import QtTest

import StatusQ.Core.Theme

import AppLayouts.Onboarding.controls

Item {
    id: root

    width: 400
    height: 400

    Component {
        id: modelComponent

        ListModel {}
    }

    Component {
        id: componentUnderTest

        LoginUserSelector {
            width: 400
            currentKeycardLocked: false
            isKeycardEnabled: true
        }
    }

    TestCase {
        name: "LoginUserSelector"
        when: windowShown

        function test_avatar_data() {
            return [
                { tag: "ENS name", username: "alice.stateofus.eth", usesDefaultName: false, image: "", icon: "" },
                { tag: "display name", username: "Alice", usesDefaultName: false, image: "", icon: "" },
                { tag: "generated name", username: "Wobbly Calm Otter", usesDefaultName: true, image: "", icon: "contact" },
                { tag: "picture", username: "Wobbly Calm Otter", usesDefaultName: true,
                  image: Assets.png("chat/chat@2x").toString(), icon: Assets.png("chat/chat@2x").toString() }
            ]
        }

        function test_avatar(data) {
            const model = createTemporaryObject(modelComponent, root)
            model.append({ keyUid: "uid", username: data.username, usesDefaultName: data.usesDefaultName,
                           thumbnailImage: data.image, colorId: 1, order: 0, keycardCreatedAccount: false })
            const selector = createTemporaryObject(componentUnderTest, root, { model })
            verify(!!selector)
            selector.setSelection("uid")

            const avatar = findChild(selector, "loginUserAvatar")
            verify(!!avatar)
            compare(avatar.name, data.username)
            compare(avatar.item.asset.name, data.icon)
        }
    }
}
