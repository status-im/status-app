import unittest

import ../../src/app/modules/main/chat_section/pending_navigation

suite "navigation during the first channel build":
  test "requested channel wins over the saved channel and list order":
    var pending = ChatNavigation(chatId: "privacy-news")
    let navigation = pending.resolveInitialNavigation(
      ["general", "saved", "privacy-news"], "saved")
    check navigation.chatId == "privacy-news"
    check pending.chatId == ""

  test "message target survives until the channel is selected":
    var pending = ChatNavigation(chatId: "privacy-news", messageId: "message", fromMessageLink: true)
    let navigation = pending.resolveInitialNavigation(["privacy-news"], "")
    check navigation.chatId == "privacy-news"
    check navigation.messageId == "message"
    check navigation.fromMessageLink
    check pending.messageId == ""

  test "thread and message targets survive until their parent channel is selected":
    var pending = ChatNavigation(chatId: "privacy-news", threadId: "thread", messageId: "reply")
    let navigation = pending.resolveInitialNavigation(["general", "privacy-news"], "general")
    check navigation == ChatNavigation(chatId: "privacy-news", threadId: "thread", messageId: "reply")
    check pending == ChatNavigation()

  test "replacing or cancelling a thread request discards its thread target":
    var pending = ChatNavigation(chatId: "general", threadId: "thread", messageId: "reply")
    pending = ChatNavigation(chatId: "privacy-news", messageId: "message")
    let navigation = pending.resolveInitialNavigation(["general", "privacy-news"], "general")
    check navigation.threadId == ""
    pending = ChatNavigation(chatId: "general", threadId: "thread")
    pending.clear()
    check pending.resolveInitialNavigation(["general"], "").threadId == ""

  test "newer navigation replaces both channel and message":
    var pending = ChatNavigation(chatId: "general", messageId: "old-message")
    pending = ChatNavigation(chatId: "privacy-news", messageId: "new-message")
    let navigation = pending.resolveInitialNavigation(["general", "privacy-news"], "general")
    check navigation.chatId == "privacy-news"
    check navigation.messageId == "new-message"

  test "cancelled navigation does not replay on a later visit":
    var pending = ChatNavigation(chatId: "privacy-news", messageId: "message")
    pending.clear()
    let navigation = pending.resolveInitialNavigation(["general", "privacy-news"], "general")
    check navigation.chatId == "general"
    check navigation.messageId == ""

  test "missing target falls back without scrolling to its message":
    var pending = ChatNavigation(chatId: "deleted", messageId: "message", threadId: "thread")
    let navigation = pending.resolveInitialNavigation(["general", "saved"], "saved")
    check navigation.chatId == "saved"
    check navigation.messageId == ""
    check navigation.threadId == ""
    check pending.chatId == ""

  test "missing target and stale saved channel fall back to the first channel":
    var pending = ChatNavigation(chatId: "deleted")
    let navigation = pending.resolveInitialNavigation(["general", "privacy-news"], "also-deleted")
    check navigation.chatId == "general"

  test "a default self-chat alone leaves the invite screen open":
    var pending: ChatNavigation
    check pending.resolveInitialNavigation(["self"], "", selfChatId = "self") == ChatNavigation()

  test "fallback skips self-chat when another conversation is available":
    var pending: ChatNavigation
    check pending.resolveInitialNavigation(["self", "friend"], "", selfChatId = "self").chatId == "friend"

  test "saved self-chat can be restored":
    var pending: ChatNavigation
    check pending.resolveInitialNavigation(["friend", "self"], "self", selfChatId = "self").chatId == "self"

  test "an explicit self-chat link wins over the saved conversation":
    let request = ChatNavigation(chatId: "self", messageId: "note")
    var pending = request
    check pending.resolveInitialNavigation(["friend", "self"], "friend", selfChatId = "self") == request

  test "empty community consumes the request without selecting a channel":
    var pending = ChatNavigation(chatId: "deleted", messageId: "message")
    let navigation = pending.resolveInitialNavigation([], "saved")
    check navigation.chatId == ""
    check navigation.messageId == ""
    check pending.chatId == ""

  test "consumed request cannot override a subsequent selection":
    var pending = ChatNavigation(chatId: "privacy-news")
    discard pending.resolveInitialNavigation(["general", "privacy-news"], "general")
    let navigation = pending.resolveInitialNavigation(["general", "privacy-news"], "general")
    check navigation.chatId == "general"

suite "selecting a chat as it is added":
  # The first build adds every chat before the list is in place; a chat selected
  # then gets its history fetched with no view to receive it.
  test "the first chat of a section build is left to the build's navigation":
    check not activatesWhenAdded(requested = false, sectionBuild = true, chatCount = 1)

  test "a section's only chat added later is selected":
    check activatesWhenAdded(requested = false, sectionBuild = false, chatCount = 1)

  test "a requested chat is selected":
    check activatesWhenAdded(requested = true, sectionBuild = false, chatCount = 3)

  test "a thread target outlives the build's chats being added":
    var pending = ChatNavigation(chatId: "saved", threadId: "thread-1", messageId: "reply-1")
    check not activatesWhenAdded(requested = false, sectionBuild = true, chatCount = 1)

    let navigation = pending.resolveInitialNavigation(["general", "saved"], "general")

    check navigation.chatId == "saved"
    check navigation.threadId == "thread-1"
    check navigation.messageId == "reply-1"
