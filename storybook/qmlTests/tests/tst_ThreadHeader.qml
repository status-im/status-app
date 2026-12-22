import QtQuick
import QtQuick.Controls
import QtTest

import StatusQ.Core.Theme

import AppLayouts.Chat.controls
import Storybook.Testing

import utils

Item {
    id: root
    width: 700
    height: 300

    Component {
        id: headerComponent
        ThreadHeader {
            width: 500
            threadId: "thread-id"
            threadName: "Original"
            parentChatName: "# general"
            canEdit: true
            pending: false
        }
    }

    TestCase {
        name: "ThreadHeader"
        when: windowShown
        property ThreadHeader header

        SignalSpy {
            id: renameSpy
            signalName: "renameRequested"
        }
        SignalSpy {
            id: readSpy
            signalName: "markAsReadRequested"
        }
        SignalSpy {
            id: editSpy
            signalName: "editNameRequested"
        }
        SignalSpy {
            id: muteSpy
            signalName: "muteRequested"
        }
        SignalSpy {
            id: unmuteSpy
            signalName: "unmuteRequested"
        }
        SignalSpy {
            id: deleteSpy
            signalName: "deleteRequested"
        }
        SignalSpy {
            id: followSpy
            signalName: "followRequested"
        }
        SignalSpy {
            id: unfollowSpy
            signalName: "unfollowRequested"
        }
        InputMethodTester { id: ime }

        function init() {
            header = createTemporaryObject(headerComponent, root)
            verify(!!header)
            renameSpy.target = header
            renameSpy.clear()
            readSpy.target = header
            readSpy.clear()
            editSpy.target = header
            editSpy.clear()
            muteSpy.target = header
            muteSpy.clear()
            unmuteSpy.target = header
            unmuteSpy.clear()
            deleteSpy.target = header
            deleteSpy.clear()
            followSpy.target = header
            followSpy.clear()
            unfollowSpy.target = header
            unfollowSpy.clear()
        }

        function edit(text) {
            header.beginEditing()
            const input = findChild(header, "threadNameInput")
            verify(!!input)
            tryCompare(input, "activeFocus", true)
            waitForRendering(header)
            input.selectAll()
            ime.commit(input, text)
            return input
        }

        function test_parentLink_data() {
            return [
                {tag: "community channel", parentName: "# general"},
                {tag: "direct chat", parentName: "Alice"},
                {tag: "group chat", parentName: "Project group"}
            ]
        }

        function test_parentLink(data) {
            header.parentChatName = data.parentName
            const link = findChild(header, "threadParentLink")
            const separator = findChild(header, "threadParentSeparator")
            const spy = createTemporaryObject(parentSpyComponent, this, { target: header })
            compare(separator.text, "/")
            compare(link.text, data.parentName)
            compare(link.enabled, false)
            compare(link.activeFocusOnTab, false)

            header.canOpenParentChat = true
            verify(waitForPolish(header))
            mouseClick(link)
            compare(spy.count, 1)
            verify(link.activeFocusOnTab)
            link.forceActiveFocus(Qt.TabFocusReason)
            keyClick(Qt.Key_Return)
            compare(spy.count, 2)

            header.parentChatName = ""
            compare(link.visible, false)
            compare(separator.visible, false)
        }

        Component {
            id: parentSpyComponent
            SignalSpy { signalName: "parentChatRequested" }
        }

        function test_parentLinkElidesOnlyWhenItRunsOutOfRoom() {
            header.canOpenParentChat = true
            header.parentChatName = "self-chatter2 (You)"
            header.width = 180
            const link = findChild(header, "threadParentLink")
            const separator = findChild(header, "threadParentSeparator")
            verify(waitForPolish(header))
            compare(link.truncated, false)
            compare(link.width, link.implicitWidth)
            compare(link.mapToItem(separator, 0, 0).x - separator.width, Theme.padding / 2)

            header.width = 100
            verify(waitForPolish(header))
            compare(link.truncated, true)
            verify(link.width < link.implicitWidth)
        }

        function test_deletionPendingBlocksRenameAndReportsFailure() {
            header.deletePending = true
            header.beginEditing()
            compare(header.editing, false)
            compare(findChild(header, "threadHeaderMenuButton").enabled, false)
            header.deletePending = false
            header.deleteFinished("permission denied")
            const error = findChild(header, "threadNameError")
            verify(error.visible)
            verify(error.text.includes("permission denied"))
        }

        function test_enterOrReturnSubmitsAndSuccessClosesEditor_data() {
            return [
                { tag: "Enter", keyCode: Qt.Key_Enter },
                { tag: "Return", keyCode: Qt.Key_Return  }
            ]
        }

        function test_enterOrReturnSubmitsAndSuccessClosesEditor(data) {
            const input = edit("Updated")
            keyClick(data.keyCode)
            compare(renameSpy.count, 1)
            compare(renameSpy.signalArguments[0][0], "Updated")
            compare(header.editing, true)
            header.pending = true
            keyClick(data.keyCode)
            compare(renameSpy.count, 1)
            header.threadName = "Updated"
            header.pending = false
            header.editFinished("")
            compare(header.editing, false)
        }

        function test_emptyNameDisplaysLocalError() {
            const input = edit("Erased text")
            input.clear()
            tryCompare(input, "activeFocus", true)
            keyClick(Qt.Key_Enter)
            const err = findChild(header, "threadNameError")
            verify(!!err)
            tryCompare(err, "visible", true)
            compare(renameSpy.count, 0)
        }

        function test_overlongNameDisplaysLocalError() {
            const txt = "A".repeat(Constants.maxThreadNameLengthForRenaming + 1)
            const input = edit(txt)
            tryCompare(input, "activeFocus", true)
            keyClick(Qt.Key_Enter)
            const err = findChild(header, "threadNameError")
            verify(!!err)
            tryCompare(err, "visible", true)
            compare(renameSpy.count, 0)
        }

        function test_inlineSubmitButton() {
            const input = edit("Updated")
            const btn = findChild(header, "threadNameSubmitButton")
            verify(!!btn)
            compare(btn.visible, true)
            mouseClick(btn)
            compare(renameSpy.count, 1)
            compare(renameSpy.signalArguments[0][0], "Updated")
            header.editFinished("")
            compare(header.editing, false)
        }

        function test_inlineCancelButton() {
            edit("Updated")
            const btn = findChild(header, "threadNameCancelButton")
            verify(!!btn, "Object exists")
            compare(btn.visible, true)
            mouseClick(btn)
            tryCompare(header, "editing", false)
            compare(renameSpy.count, 0)
            compare(header.threadName, "Original")
        }

        function test_lostFocusDiscardAndClosesEditor() {
            const input = edit("Updated")
            input.focus = false
            compare(renameSpy.count, 0)
            compare(header.editing, false)
            compare(header.pending, false)
            compare(header.threadName, "Original")
        }

        function test_contextMenuDoesNotCancelEdit() {
            const input = edit("Updated")
            const contextMenu = input.ContextMenu.menu
            verify(!!contextMenu, "Object exists")

            mouseClick(input, input.width / 2, input.height / 2, Qt.RightButton)
            tryCompare(contextMenu, "opened", true)
            tryCompare(input, "activeFocus", false)

            compare(header.editing, true)
            compare(input.text, "Updated")
            compare(renameSpy.count, 0)

            contextMenu.close()
            tryCompare(contextMenu, "visible", false)
            tryCompare(input, "activeFocus", true)
            compare(header.editing, true)
            compare(input.text, "Updated")
        }

        function test_escapeCancelsWithoutSending() {
            edit("Draft")
            keyClick(Qt.Key_Escape)
            compare(header.editing, false)
            compare(renameSpy.count, 0)
            compare(header.threadName, "Original")
        }

        function test_escapeDuringRequestCancelsOnlyTheEditor() {
            edit("Draft")
            keyClick(Qt.Key_Return)
            header.pending = true
            keyClick(Qt.Key_Escape)
            compare(header.editing, false)
            compare(renameSpy.count, 1)
            header.threadName = "Draft"
            header.pending = false
            header.editFinished("")
            compare(header.editing, false)
            compare(header.threadName, "Draft")
        }

        function test_inputFitsNarrowHeaderAndShowsPendingState() {
            header.width = 240
            const input = edit("A long draft that should scroll inside the input")
            tryVerify(() => input.width <= header.width)
            keyClick(Qt.Key_Return)
            header.pending = true
            verify(input.readOnly)
            verify(findChild(header, "threadNameError").visible)
            compare(findChild(header, "threadHeaderMenuButton").enabled, false)
        }

        function test_failureKeepsDraftAndAllowsRetry() {
            const input = edit("Draft")
            keyClick(Qt.Key_Return)
            header.editFinished("edit-thread: invalid name")
            compare(header.editing, true)
            compare(input.text, "Draft")
            const error = findChild(header, "threadNameError")
            verify(error.visible)
            verify(error.text.indexOf("invalid name") >= 0)
            keyClick(Qt.Key_Return)
            compare(renameSpy.count, 2)
            header.editFinished("")
            compare(header.editing, false)
        }

        function test_deleteCancelsSubmittedRenameEditor() {
            edit("Draft")
            keyClick(Qt.Key_Return)
            compare(renameSpy.count, 1)
            compare(findChild(header, "threadHeaderMenuButton").visible, false)

            header.deletePending = true
            compare(header.editing, false)
            header.editFinished("rename rejected during deletion")
            header.deletePending = false
            header.beginEditing()
            const retryInput = findChild(header, "threadNameInput")
            verify(!!retryInput)
            retryInput.text = "Retry"
            keyClick(Qt.Key_Return)
            compare(renameSpy.count, 2)
            compare(renameSpy.signalArguments[1][0], "Retry")
        }

        function test_remoteRenameDoesNotOverwriteDraftOrCompleteRequest() {
            const input = edit("Draft")
            keyClick(Qt.Key_Return)
            header.pending = true
            header.threadName = "Remote name"
            compare(header.editing, true)
            compare(input.text, "Draft")
            header.pending = false
            header.editFinished("Request failed")
            compare(input.text, "Draft")
            keyClick(Qt.Key_Escape)
            compare(header.threadName, "Remote name")
        }

        function test_navigationAndPermissionLossCancelDraft() {
            edit("Draft")
            header.threadId = "different"
            compare(header.editing, false)
            header.beginEditing()
            header.canEdit = false
            compare(header.editing, false)
            header.beginEditing()
            compare(header.editing, false)
            compare(findChild(header, "threadHeaderMenuButton").visible, true)
            compare(renameSpy.count, 0)
        }

        function openMenu() {
            mouseClick(findChild(header, "threadHeaderMenuButton"))
            const menu = findChild(header, "threadHeaderContextMenu")
            verify(!!menu)
            tryCompare(menu, "opened", true)
            return menu
        }

        function findMenuEntry(menu, objectName) {
            for (let i = 0; i < menu.count; ++i) {
                const action = menu.actionAt(i)
                if (action?.objectName === objectName)
                    return action
            }
            return null
        }

        function test_followAvailableWithoutEditPermission_data() {
            return [
                { tag: "follow", followed: false, label: qsTr("Follow") },
                { tag: "unfollow", followed: true, label: qsTr("Unfollow") }
            ]
        }

        function test_followAvailableWithoutEditPermission(data) {
            header.canEdit = false
            header.followed = data.followed
            compare(findChild(header, "threadHeaderMenuButton").visible, true)
            const menu = openMenu()
            const follow = findMenuEntry(menu, "threadContextMenu_follow")
            verify(!!follow)
            compare(follow.text, data.label)
            compare(findMenuEntry(menu, "threadContextMenu_editName").enabled, false)
            compare(findMenuEntry(menu, "threadContextMenu_delete").enabled, false)
            follow.trigger()
            compare(followSpy.count, data.followed ? 0 : 1)
            compare(unfollowSpy.count, data.followed ? 1 : 0)
        }

        function test_menuRequestsEditingWithoutStartingInlineEditor() {
            const button = findChild(header, "threadHeaderMenuButton")
            button.forceActiveFocus()
            keyClick(Qt.Key_Space)
            const menu = findChild(header, "threadHeaderContextMenu")
            verify(!!menu)
            tryCompare(menu, "opened", true)
            compare(button.highlighted, true)
            menu.actionAt(0).trigger()
            compare(editSpy.count, 1)
            compare(header.editing, false)
            menu.close()
            tryCompare(button, "highlighted", false)
        }

        function test_menuOnlyShowsConnectedActions_data() {
            return [
                { tag: "can rename", canEdit: true, labels: [qsTr("Edit name"), qsTr("Follow"), qsTr("Mute thread"), qsTr("Mark as read"), qsTr("Delete")] },
                { tag: "cannot rename", canEdit: false, labels: [qsTr("Follow"), qsTr("Mute thread"), qsTr("Mark as read")] }
            ]
        }

        function test_menuOnlyShowsConnectedActions(data) {
            header.canEdit = data.canEdit
            mouseClick(findChild(header, "threadHeaderMenuButton"))
            const menu = findChild(header, "threadHeaderContextMenu")
            verify(!!menu)
            tryCompare(menu, "opened", true)
            const labels = []
            for (let i = 0; i < menu.count; ++i) {
                const item = menu.itemAt(i)
                if (item.visible && item.height > 0 && item.text)
                    labels.push(item.text)
            }
            compare(labels, data.labels)
            menu.close()
        }

        function test_threadLinkReachesMenuAndControlsAvailability() {
            header.threadLinkToCopyShare = "https://status.app/g/?a2=parent&thread-id=thread-id"
            mouseClick(findChild(header, "threadHeaderMenuButton"))
            const menu = findChild(header, "threadHeaderContextMenu")
            verify(!!menu)
            tryCompare(menu, "opened", true)
            const copyEntry = findChild(menu, "threadContextMenu_copyShare")
            verify(!!copyEntry)
            compare(menu.threadLinkToCopyShare, header.threadLinkToCopyShare)
            compare(copyEntry.enabled, true)
            header.threadLinkToCopyShare = ""
            tryCompare(copyEntry, "enabled", false)
            menu.close()
        }

        function test_nonAuthorCanMarkThreadAsRead() {
            header.canEdit = false
            mouseClick(findChild(header, "threadHeaderMenuButton"))
            const menu = findChild(header, "threadHeaderContextMenu")
            verify(!!menu)
            tryCompare(menu, "opened", true)
            for (let i = 0; i < menu.count; ++i) {
                const action = menu.actionAt(i)
                if (action && action.objectName === "threadContextMenu_markAsRead") {
                    action.trigger()
                    break
                }
            }
            compare(readSpy.count, 1)
            menu.close()
        }

        function test_muteAvailableWithoutRenamePermissionAndFollowsBackendState() {
            header.canEdit = false
            header.muted = true
            const button = findChild(header, "threadHeaderMenuButton")
            mouseClick(button)
            const menu = findChild(header, "threadHeaderContextMenu")
            verify(!!menu)
            tryCompare(menu, "opened", true)
            compare(menu.muted, true)
            compare(menu.editEnabled, false)
            findChild(menu, "threadContextMenu_unmuteThread").trigger()
            compare(unmuteSpy.count, 1)
            menu.close()
            tryCompare(menu, "opened", false)
            header.muted = false
            mouseClick(button)
            tryCompare(menu, "opened", true)
            compare(menu.muted, false)
            findChild(menu, "threadContextMenu_muteThread").muteTriggered(8)
            compare(muteSpy.count, 1)
            compare(muteSpy.signalArguments[0][0], 8)
        }

        function test_imeCompositionIsNotSubmitted() {
            const input = edit("Draft")
            ime.setPreedit(input, "composition")
            compare(input.inputMethodComposing, true)
            tryCompare(input, "activeFocus", true)
            keyClick(Qt.Key_Enter)
            compare(renameSpy.count, 0)
            ime.setPreedit(input, "")
            ime.commit(input, "!")
            tryCompare(input, "activeFocus", true)
            keyClick(Qt.Key_Enter)
            compare(renameSpy.count, 1)
        }
    }
}
