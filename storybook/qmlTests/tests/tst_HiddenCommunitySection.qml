import QtQuick
import QtTest

import utils

import "helpers"

// Visited sections stay loaded but hidden when the user switches away, so the
// member data a community view holds must be let go while it is hidden and
// taken back when it shows again.
Item {
    id: root

    width: 1000
    height: 700

    CommunityChatSectionHarness {
        id: harness
        anchors.fill: parent
    }

    TestCase {
        name: "HiddenCommunitySection"
        when: windowShown

        readonly property var mock: harness.mock

        function init() {
            mock.joined = true
            mock.memberRole = Constants.memberRole.owner
            mock.amIBanned = false
            mock.requestToJoinState = Constants.RequestToJoinState.None
            mock.membersCount = 20
            mock.categoriesCount = 1
            mock.channelsPerCategory = 2
            mock.messagesPerChannel = 5
            mock.install()
            harness.communitiesStore.rosterHolds = ({})
        }

        function cleanup() {
            harness.visible = true
            harness.loader.active = false
            mock.uninstall()
        }

        function loadSection() {
            harness.loader.active = true
            const loader = harness.loader.item
            verify(!!loader)
            tryVerify(() => loader.status === Loader.Ready, 120000)
            tryVerify(() => {
                const view = harness.findChildByTypePrefix(loader, "ChatView")
                return !!view && !!view.centerPanel?.item
            }, 60000, "the community chat column must finish loading")
            return loader
        }

        function rosterHolds() {
            return harness.communitiesStore.rosterHolds[mock.communityId] ?? 0
        }

        function test_hiddenMembersPanelAndComposerInUseReleaseTheRoster() {
            const loader = loadSection()
            const view = harness.findChildByTypePrefix(loader, "ChatView")
            verify(!!view)
            view.showUsersList = true
            const column = view.centerPanel.item
            tryCompare(column, "chatInputFocused", true)
            tryVerify(() => rosterHolds() === 1, 20000,
                      "the members panel must hold the roster, the empty focused composer not")

            harness.findChildByTypePrefix(column, "StatusChatInput").textInput.insert(0, "@")
            tryVerify(() => rosterHolds() === 2, 5000,
                      "the members panel and composer in use must each hold the roster")

            harness.visible = false
            compare(rosterHolds(), 0, "a hidden section must release both roster holds")

            harness.visible = true
            tryVerify(() => rosterHolds() === 2, 20000,
                      "showing the section again must restore both roster holds")
        }

        function test_hiddenUserFocusedInputReleasesTheRoster() {
            const loader = loadSection()
            const view = harness.findChildByTypePrefix(loader, "ChatView")
            verify(!!view)
            view.showUsersList = false
            const column = view.centerPanel.item
            verify(!!column)
            let input = null
            tryVerify(() => {
                input = harness.findChildByTypePrefix(column, "StatusChatInput")
                return !!input
            }, 5000, "the message input must be ready")
            // the section focuses the composer on entry; leave it, then focus it as the user
            root.forceActiveFocus()
            tryVerify(() => rosterHolds() === 0, 5000)
            input.textInput.forceActiveFocus()
            tryVerify(() => rosterHolds() === 1, 5000,
                      "the input the user focused must hold the roster")

            harness.visible = false
            compare(rosterHolds(), 0, "a hidden section must release the roster")
        }

        function test_hiddenSettingsAreNotShown() {
            const loader = loadSection()
            const layout = harness.findChildByTypePrefix(loader, "ChatLayout")
            verify(!!layout)
            const settings = harness.findChildByTypePrefix(layout, "CommunitySettingsLoader")
            verify(!!settings)

            layout.currentIndex = 1
            verify(settings.settingsShown)

            harness.visible = false
            verify(!settings.settingsShown,
                   "settings of a hidden section must not count as shown")

            harness.visible = true
            verify(settings.settingsShown)
        }
    }
}
