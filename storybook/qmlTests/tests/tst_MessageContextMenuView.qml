import QtQuick
import QtTest

import StatusQ.Popups

import shared.views.chat
import utils

Item {
    id: root
    width: 600
    height: 400

    ListModel {
        id: emojiModel
    }
    property var testEmojiModel: emojiModel

    Component {
        id: menuComponent

        MessageContextMenuView {
            emojiModel: root.testEmojiModel
            myPublicKey: "me"
            messageSenderId: "me"
            unparsedText: "full message"
            messageContentType: Constants.messageContentType.messageType
            chatType: Constants.chatType.oneToOne
            canPin: true
        }
    }

    Component {
        id: phoneWindowComponent

        Window {
            height: 640
            visible: true
        }
    }

    SignalSpy {
        id: copySpy
        signalName: "copyToClipboard"
    }

    SignalSpy {
        id: pinSpy
        signalName: "pinMessage"
    }

    SignalSpy {
        id: unpinSpy
        signalName: "unpinMessage"
    }

    SignalSpy {
        id: deleteSpy
        signalName: "deleteMessage"
    }

    TestCase {
        name: "MessageContextMenuView"
        when: windowShown

        function createMenu(props) {
            return createTemporaryObject(menuComponent, root, props || {})
        }

        function enabledActionTexts(menu) {
            const texts = []
            for (let i = 0; i < menu.count; ++i) {
                const item = menu.itemAt(i)
                if (!item || item instanceof StatusMenuSeparator)
                    continue
                if (item.enabled && item.text)
                    texts.push(item.text)
            }
            return texts
        }

        function triggerAction(menu, objectName) {
            for (let i = 0; i < menu.count; ++i) {
                const action = menu.actionAt(i)
                if (action && action.objectName === objectName) {
                    action.trigger()
                    return true
                }
            }
            return false
        }

        function findAction(menu, objectName) {
            for (let i = 0; i < menu.count; ++i) {
                const action = menu.actionAt(i)
                if (action && action.objectName === objectName)
                    return action
            }
            return null
        }

        function singleRowAction(menu, objectName) {
            const row = findChild(menu, "messageContextMenu_singleRowActions")
            verify(!!row)
            return findChild(row, objectName)
        }

        function verifyNoHorizontalOverflow(menu) {
            tryVerify(() => menu.contentItem.contentWidth <= menu.contentItem.availableWidth)
        }

        function test_collapsedUsesSingleRow() {
            const oneRow = createMenu({ openExpanded: false })
            oneRow.open()
            compare(oneRow.expanded, false)
            compare(oneRow.maxImplicitWidth, 328)
            compare(oneRow.width, 328)
            verifyNoHorizontalOverflow(oneRow)
            compare(findChild(oneRow, "messageContextMenu_reactionsRow").countLimit, 3)
            oneRow.close()

            const expanded = createMenu({ openExpanded: true })
            expanded.open()
            compare(expanded.expanded, true)
            compare(expanded.maxImplicitWidth, 328)
            compare(expanded.width, 328)
            verifyNoHorizontalOverflow(expanded)
            const expandedReactionsRow = findChild(expanded, "messageContextMenu_reactionsRow")
            verify(!!expandedReactionsRow)
            verify(expandedReactionsRow.visible)
            verify(expandedReactionsRow.height > 0)
            const expandedSeparator = findChild(expanded, "messageContextMenu_reactionsSeparator")
            verify(!!expandedSeparator)
            verify(expandedSeparator.visible)
            expanded.close()
        }

        function test_moreKeepsWidth_data() {
            return [
                { tag: "with-reactions", reactionsHidden: false },
                { tag: "without-reactions", reactionsHidden: true }
            ]
        }

        function test_moreKeepsWidth(data) {
            const menu = createMenu({ emojiReactionLimitReached: data.reactionsHidden })
            menu.open()

            const reactionsRow = findChild(menu, "messageContextMenu_reactionsRow")
            verify(!!reactionsRow)
            compare(reactionsRow.countLimit, 3)
            compare(reactionsRow.visible, !data.reactionsHidden)
            compare(menu.width, 328)
            verifyNoHorizontalOverflow(menu)

            const moreButton = singleRowAction(menu, "messageContextMenu_expand")
            verify(!!moreButton)
            mouseClick(moreButton)

            compare(menu.expanded, true)
            compare(reactionsRow.countLimit, 0)
            compare(menu.maxImplicitWidth, 328)
            compare(menu.width, 328)
            verifyNoHorizontalOverflow(menu)

            menu.close()
        }

        function test_expandedActionsExposeExpectedLabels() {
            const menu = createMenu({ openExpanded: true })
            menu.open()

            const texts = enabledActionTexts(menu)
            verify(texts.indexOf(qsTr("Reply")) >= 0)
            verify(texts.indexOf(qsTr("Edit")) >= 0)
            verify(texts.indexOf(qsTr("Mark as unread")) >= 0)
            verify(texts.indexOf(qsTr("Copy message")) >= 0)
            verify(texts.indexOf(qsTr("Pin")) >= 0)
            verify(texts.indexOf(qsTr("Delete")) >= 0)
            verify(texts.indexOf(qsTr("Copy")) < 0)

            menu.close()
        }

        function test_menuFitsAtWindowEdge_data() {
            return [
                { tag: "360px", windowWidth: 360, menuWidth: 328, compactReactions: 3,
                  expandedReactions: 6, menuProperties: {} },
                { tag: "320px-received-channel-message", windowWidth: 320, menuWidth: 288,
                  compactReactions: 2, expandedReactions: 5,
                  menuProperties: { chatType: Constants.chatType.communityChat, messageSenderId: "someone-else" } },
                { tag: "320px-full-action-set", windowWidth: 320, menuWidth: 288,
                  compactReactions: 0, expandedReactions: 5, menuProperties: { threadsFeatureEnabled: true } },
                { tag: "280px-full-action-set", windowWidth: 280, menuWidth: 248,
                  compactReactions: 0, expandedReactions: 4, menuProperties: { threadsFeatureEnabled: true } },
                { tag: "320px-direct-expanded", windowWidth: 320, menuWidth: 288,
                  expandedReactions: 5, menuProperties: { openExpanded: true } }
            ]
        }

        function test_menuFitsAtWindowEdge(data) {
            const window = createTemporaryObject(phoneWindowComponent, root, { width: data.windowWidth })
            verify(!!window)
            const menu = createTemporaryObject(menuComponent, window.contentItem, data.menuProperties)
            verify(!!menu)

            for (const unicode of ["1f44d", "1f44f", "1f600", "1f602", "1f60d", "1f62e", "1f389"])
                emojiModel.append({ unicode })

            compare(menu.width, data.menuWidth)
            menu.popup(Qt.point(window.width - 1, 120))

            tryCompare(menu, "opened", true)
            compare(menu.width, data.menuWidth)
            verify(menu.x >= 0 && menu.x + menu.width <= window.width)

            const reactions = findChild(menu, "messageContextMenu_reactionsRow")
            verify(!!reactions)
            const recentReactionCount = () => reactions.children.filter(item => item.emojiId !== undefined).length

            if (!menu.openExpanded) {
                tryVerify(() => recentReactionCount() === data.compactReactions)
                const more = singleRowAction(menu, "messageContextMenu_expand")
                verify(!!more)
                tryVerify(() => {
                    const left = more.mapToItem(window.contentItem, 0, 0).x
                    return left >= menu.x && left + more.width <= menu.x + menu.width
                })
                verifyNoHorizontalOverflow(menu)

                mouseClick(more)
            }

            compare(menu.expanded, true)
            compare(menu.width, data.menuWidth)
            verify(menu.x >= 0 && menu.x + menu.width <= window.width)
            tryVerify(() => recentReactionCount() === data.expandedReactions)
            verifyNoHorizontalOverflow(menu)
            menu.close()
        }

        function cleanup() {
            emojiModel.clear()
        }

        function test_longActionLabelWrapsAtFixedWidth() {
            const menu = createMenu({ openExpanded: true })
            menu.open()

            const reply = findAction(menu, "messageContextMenu_replyTo")
            verify(!!reply)
            const index = Array.from({ length: menu.count }).findIndex((_, i) => menu.actionAt(i) === reply)
            const item = menu.itemAt(index)
            verify(!!item)
            const label = item.contentItem.children[0]
            compare(label.lineCount, 1)
            const singleLineHeight = item.height

            reply.text = "Reply to this message with a longer translated label that needs several lines"

            tryVerify(() => label.lineCount > 1)
            tryVerify(() => item.height > singleLineHeight && label.height >= label.contentHeight)
            verify(!label.truncated)
            compare(menu.width, 328)
            verifyNoHorizontalOverflow(menu)
            menu.close()
        }

        function test_threadActionReflectsThreadState() {
            const createMenuItem = createMenu({
                openExpanded: true,
                threadsFeatureEnabled: true
            })
            createMenuItem.open()

            const createAction = findAction(createMenuItem, "messageContextMenu_openThread")
            verify(!!createAction)
            verify(createAction.enabled)
            compare(createAction.text, "Reply in thread")
            createMenuItem.close()

            const existingThreadMenu = createMenu({
                openExpanded: true,
                threadsFeatureEnabled: true,
                hasThread: true
            })
            existingThreadMenu.open()

            const openAction = findAction(existingThreadMenu, "messageContextMenu_openThread")
            verify(!!openAction)
            verify(openAction.enabled)
            compare(openAction.text, "Open thread")
            existingThreadMenu.close()
        }

        function test_compactThreadAction_data() {
            return [
                { tag: "create-dm", type: Constants.chatType.oneToOne, hasThread: false },
                { tag: "open-dm", type: Constants.chatType.oneToOne, hasThread: true },
                { tag: "create-group", type: Constants.chatType.privateGroupChat, hasThread: false },
                { tag: "open-channel", type: Constants.chatType.communityChat, hasThread: true }
            ]
        }

        function test_compactThreadAction(data) {
            const menu = createMenu({ openExpanded: false, threadsFeatureEnabled: true,
                                      chatType: data.type, hasThread: data.hasThread })
            const spy = createTemporaryObject(threadSpyComponent, root, { target: menu })
            menu.open()
            const reply = singleRowAction(menu, "messageContextMenu_replyTo")
            const thread = singleRowAction(menu, "messageContextMenu_openThread")
            compare(thread.Accessible.name, data.hasThread ? "Open thread" : "Reply in thread")
            verify(thread.visible)
            verify(thread.x > reply.x)
            compare(thread.icon.name, "thread")
            compare(menu.width, 328)
            compare(findChild(menu, "messageContextMenu_reactionsRow").countLimit, 2)
            verifyNoHorizontalOverflow(menu)
            mouseClick(thread)
            compare(spy.count, 1)
            verify(!menu.opened)
        }

        Component { id: threadSpyComponent; SignalSpy { signalName: "openThread" } }

        function test_noCreateThreadInsideThreadView() {
            const menu = createMenu({
                openExpanded: true,
                threadsFeatureEnabled: true,
                isThreadView: true
            })
            menu.open()

            verify(enabledActionTexts(menu).indexOf("Reply in thread") < 0)
            menu.close()
        }

        function test_expandedReactionsUseAvailableWidth() {
            const menu = createMenu({ openExpanded: true })
            menu.open()

            const reactionsRow = findChild(menu, "messageContextMenu_reactionsRow")
            verify(!!reactionsRow)
            compare(reactionsRow.countLimit, 0)

            menu.close()
        }

        function test_collapsedEditActionIsHiddenWhenUnavailable() {
            const menu = createMenu({
                openExpanded: false,
                messageSenderId: "someone-else"
            })
            menu.open()

            const editButton = singleRowAction(menu, "messageContextMenu_edit")
            verify(!!editButton)
            verify(!editButton.visible)
            const pinButton = singleRowAction(menu, "messageContextMenu_pin")
            verify(!!pinButton)
            verify(pinButton.visible)

            menu.close()
        }

        function test_singleRowPinMovesUpWhenEditIsUnavailable() {
            const menu = createMenu({
                openExpanded: false,
                messageSenderId: "someone-else"
            })
            menu.open()

            const editButton = singleRowAction(menu, "messageContextMenu_edit")
            verify(!!editButton)
            verify(!editButton.visible)
            const copyButton = singleRowAction(menu, "messageContextMenu_copy")
            verify(!!copyButton)
            verify(copyButton.visible)
            const pinButton = singleRowAction(menu, "messageContextMenu_pin")
            verify(!!pinButton)
            verify(pinButton.visible)
            compare(menu.maxImplicitWidth, 328)

            menu.close()
        }

        function test_singleRowPinStaysInOverflowWhenEditIsAvailable() {
            const menu = createMenu({ openExpanded: false })
            menu.open()

            const editButton = singleRowAction(menu, "messageContextMenu_edit")
            verify(!!editButton)
            verify(editButton.visible)
            const copyButton = singleRowAction(menu, "messageContextMenu_copy")
            verify(!!copyButton)
            verify(copyButton.visible)
            const pinButton = singleRowAction(menu, "messageContextMenu_pin")
            verify(!!pinButton)
            verify(!pinButton.visible)
            compare(menu.maxImplicitWidth, 328)

            menu.close()
        }

        function test_copyActionPrefersSelectedTextWhenPresent() {
            const menu = createMenu({ expanded: true, selectedText: "selected text" })
            copySpy.target = menu
            copySpy.clear()

            verify(triggerAction(menu, "messageContextMenu_copySelection"))
            compare(copySpy.count, 1)
            compare(copySpy.signalArguments[0][0], "selected text")

            copySpy.target = null
        }

        function test_copyMessageLink_data() {
            return [
                { tag: "one-to-one", chatType: Constants.chatType.oneToOne },
                { tag: "group", chatType: Constants.chatType.privateGroupChat },
            ]
        }

        function test_copyMessageLink(data) {
            const hidden = createMenu({
                openExpanded: true,
                chatType: data.chatType,
                messageLinkSharingEnabled: false
            })
            hidden.open()
            verify(enabledActionTexts(hidden).indexOf(qsTr("Copy message link")) < 0)
            hidden.close()

            const menu = createMenu({
                openExpanded: true,
                chatType: data.chatType,
                messageLinkSharingEnabled: true
            })
            const spy = createTemporaryQmlObject("import QtTest; SignalSpy {}", root)
            spy.target = menu
            spy.signalName = "copyMessageLink"
            menu.open()

            const action = findAction(menu, "messageContextMenu_copyLink")
            verify(!!action)
            verify(action.enabled)
            compare(action.text, qsTr("Copy message link"))
            verify(triggerAction(menu, "messageContextMenu_copyLink"))
            compare(spy.count, 1)
            menu.close()
        }

        function test_copyMessageActionUsesUnparsedText() {
            const menu = createMenu({ expanded: true })
            copySpy.target = menu
            copySpy.clear()

            verify(triggerAction(menu, "messageContextMenu_copy"))
            compare(copySpy.count, 1)
            compare(copySpy.signalArguments[0][0], "full message")

            copySpy.target = null
        }

        function test_pinAvailability_data() {
            return [
                { tag: "group member", type: Constants.chatType.privateGroupChat, allowed: true },
                { tag: "group admin", type: Constants.chatType.privateGroupChat, admin: true, allowed: true },
                { tag: "outside group", type: Constants.chatType.privateGroupChat, disabled: true, allowed: false },
                { tag: "group thread", type: Constants.chatType.privateGroupChat, thread: true, allowed: false },
                { tag: "community with member pinning off", type: Constants.chatType.communityChat, allowed: false },
                { tag: "community with member pinning on", type: Constants.chatType.communityChat, memberPinning: true, allowed: true }
            ]
        }

        function test_pinAvailability(data) {
            const menu = createMenu({
                chatType: data.type,
                amIChatAdmin: data.admin ?? false,
                disabledForChat: data.disabled ?? false,
                isThreadView: data.thread ?? false,
                pinMessageAllowedForMembers: data.memberPinning ?? false,
                messageSenderId: "someone-else"
            })
            menu.open()
            const pinButton = singleRowAction(menu, "messageContextMenu_pin")
            verify(!!pinButton)
            compare(pinButton.visible, data.allowed)

            menu.expanded = true
            const pinAction = findAction(menu, "messageContextMenu_pin")
            verify(!!pinAction)
            compare(pinAction.enabled, data.allowed)
            menu.pinnedMessage = true
            compare(pinAction.enabled, data.allowed)
            compare(pinAction.text, qsTr("Unpin"))
            menu.close()
        }

        function test_pinUnpinAndDeleteActionsEmitSignals() {
            const menu = createMenu({ expanded: true })
            pinSpy.target = menu
            deleteSpy.target = menu
            pinSpy.clear()
            deleteSpy.clear()

            verify(triggerAction(menu, "messageContextMenu_pin"))
            compare(pinSpy.count, 1)

            verify(triggerAction(menu, "messageContextMenu_delete"))
            compare(deleteSpy.count, 1)

            pinSpy.target = null
            deleteSpy.target = null

            const pinnedMenu = createMenu({ expanded: true, pinnedMessage: true })
            unpinSpy.target = pinnedMenu
            unpinSpy.clear()

            verify(triggerAction(pinnedMenu, "messageContextMenu_pin"))
            compare(unpinSpy.count, 1)

            unpinSpy.target = null
        }
    }
}
