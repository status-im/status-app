import QtQuick
import QtTest

import shared.stores
import shared.views.profile
import utils

Item {
    id: root
    width: 600
    height: 400

    ListModel {
        id: accounts
        ListElement {
            address: "0xcdc2ea3b6ba8fed3a3402f8db8b2fab53e7b7421"; name: "Main"; colorId: "primary"; emoji: ""
            walletType: "generated"; migratedToColdWallet: false; canReceiveFromMyAccounts: false
        }
    }

    Component {
        id: viewComponent
        ProfileShowcaseAccountsView {
            anchors.fill: parent
            mainDisplayName: "Me"
            sendToAccountEnabled: false
            accountsModel: accounts
            networksStore: NetworksStore {}
        }
    }

    SignalSpy {
        id: passwordSpy
        target: Global
        signalName: "passwordRequiredFor"
    }

    TestCase {
        name: "ProfileShowcaseAccountsView"
        when: windowShown

        function init() {
            passwordSpy.clear()
        }

        function delegateOf(view) {
            const delegate = findChild(view, "showcaseAccountDelegate")
            verify(!!delegate)
            return delegate
        }

        // A hidden address offers the explorers only behind the password
        function test_explorers_data() {
            return [ { tag: "regular", reveal: false }, { tag: "needs password", reveal: true } ]
        }
        function test_explorers(data) {
            const view = createTemporaryObject(viewComponent, root, { addressRevealNeedsPassword: data.reveal })
            const menu = delegateOf(view).createMenu()
            compare(findChild(menu, "showcaseAccountExplorers").enabled, !data.reveal)
            compare(findChild(menu, "showcaseAccountExplorerGateAction").enabled, data.reveal)
            menu.destroy()
        }

        function test_explorerGateAsksForPasswordThenReopens() {
            const view = createTemporaryObject(viewComponent, root, { addressRevealNeedsPassword: true })
            const delegate = delegateOf(view)
            const menu = delegate.createMenu()
            menu.popup()
            tryCompare(menu, "opened", true)
            findChild(menu, "showcaseAccountExplorerGateAction").trigger()
            compare(passwordSpy.count, 1)
            menu.close()
            tryVerify(() => !findChild(delegate, "showcaseAccountMenu"))

            view.addressRevealNeedsPassword = false
            passwordSpy.signalArguments[0][0]()
            const reopened = findChild(delegate, "showcaseAccountMenu")
            verify(!!reopened)
            tryCompare(reopened, "opened", true)
            verify(findChild(reopened, "showcaseAccountExplorers").enabled)
            reopened.close()
        }
    }
}
