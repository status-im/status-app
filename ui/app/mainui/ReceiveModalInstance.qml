import QtQuick

import StatusQ.Core.Utils as SQUtils

import AppLayouts.Wallet
import AppLayouts.Wallet.popups as WalletPopups
import AppLayouts.Wallet.stores as WalletStores

import shared.stores.send

import QtModelsToolkit

WalletPopups.ReceiveModal {
    id: root

    required property WalletStores.RootStore walletRootStore
    required property TransactionStore transactionStore

    // true when a single account or a saved address is shown, without the account switcher
    property bool fixedAccount
    property var fixedSelectedAccount
    property bool zeroOnboarded
    // A fixed address comes with its rule; the account list applies it per account
    property bool fixedRevealNeedsPassword

    ModelEntry {
        id: selectedReceiverAccount
        key: "address"
        sourceModel: root.transactionStore.accounts
        value: root.transactionStore.selectedReceiverAccountAddress
    }

    accounts: root.fixedAccount ? null : root.walletRootStore.accounts

    selectedAccount: {
        if (root.fixedAccount)
            return root.fixedSelectedAccount
        return selectedReceiverAccount.item ?? SQUtils.ModelUtils.get(root.transactionStore.accounts, 0)
    }

    revealNeedsPassword: root.fixedAccount ? root.zeroOnboarded && root.fixedRevealNeedsPassword
                                           : WalletUtils.revealNeedsPassword(root.selectedAccount, root.zeroOnboarded)

    onAddressShown: address => root.walletRootStore.addressWasShown(address)

    onUpdateSelectedAddress: address => {
        if (!root.fixedAccount)
            root.transactionStore.setReceiverAccount(address)
    }
}
