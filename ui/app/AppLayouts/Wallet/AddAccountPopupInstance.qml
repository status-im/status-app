import shared.popups.addaccount
import shared.popups.addaccount.stores

// Loaded by URL (see WalletLayout), so AddAccountPopup is not part of the wallet's type closure
AddAccountPopup {
    id: root

    required property var addAccountModule

    property bool addressRevealNeedsPassword: false

    store: AddAccountStore {
        addAccountModule: root.addAccountModule
        addressRevealNeedsPassword: root.addressRevealNeedsPassword
    }
}
