import QtQuick
import QtTest

import StatusQ.Core.Theme

import AppLayouts.Profile.helpers
import AppLayouts.Profile.popups
import AppLayouts.stores as AppLayoutStores
import shared.stores as SharedStores
import utils

Item {
    id: root

    width: 800
    height: 700

    ListModel {
        id: contacts

        function hasUser(pubKey) {
            for (let i = 0; i < count; ++i) {
                if (get(i).pubKey === pubKey)
                    return true
            }
            return false
        }

        Component.onCompleted: {
            append({ pubKey: "0xfriend", contactRequest: Constants.ContactRequestState.Mutual, isBlocked: false })
            append({ pubKey: "0xasked", contactRequest: Constants.ContactRequestState.Sent, isBlocked: false })
            append({ pubKey: "0xblocked", contactRequest: Constants.ContactRequestState.None, isBlocked: true })
            append({ pubKey: "0xstranger", contactRequest: Constants.ContactRequestState.None, isBlocked: false })
            append({ pubKey: "0xasking", contactRequest: Constants.ContactRequestState.Received, isBlocked: false })
        }
    }

    AppLayoutStores.ContactsStore {
        id: store

        property var contactsModel: contacts
        property var lookups: []
        property string lastLookupId

        signal resolvedENS(string resolvedPubKey, string resolvedAddress, string uuid)

        function resolveENS(value, uuid) {
            lastLookupId = uuid
            lookups.push(value)
            lookupsChanged()
        }
        function populateContactDetails(publicKey) {}
    }

    SharedStores.UtilsStore {
        id: utils

        function isCompressedPubKey(key) { return key.startsWith("zQ3") }
        function getDecompressedPk(key) { return key === "zQ3broken" ? "" : "0x" + key.substring(3) }
    }

    Component {
        id: dialogComponent

        ConnectOrFindUserDialog {
            contactsStore: store
            utilsStore: utils
            parseContactUrl: link => {
                root.parsedLinks.push(link)
                return root.linkData
            }
        }
    }

    // What the link parser was asked, and what it answers
    property var parsedLinks: []
    property var linkData: null

    SignalSpy { id: myQrSpy; signalName: "myQrCodeRequested" }
    SignalSpy { id: scanQrSpy; signalName: "scanQrRequested" }
    SignalSpy { id: sendSpy; signalName: "sendContactRequestRequested" }
    SignalSpy { id: reviewSpy; signalName: "reviewContactRequestRequested" }

    TestCase {
        name: "ConnectOrFindUserDialog"
        when: windowShown

        function init() {
            store.lookups = []
            store.lastLookupId = ""
            root.parsedLinks = []
            root.linkData = null
        }

        function cleanup() {
            for (const spy of [myQrSpy, scanQrSpy, sendSpy, reviewSpy]) {
                spy.target = null
                spy.clear()
            }
        }

        function openDialog() {
            const dialog = createTemporaryObject(dialogComponent, root)
            for (const spy of [myQrSpy, scanQrSpy, sendSpy, reviewSpy])
                spy.target = dialog
            dialog.open()
            tryCompare(dialog, "opened", true)
            return dialog
        }

        // Types the text and answers the lookup it starts
        function find(dialog, text, resolvedKey) {
            const before = store.lookups.length
            findChild(dialog, "findUserInput").text = text
            tryCompare(store.lookups, "length", before + 1)
            store.resolvedENS(resolvedKey, "", store.lastLookupId)
        }

        function test_content() {
            const dialog = openDialog()
            compare(dialog.title, "Connect or find user")
            compare(dialog.width, 360)
            compare(findChild(dialog, "connectTitle").text, "Connect")
            compare(findChild(dialog, "connectText").text,
                    "Scan another user's profile QR code or show them yours to start a contact request")
            compare(findChild(dialog, "myQrButton").text, "My QR")
            compare(findChild(dialog, "scanQrButton").text, "Scan QR")
            compare(findChild(dialog, "myQrButton").width, findChild(dialog, "scanQrButton").width)
            compare(findChild(dialog, "findTitle").text, "Find")
            compare(findChild(dialog, "findText").text, "Search users on Status")
            compare(findChild(dialog, "findUserInput").placeholderText, "Paste a chat key, ENS name or profile link")

            compare(dialog.searchResult, ContactLookup.Result.None)
            verify(!findChild(dialog, "sendContactRequestButton").visible)
            verify(!findChild(dialog, "resultText").visible)
        }

        function test_qrButtonsKeepTheDialogOpen() {
            const dialog = openDialog()
            mouseClick(findChild(dialog, "myQrButton"))
            compare(myQrSpy.count, 1)
            mouseClick(findChild(dialog, "scanQrButton"))
            compare(scanQrSpy.count, 1)
            compare(dialog.opened, true)
        }

        function test_looksUpOnceTheTextRests() {
            const dialog = openDialog()
            const input = findChild(dialog, "findUserInput")
            input.text = "ali"
            input.text = "alice"
            input.text = "alice.eth"
            compare(store.lookups.length, 0)
            tryCompare(store.lookups, "length", 1)
            compare(store.lookups[0], "alice.eth")
            wait(500)
            compare(store.lookups.length, 1)
            compare(dialog.searchResult, ContactLookup.Result.None)
        }

        function test_tooShortTextIsNotLookedUp() {
            const dialog = openDialog()
            findChild(dialog, "findUserInput").text = "ali"
            wait(600)
            compare(store.lookups.length, 0)
            compare(dialog.searchResult, ContactLookup.Result.None)
        }

        function test_messages_data() {
            return [
                { tag: "not found", resolved: "", result: ContactLookup.Result.NotFound, tone: "danger",
                  message: "No matching profile. Check your input" },
                { tag: "contact", resolved: "0xfriend", result: ContactLookup.Result.Contacts, tone: "success",
                  message: "You are already contacts" },
                { tag: "pending", resolved: "0xasked", result: ContactLookup.Result.Pending, tone: "",
                  message: "Contact request pending" },
                { tag: "own key", resolved: store.myPublicKey, result: ContactLookup.Result.OwnKey, tone: "danger",
                  message: "Cannot send a contact request to oneself" },
                { tag: "own key in capitals", resolved: store.myPublicKey.toUpperCase(),
                  result: ContactLookup.Result.OwnKey, tone: "danger",
                  message: "Cannot send a contact request to oneself" },
                { tag: "own compressed key", resolved: store.myCompressedPublicKey,
                  result: ContactLookup.Result.OwnKey, tone: "danger",
                  message: "Cannot send a contact request to oneself" },
                { tag: "blocked", resolved: "0xblocked", result: ContactLookup.Result.Blocked, tone: "danger",
                  message: "This user is blocked. Unblock to send a contact request." },
                { tag: "blocked, key in capitals", resolved: "0xBLOCKED", result: ContactLookup.Result.Blocked, tone: "danger",
                  message: "This user is blocked. Unblock to send a contact request." },
                { tag: "contact, key in capitals", resolved: "0XFRIEND", result: ContactLookup.Result.Contacts, tone: "success",
                  message: "You are already contacts" }
            ]
        }

        function test_messages(data) {
            const dialog = openDialog()
            find(dialog, "someone.eth", data.resolved)
            compare(dialog.searchResult, data.result)
            const message = findChild(dialog, "resultText")
            verify(message.visible)
            compare(message.text, data.message)

            const colors = { success: Theme.palette.successColor1, danger: Theme.palette.dangerColor1,
                             "": Theme.palette.secondaryText }
            compare(message.color, colors[data.tone])
            const border = findChild(dialog, "resultBorder")
            compare(border.visible, !!data.tone)
            if (data.tone)
                compare(border.border.color, colors[data.tone])
            verify(!findChild(dialog, "sendContactRequestButton").visible)
            compare(findChild(dialog, "time-icon").visible, data.result === ContactLookup.Result.Pending)
        }

        function test_keyThatCannotBeDecompressedIsNotFound() {
            const dialog = openDialog()
            find(dialog, "zQ3broken", "zQ3broken")
            compare(dialog.searchResult, ContactLookup.Result.NotFound)
            verify(!findChild(dialog, "sendContactRequestButton").visible)
        }

        function test_foundUserGetsAContactRequest_data() {
            return [
                { tag: "known, not a contact", resolved: "0xstranger", key: "0xstranger" },
                { tag: "unknown", resolved: "0xnobody", key: "0xnobody" },
                { tag: "compressed key", resolved: "zQ3nobody", key: "0xnobody" },
                { tag: "key in capitals", resolved: "0xNOBODY", key: "0xnobody" }
            ]
        }

        function test_foundUserGetsAContactRequest(data) {
            const dialog = openDialog()
            find(dialog, "someone.eth", data.resolved)
            compare(dialog.searchResult, ContactLookup.Result.Found)
            verify(!findChild(dialog, "resultText").visible)
            const border = findChild(dialog, "resultBorder")
            verify(border.visible)
            compare(border.border.color, Theme.palette.successColor1)

            const button = findChild(dialog, "sendContactRequestButton")
            verify(button.visible)
            compare(button.text, "Send contact request")
            mouseClick(button)
            compare(sendSpy.count, 1)
            compare(sendSpy.signalArguments[0][0], data.key)
            compare(dialog.opened, true)
        }

        function test_userWhoAskedFirstGetsTheirRequestReviewed() {
            const dialog = openDialog()
            find(dialog, "someone.eth", "0xasking")
            compare(dialog.searchResult, ContactLookup.Result.Received)
            verify(!findChild(dialog, "resultText").visible)
            verify(!findChild(dialog, "sendContactRequestButton").visible)
            const border = findChild(dialog, "resultBorder")
            verify(border.visible)
            compare(border.border.color, Theme.palette.successColor1)

            const button = findChild(dialog, "reviewContactRequestButton")
            verify(button.visible)
            compare(button.text, "Review contact request")
            mouseClick(button)
            compare(reviewSpy.count, 1)
            compare(reviewSpy.signalArguments[0][0], "0xasking")
            compare(sendSpy.count, 0)
            compare(dialog.opened, true)
        }

        function test_sentRequestTurnsPending() {
            const dialog = openDialog()
            find(dialog, "someone.eth", "0xstranger")
            compare(dialog.searchResult, ContactLookup.Result.Found)
            contacts.setProperty(3, "contactRequest", Constants.ContactRequestState.Sent)
            tryCompare(dialog, "searchResult", ContactLookup.Result.Pending)
            contacts.setProperty(3, "contactRequest", Constants.ContactRequestState.None)
        }

        function test_clearButtonEmptiesTheInput() {
            const dialog = openDialog()
            const clear = findChild(dialog, "clearButton")
            const paste = findChild(dialog, "pasteButton")
            verify(!clear.visible)
            verify(paste.visible)

            find(dialog, "someone.eth", "")
            compare(dialog.searchResult, ContactLookup.Result.NotFound)
            verify(clear.visible)
            verify(!paste.visible)

            mouseClick(clear)
            compare(findChild(dialog, "findUserInput").text, "")
            compare(dialog.searchResult, ContactLookup.Result.None)
            verify(paste.visible)
        }

        function test_pasteButtonFillsTheInputAndLooksUp() {
            const dialog = openDialog()
            findChild(dialog, "pasteButton").pasted("  bob.eth\n")
            compare(findChild(dialog, "findUserInput").text, "bob.eth")
            tryCompare(store.lookups, "length", 1)
            compare(store.lookups[0], "bob.eth")
        }

        function test_pasteIsAnIconButton() {
            const dialog = openDialog()
            compare(findChild(dialog, "pasteButton").iconOnly, true)
        }

        function test_longInputWrapsAndTheFieldGrows() {
            const dialog = openDialog()
            const input = findChild(dialog, "findUserInput")
            const clear = findChild(dialog, "clearButton")
            compare(input.height, 44)

            input.text = "https://status.app/u/GygAAMRsp7vhNHlLONACCqJk13-wZESSiqrzvne3SYm3KtrS1idGJqo"
                       + "DSucB#zQ3shSusQ5uWqQ4MjeZTMbHwn97CzwHHSGGGSezhiPLbx5Rj9"
            verify(input.lineCount > 1, "lines: " + input.lineCount)
            tryVerify(() => input.height > 44)
            // the clear button stays in the first line's corner
            compare(clear.y, 6)

            input.text = "bob.eth"
            tryCompare(input, "height", 44)
        }

        function test_spacingIgnoresThePaddingFactor() {
            const window = root.Window.window
            window.Theme.padding = Theme.defaultPadding * ThemeUtils.paddingFactorXXS
            const dialog = openDialog()
            const rectOf = name => {
                const item = findChild(dialog, name)
                return item.mapToItem(dialog.contentItem, 0, 0, item.width, item.height)
            }
            const buttons = rectOf("myQrButton")
            const title = rectOf("findTitle")
            window.Theme.padding = undefined
            compare(title.y - (buttons.y + buttons.height), 24)
        }

        function test_tabLeavesTheInput() {
            const dialog = openDialog()
            const input = findChild(dialog, "findUserInput")
            input.text = "bob.eth"
            input.forceActiveFocus()
            keyClick(Qt.Key_Tab)
            compare(input.text, "bob.eth")
            verify(!input.activeFocus)

            input.text = "bob\t.eth"
            compare(input.text, "bob.eth")
        }

        function test_lineBreaksAreDropped() {
            const dialog = openDialog()
            const input = findChild(dialog, "findUserInput")
            input.text = "bob\n.eth\n"
            compare(input.text, "bob.eth")
            tryCompare(store.lookups, "length", 1)
            compare(store.lookups[0], "bob.eth")

            input.forceActiveFocus()
            keyClick(Qt.Key_Return)
            compare(input.text, "bob.eth")
        }

        // As a scanned code does
        function test_findUserFillsTheInputAndLooksUp() {
            const dialog = openDialog()
            dialog.findUser(" zQ3scanned ")
            compare(findChild(dialog, "findUserInput").text, "zQ3scanned")
            tryCompare(store.lookups, "length", 1)
            compare(store.lookups[0], "zQ3scanned")
            store.resolvedENS("zQ3scanned", "", store.lastLookupId)
            compare(dialog.searchResult, ContactLookup.Result.Found)
        }

        function test_scannedUserGetsAContactRequestAtOnce() {
            root.linkData = { publicKey: "0xstranger" }
            const dialog = openDialog()
            dialog.connectTo("https://status.app/u/data#zQ3signer")
            tryCompare(store.lookups, "length", 1)
            compare(store.lookups[0], "0xstranger")
            store.resolvedENS("0xstranger", "", store.lastLookupId)
            compare(sendSpy.count, 1)
            compare(sendSpy.signalArguments[0][0], "0xstranger")
            compare(findChild(dialog, "findUserInput").text, "")
            compare(dialog.opened, true)

            // The request, once sent, asks for nothing more
            contacts.setProperty(3, "contactRequest", Constants.ContactRequestState.Sent)
            contacts.setProperty(3, "contactRequest", Constants.ContactRequestState.None)
            compare(sendSpy.count, 1)
            compare(findChild(dialog, "findUserInput").text, "")
        }

        function test_scanningAgainAsksAgain() {
            const link = "https://status.app/u/data#zQ3signer"
            root.linkData = { publicKey: "0xstranger" }
            const dialog = openDialog()
            for (let scan = 1; scan <= 3; ++scan) {
                dialog.connectTo(link)
                tryCompare(store.lookups, "length", scan)
                store.resolvedENS("0xstranger", "", store.lastLookupId)
                compare(sendSpy.count, scan)
                compare(findChild(dialog, "findUserInput").text, "")
            }
        }

        function test_scannedUserWithNoRequestToSendLandsInTheField_data() {
            return [
                { tag: "contact", key: "0xfriend", result: ContactLookup.Result.Contacts },
                { tag: "already asked", key: "0xasked", result: ContactLookup.Result.Pending },
                { tag: "asked first", key: "0xasking", result: ContactLookup.Result.Received },
                { tag: "blocked", key: "0xblocked", result: ContactLookup.Result.Blocked }
            ]
        }

        function test_scannedUserWithNoRequestToSendLandsInTheField(data) {
            const link = "https://status.app/u/data#zQ3signer"
            root.linkData = { publicKey: data.key }
            const dialog = openDialog()
            dialog.connectTo(link)
            tryCompare(store.lookups, "length", 1)
            store.resolvedENS(data.key, "", store.lastLookupId)
            compare(sendSpy.count, 0)
            compare(findChild(dialog, "findUserInput").text, link)

            tryCompare(store.lookups, "length", 2)
            store.resolvedENS(data.key, "", store.lastLookupId)
            compare(dialog.searchResult, data.result)
            compare(sendSpy.count, 0)
        }

        function test_scannedLinkWithoutAProfileLandsInTheField() {
            root.linkData = { publicKey: "" }
            const dialog = openDialog()
            dialog.connectTo("https://status.app/u/broken#")
            compare(findChild(dialog, "findUserInput").text, "https://status.app/u/broken#")
            compare(dialog.searchResult, ContactLookup.Result.NotFound)
            compare(sendSpy.count, 0)
        }

        function test_profileLinkIsLookedUpByItsKey_data() {
            return [
                { tag: "link", text: "https://status.app/u/data#zQ3signer", data: { publicKey: "0xlinked" },
                  key: "0xlinked" },
                { tag: "deep link", text: "status-app://u/data#zQ3signer", data: { publicKey: "0xlinked" },
                  key: "0xlinked" },
                { tag: "key only", text: "https://status.app/u#zQ3linked", data: null, key: "zQ3linked" },
                { tag: "key only deep link", text: "status-app://u#zQ3linked", data: null, key: "zQ3linked" },
                { tag: "name only", text: "https://status.app/u#bob.eth", data: { publicKey: "" }, key: "bob.eth" }
            ]
        }

        function test_profileLinkIsLookedUpByItsKey(data) {
            root.linkData = data.data
            const dialog = openDialog()
            findChild(dialog, "findUserInput").text = data.text
            tryCompare(store.lookups, "length", 1)
            compare(store.lookups[0], data.key)
            // The parser knows only the web form
            verify(root.parsedLinks.every(link => link.startsWith("https://status.app/u")))
        }

        function test_linkWithoutAProfileIsNotLookedUp_data() {
            return [
                { tag: "broken profile link", text: "https://status.app/u/broken#", data: { publicKey: "" } },
                { tag: "community link", text: "https://status.app/c/abc#zQ3community", data: null }
            ]
        }

        function test_linkWithoutAProfileIsNotLookedUp(data) {
            root.linkData = data.data
            const dialog = openDialog()
            findChild(dialog, "findUserInput").text = data.text
            compare(dialog.searchResult, ContactLookup.Result.NotFound)
            compare(findChild(dialog, "resultText").text, "No matching profile. Check your input")
            wait(600)
            compare(store.lookups.length, 0)
        }

        function test_answerAfterTheInputWasClearedIsIgnored() {
            const dialog = openDialog()
            const input = findChild(dialog, "findUserInput")
            input.text = "someone.eth"
            tryCompare(store.lookups, "length", 1)
            input.text = ""
            store.resolvedENS("0xstranger", "", store.lastLookupId)
            compare(dialog.searchResult, ContactLookup.Result.None)
        }

        function test_onlyTheLatestLookupIsAnswered() {
            const dialog = openDialog()
            const input = findChild(dialog, "findUserInput")
            input.text = "slow.eth"
            tryCompare(store.lookups, "length", 1)
            const slowId = store.lastLookupId
            verify(!!slowId)
            input.text = "0xstranger"
            tryCompare(store.lookups, "length", 2)
            verify(store.lastLookupId !== slowId)

            // Late, and someone else's on the same signal
            store.resolvedENS("0xfriend", "", slowId)
            store.resolvedENS("0xfriend", "", "")
            compare(dialog.searchResult, ContactLookup.Result.None)

            store.resolvedENS("0xstranger", "", store.lastLookupId)
            compare(dialog.searchResult, ContactLookup.Result.Found)
        }

        function test_changedTextDropsTheResult() {
            const dialog = openDialog()
            find(dialog, "someone.eth", "0xstranger")
            compare(dialog.searchResult, ContactLookup.Result.Found)
            findChild(dialog, "findUserInput").text = "someone-else.eth"
            compare(dialog.searchResult, ContactLookup.Result.None)
        }
    }
}
