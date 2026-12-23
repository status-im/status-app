import QtQuick
import QtTest

import StatusQ.Core.Utils as SQUtils

import AppLayouts.Wallet
import utils

TestCase {
    name: "WalletUtils"

    readonly property string address: "0x1cd2a8f3b4e5d6c7a8b9c0d1e2f3a4b5c6d712b5"

    function test_ownAddressToDisplay() {
        compare(WalletUtils.ownAddressToDisplay(address, false), address)
        compare(WalletUtils.ownAddressToDisplay(address, true), SQUtils.Utils.elideAndFormatWalletAddress(address))
    }

    function test_isOwnedAccount() {
        verify(WalletUtils.isOwnedAccount({ walletType: "" }))
        verify(WalletUtils.isOwnedAccount({ walletType: "seed" }))
        verify(WalletUtils.isOwnedAccount({ walletType: "key" }))
        verify(!WalletUtils.isOwnedAccount({ walletType: Constants.watchWalletType }))
        verify(!WalletUtils.isOwnedAccount(null))
    }

    // Only a wallet account row can be owned: saved addresses and other people's accounts are not
    function test_isOwnedAccountNeedsAWalletAccount() {
        verify(!WalletUtils.isOwnedAccount({ address: "0x1", name: "Saved", ens: "" }))
        verify(!WalletUtils.isOwnedAccount({ address: "0x1", name: "Contact's account", colorId: "primary" }))
        verify(!WalletUtils.revealNeedsPassword({ address: "0x1", name: "Saved" }, true))
    }

    // Only addresses of the profile password's key pairs are hidden until a password is set
    function test_revealNeedsPassword_data() {
        return [
            { tag: "profile account", account: { walletType: "" }, needs: true, expected: true },
            { tag: "imported key pair", account: { walletType: "seed" }, needs: true, expected: true },
            { tag: "watch-only", account: { walletType: Constants.watchWalletType }, needs: true, expected: false },
            { tag: "cold wallet", account: { walletType: "", migratedToColdWallet: true }, needs: true, expected: false },
            { tag: "password set", account: { walletType: "" }, needs: false, expected: false },
            { tag: "no account", account: null, needs: true, expected: false },
        ]
    }
    function test_revealNeedsPassword(data) {
        compare(WalletUtils.revealNeedsPassword(data.account, data.needs), data.expected)
    }

    ListModel {
        id: tokenGroups
        ListElement { key: "eth-native"; symbol: "ETH"; decimals: 18 }
        ListElement { key: "1-0xcustom"; symbol: "CST"; decimals: 6 }
    }

    // Swap and bridge events name the token on its chain, not its group.
    function test_tokenForTransactionToast_data() {
        return [
            { tag: "group key", key: "eth-native", symbol: "ETH" },
            { tag: "ungrouped token key", key: "1-0xcustom", symbol: "CST" },
            { tag: "grouped token key", key: "1-0x0000000000000000000000000000000000000000", symbol: "ETH" },
            { tag: "unknown key", key: "1-0xunknown", symbol: undefined },
            { tag: "no key", key: "", symbol: undefined }
        ]
    }

    function test_tokenForTransactionToast(data) {
        const lookups = []
        const getTokenByKey = key => {
            lookups.push(key)
            return key === "1-0x0000000000000000000000000000000000000000"
                    ? { key: key, groupKey: "eth-native", symbol: "ETH", decimals: 18,
                        lookupState: Constants.TokenLookupState.Resolved }
                    : { key: "", symbol: "", decimals: 0, lookupState: Constants.TokenLookupState.Missing }
        }
        const token = WalletUtils.tokenForTransactionToast(tokenGroups, data.key, getTokenByKey)
        compare(token?.symbol, data.symbol)
        verify(!lookups.includes(""), "an empty key is not looked up")
        if (data.symbol)
            compare(token.decimals, data.symbol === "CST" ? 6 : 18)
    }

    function test_nonceTakenToastAsksToReviewThePendingTransaction() {
        const toast = WalletUtils.routeReviewToast(Constants.walletSection.nonceTaken)
        verify(!!toast)
        compare(toast.title, "Transaction not sent")
        compare(toast.subtitle, "An earlier transaction is still pending. Review this one again.")
    }

    function test_routeNeedsReviewToastKeepsTheFeeCopy() {
        const toast = WalletUtils.routeReviewToast(Constants.walletSection.routeNeedsReview)
        verify(!!toast)
        compare(toast.title, "Network fees changed")
        compare(toast.subtitle, "Nothing was sent. Review the transaction again.")
    }
}
