import shared.popups.addaccount

// Loaded by URL (see WalletLayout), so AddAccountPopup is not part of the wallet's type closure
AddAccountPopup {
    id: root

    required property var addAccountModule

    property bool addressRevealNeedsPassword: false

    store.addAccountModule: root.addAccountModule
    store.addressRevealNeedsPassword: root.addressRevealNeedsPassword
}
