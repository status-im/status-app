import unittest
import app/global/app_sections_config
import app/core/custom_urls/deep_link

const Forms = ["status-app://", "https://status.app/", "http://status.app/"]

proc kindOf(url: string): DeepLinkKind =
  classifyDeepLink(url).kind

suite "deep link classification":
  test "share links are recognised in every form and resolved in the web form":
    for (path, kind) in [
        ("u/data#key", DeepLinkKind.Shared),
        ("u#zQ3shKey", DeepLinkKind.Shared),
        ("c/data#key", DeepLinkKind.Shared),
        ("c#zQ3shKey", DeepLinkKind.Shared),
        ("cc/data#key", DeepLinkKind.Shared),
        ("m/chat-id?message-id=0xabc", DeepLinkKind.Message)]:
      for form in Forms:
        let link = classifyDeepLink(form & path)
        checkpoint form & path
        check link.kind == kind
        check link.url == "https://status.app/" & path

  test "case of the shared data is kept":
    check classifyDeepLink("status-app://c/AbCd#zQ3shXY").url == "https://status.app/c/AbCd#zQ3shXY"

  test "thread links win over their parent route":
    for path in ["cc/data?thread-id=t#key", "p/?thread-id=t", "g/?a2=group&thread-id=t"]:
      for form in Forms:
        let link = classifyDeepLink(form & path)
        checkpoint form & path
        check link.kind == DeepLinkKind.Thread
        check link.url == "https://status.app/" & path

  test "chat links carry the chat id":
    for form in Forms:
      let oneToOne = classifyDeepLink(form & "p/0x04abc?x=1")
      check oneToOne.kind == DeepLinkKind.OneToOneChat
      check oneToOne.chatId == "0x04abc"

      let group = classifyDeepLink(form & "g/?a=x&a2=group-id&a1=name")
      check group.kind == DeepLinkKind.GroupChat
      check group.chatId == "group-id"

  test "the join request link of a notification carries the community id":
    for form in Forms:
      let link = classifyDeepLink(form & "cr/0x02abc")
      checkpoint form
      check link.kind == DeepLinkKind.CommunityRequests
      check link.communityId == "0x02abc"

  test "the notification thread link stays as received":
    let url = "status-app://thread-notification?chatId=chat-id&threadId=thread-id&messageId=message-id"
    let link = classifyDeepLink(url)
    check link.kind == DeepLinkKind.ThreadNotification
    check link.url == url
    check kindOf("https://status.app/thread-notification?chatId=a") == DeepLinkKind.WebPage

  test "navigation links are recognised in every form":
    for form in Forms:
      let link = classifyDeepLink(form & "settings/keycard")
      check link.kind == DeepLinkKind.Navigation
      check link.navigation.target == SETTINGS_SECTION_ID
      check link.navigation.subPath == "keycard"
      check kindOf(form & "wallet") == DeepLinkKind.Navigation
      check kindOf(form & "ac") == DeepLinkKind.Navigation

  test "WalletConnect links are recognised":
    check kindOf("status-app://wc?uri=wc:abc@2") == DeepLinkKind.WalletConnect
    check kindOf("https://status.app/wc?uri=wc:abc@2") == DeepLinkKind.WalletConnect

  test "status-app links with no destination are unknown":
    for url in ["status-app://", "status-app://nowhere", "status-app://wallet/send",
        "status-app://p/", "status-app://g/?a=x", "status-app://cr/", "status-app://b/x",
        "status-app:wallet", "status-app:/wallet"]:
      checkpoint url
      check kindOf(url) == DeepLinkKind.Unknown

  test "other status.app addresses are web pages":
    for url in ["https://status.app/help/wallet", "https://status.app/", "https://status.app",
        "https://status.app/blog", "https://www.status.app/c/data#key",
        "http://status.app/p/", "https://status.app/wallet/send"]:
      checkpoint url
      check kindOf(url) == DeepLinkKind.WebPage
    check classifyDeepLink("http://status.app/blog").url == "http://status.app/blog"

  test "anything else is external":
    for url in ["https://example.com/c/data#key", "https://status.app.evil.com/wallet",
        "mailto:someone@example.com", "ftp://status.app/wallet", ""]:
      checkpoint url
      check kindOf(url) == DeepLinkKind.External

  test "surrounding whitespace is ignored":
    check kindOf("  status-app://chats\n") == DeepLinkKind.Navigation

suite "links that only navigate":
  test "message and navigation links are never unfurled":
    for url in ["https://status.app/m/chat?message-id=1", "http://status.app/m/chat?message-id=1",
        "status-app://m/chat?message-id=1", "https://status.app/wallet",
        "status-app://settings/keycard"]:
      checkpoint url
      check isNavigationalLink(url)

  test "links with a preview are left alone":
    for url in ["https://status.app/c/data#key", "https://status.app/cc/data#key",
        "https://status.app/u#key", "https://status.app/cc/data?thread-id=t#key",
        "https://status.app/help/wallet", "https://example.com/m/x"]:
      checkpoint url
      check not isNavigationalLink(url)
