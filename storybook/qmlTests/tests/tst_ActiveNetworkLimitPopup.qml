import QtQuick
import QtTest

import AppLayouts.Profile.popups.networkSettings
import utils

Item {
    id: root
    width: 600
    height: 400

    Component {
        id: popupComponent
        ActiveNetworkLimitPopup {
            width: 521
        }
    }

    TestCase {
        name: "ActiveNetworkLimitPopup"
        when: windowShown

        function test_showsTheNetworkLimitCopy() {
            const popup = createTemporaryObject(popupComponent, root)
            verify(!!popup)
            popup.open()
            tryCompare(popup, "opened", true)

            compare(popup.title, qsTr("Network limit reached"))
            compare(popup.contentItem.text,
                    qsTr("A maximum of %1 networks can be enabled simultaneously. Disable one of the networks to enable this one.")
                    .arg(Constants.maxActiveNetworks))
            compare(popup.okButtonText, qsTr("Close"))
        }
    }
}
