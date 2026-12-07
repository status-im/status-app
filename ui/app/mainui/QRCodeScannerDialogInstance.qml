import AppLayouts.stores as AppLayoutStores

import shared.popups

import utils

QRCodeScannerDialog {
    id: root

    required property AppLayoutStores.RootStore rootStore

    signal wcUriScanned(string uri)
    signal pairingCodeScanned(string code)

    property string pendingPairingCode

    onClosed: {
        if (!root.pendingPairingCode)
            return
        const code = root.pendingPairingCode
        root.pendingPairingCode = ""
        root.pairingCodeScanned(code)
    }

    onTagFound: (tagType, tag) => {
        if (tagType === QRCodeScannerDialog.TagType.Address) {
            Global.sendToRecipientRequested(tag)
        } else if (tagType === QRCodeScannerDialog.TagType.Link) {
            if (Utils.isStatusDeepLink(tag)) {
                root.rootStore.activateStatusDeepLink(tag)
                return
            }
            Global.requestOpenLink(tag)
        } else if (tagType === QRCodeScannerDialog.TagType.WCUri) {
            root.wcUriScanned(tag)
        } else if (tagType === QRCodeScannerDialog.TagType.PairingCode) {
            root.pendingPairingCode = tag
        }
    }
}
