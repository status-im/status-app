import QtQuick

import utils

// Routes Chat to Status bot: an existing conversation opens, otherwise a contact request.
QtObject {
    id: root

    function introMessage(freshProfile) {
        return freshProfile
            ? qsTr("Send a contact request to the Status Team peer-to-peer bot over the decentralised network for welcome messages and how-to tips, and to share feedback or issues. See our Privacy Policy for more details about interacting with the bot. Disconnect anytime")
            : qsTr("Send a contact request to the Status Team peer-to-peer bot over the decentralised network for Status updates and how-to tips, and to share feedback or issues. See our Privacy Policy for more details about interacting with the bot. Disconnect anytime")
    }

    function go(publicKey, conversationAvailable, freshProfile, joinPrivateChat) {
        if (!publicKey) {
            console.warn("Unable to resolve the Status support bot chat key")
            return
        }
        if (conversationAvailable) {
            joinPrivateChat(publicKey)
            return
        }
        Global.openContactRequestPopupWithDefaultMessage(publicKey, null, introMessage(freshProfile), false)
    }
}
