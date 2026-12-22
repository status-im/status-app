import QtQuick
import QtTest

import AppLayouts.Profile.popups
import AppLayouts.stores as AppLayoutStores
import StatusQ.Controls
import Storybook.Testing
import shared.popups

Item {
    id: root
    width: 800
    height: 600

    Component {
        id: profileDialog
        SendContactRequestModal {
            publicKey: "recipient"
            compressedPublicKey: publicKey
            emojiHash: []
            contactDetails: ({
                displayName: "Recipient", localNickname: "", name: "", alias: "",
                colorId: 0, largeImage: "", usesDefaultName: false, isContact: false,
                onlineStatus: 0, trustStatus: 0, isBlocked: false
            })
        }
    }

    Component {
        id: chatKeyDialog
        SendContactRequestToChatKeyModal {}
    }

    AppLayoutStores.ContactsStore {
        id: store
        property string myCompressedPublicKey: ""
        property var contactsModel: null
        property string lookupId

        function resolveENS(value, uuid) { lookupId = uuid }

        signal contactInfoRequestFinished(string publicKey, bool ok)
        signal resolvedENS(string resolvedPubKey, string resolvedAddress, string uuid)
        signal requestSent(string publicKey, string message)

        function sendContactRequest(publicKey, message) {
            requestSent(publicKey, message)
        }
    }

    Component {
        id: countedInput
        StatusInput {
            width: 300
            charLimit: 280
            input.multiline: true
        }
    }

    InputMethodTester { id: ime }

    TestCase {
        name: "ContactRequestInput"
        when: windowShown

        SignalSpy { id: acceptedSpy; signalName: "accepted" }
        SignalSpy { id: sentSpy; signalName: "requestSent" }

        function test_sendWhileComposing_data() {
            return [
                {tag: "profile", component: profileDialog, fromProfile: true,
                 editName: "ProfileSendContactRequestModal_sayWhoYouAreInput",
                 sendName: "ProfileSendContactRequestModal_sendContactRequestButton"},
                {tag: "chatKey", component: chatKeyDialog, fromProfile: false,
                 editName: "SendContactRequestModal_SayWhoYouAre_Input",
                 sendName: "SendContactRequestModal_Send_Button"}
            ]
        }

        function test_sendWhileComposing(data) {
            const dialog = createTemporaryObject(data.component, root, {contactsStore: store})
            verify(dialog)
            acceptedSpy.target = data.fromProfile ? dialog : null
            sentSpy.target = store
            acceptedSpy.clear()
            sentSpy.clear()
            dialog.open()
            tryCompare(dialog, "opened", true)

            if (!data.fromProfile) {
                const keyEdit = findChild(dialog.contentItem, "SendContactRequestModal_ChatKey_Input")
                keyEdit.forceActiveFocus()
                tryCompare(keyEdit, "activeFocus", true)
                store.lookupId = ""
                for (const letter of "recipient")
                    keyClick(letter)
                tryVerify(() => !!store.lookupId)
                // Someone else's answer on the same signal
                store.resolvedENS("stranger", "", "")
                store.resolvedENS("recipient", "", store.lookupId)

                let keyInput = keyEdit
                while (keyInput && keyInput.errorMessageCmp === undefined)
                    keyInput = keyInput.parent
                verify(!!keyInput)
                compare(keyInput.errorMessageCmp.visible, false)
            }

            const edit = findChild(dialog.contentItem, data.editName)
            const send = findChild(dialog.footer, data.sendName)
            verify(edit)
            verify(send)
            edit.forceActiveFocus()
            tryCompare(edit, "activeFocus", true)
            compare(send.enabled, false)

            const word = "café"
            ime.withComposition(edit, word, function () {
                compare(edit.text, "")
                compare(edit.preeditText, word)
                compare(send.enabled, true)
                mouseClick(send)
            })

            if (data.fromProfile) {
                compare(acceptedSpy.count, 1)
                compare(dialog.message, word)
            } else {
                compare(sentSpy.count, 1)
                compare(sentSpy.signalArguments[0][0], "recipient")
                compare(sentSpy.signalArguments[0][1], word)
            }
        }

        function test_utf8CounterDuringComposition() {
            const control = createTemporaryObject(countedInput, root)
            verify(control)
            const edit = control.input.edit
            const counter = findChild(control, "charLimitLabel")
            verify(counter)
            edit.forceActiveFocus()
            tryCompare(edit, "activeFocus", true)

            compare(counter.text, "0 / 280")
            ime.setPreedit(edit, "café")
            compare(counter.text, "5 / 280")
            ime.commit(edit, "café")
            compare(counter.text, "5 / 280")

            edit.selectAll()
            ime.setPreedit(edit, "界")
            compare(edit.preeditText, "界")
            compare(counter.text, "3 / 280")
            ime.commit(edit, "界")
            compare(edit.text, "界")
            compare(counter.text, "3 / 280")
        }
    }
}
