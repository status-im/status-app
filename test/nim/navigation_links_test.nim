import std/[json, sequtils, strutils]
import unittest
import results
import app/global/app_sections_config
import app/core/custom_urls/deep_link

# First path segments already taken by share links and internal links.
const ReservedNames = ["u", "c", "cc", "m", "p", "g", "cr", "b", "wc",
  "thread-notification", "share-intake"]

proc checkLink(url: string, kind: NavigationLinkKind, target = "", subPath = "") =
  let parsed = parseNavigationLink(url)
  checkpoint url
  require parsed.isSome
  check parsed.get.kind == kind
  check parsed.get.target == target
  check parsed.get.subPath == subPath

suite "navigation links":
  test "main navigation links open their sections":
    checkLink("status-app://home-page", NavigationLinkKind.Section, HOMEPAGE_SECTION_ID)
    checkLink("status-app://wallet", NavigationLinkKind.Section, WALLET_SECTION_ID)
    checkLink("status-app://market", NavigationLinkKind.Section, MARKET_SECTION_ID)
    checkLink("status-app://browser", NavigationLinkKind.Section, BROWSER_SECTION_ID)
    checkLink("status-app://communities-portal", NavigationLinkKind.Section,
      COMMUNITIESPORTAL_SECTION_ID)
    checkLink("status-app://settings", NavigationLinkKind.Section, SETTINGS_SECTION_ID)

  test "links used by notifications keep working":
    checkLink("status-app://chats", NavigationLinkKind.Chats)
    checkLink("status-app://ac", NavigationLinkKind.ActivityCenter)
    checkLink("status-app://contact-requests", NavigationLinkKind.ContactRequests)

  test "feature links resolve to actions":
    checkLink("status-app://profile", NavigationLinkKind.Action, NavigationActionProfile)
    checkLink("status-app://send", NavigationLinkKind.Action, NavigationActionSend)
    checkLink("status-app://swap", NavigationLinkKind.Action, NavigationActionSwap)
    checkLink("status-app://buy", NavigationLinkKind.Action, NavigationActionBuy)
    checkLink("status-app://receive", NavigationLinkKind.Action, NavigationActionReceive)

  test "settings links carry the subsection":
    for key in ["profile", "password", "keycard", "notifications"]:
      checkLink("status-app://settings/" & key, NavigationLinkKind.Section,
        SETTINGS_SECTION_ID, subPath = key)

  test "matching ignores case":
    checkLink("status-app://Home-Page", NavigationLinkKind.Section, HOMEPAGE_SECTION_ID)
    checkLink("STATUS-APP://WALLET", NavigationLinkKind.Section, WALLET_SECTION_ID)
    checkLink("status-app://Settings/Keycard", NavigationLinkKind.Section,
      SETTINGS_SECTION_ID, subPath = "keycard")

  test "surrounding noise is ignored":
    checkLink("  status-app://wallet\n", NavigationLinkKind.Section, WALLET_SECTION_ID)
    checkLink("status-app://wallet/", NavigationLinkKind.Section, WALLET_SECTION_ID)
    checkLink("status-app://send?to=0xabc", NavigationLinkKind.Action, NavigationActionSend)
    checkLink("status-app://send#fragment", NavigationLinkKind.Action, NavigationActionSend)
    checkLink("status-app://settings/keycard/?x=1", NavigationLinkKind.Section,
      SETTINGS_SECTION_ID, subPath = "keycard")

  test "unknown destinations are rejected":
    for url in ["status-app://", "status-app://nowhere", "status-app://homepage",
        "status-app://profileSettings", "status-app://wallet/send", "wallet", ""]:
      checkpoint url
      check parseNavigationLink(url).isNone

  test "every link also works in its web form":
    for prefix in ["https://status.app/", "http://status.app/", "HTTPS://Status.App/"]:
      for entry in NavigationLinks:
        checkLink(prefix & entry.name, entry.kind, entry.target)
      checkLink(prefix & "settings/keycard", NavigationLinkKind.Section,
        SETTINGS_SECTION_ID, subPath = "keycard")
      checkLink(prefix & "wallet/?utm=1#top", NavigationLinkKind.Section, WALLET_SECTION_ID)

  test "other hosts and schemes are rejected":
    for url in ["https://status.app", "https://status.app/", "https://status.app.evil.com/wallet",
        "https://evil.com/?next=https://status.app/wallet", "https://www.status.app/wallet",
        "https://status.app:443/wallet", "ftp://status.app/wallet", "status-app:/wallet"]:
      checkpoint url
      check parseNavigationLink(url).isNone

  test "share links are not navigation links":
    for url in ["status-app://c/data#key", "status-app://cc/uuid#key", "status-app://u#key",
        "status-app://m/chat?message-id=1", "status-app://p/chat", "status-app://g/?a2=group",
        "status-app://thread-notification?chatId=a&threadId=b&messageId=c",
        "status-app://share-intake", "https://status.app/c/data#key",
        "https://status.app/cc/uuid#key", "https://status.app/u#key",
        "https://status.app/m/chat?message-id=1"]:
      checkpoint url
      check parseNavigationLink(url).isNone

  test "public names are unique, lowercase with dashes and not reserved":
    let names = NavigationLinks.mapIt(it.name)
    check names.deduplicate().len == names.len
    for name in names:
      checkpoint name
      check name.len > 0
      check name.allCharsInSet({'a'..'z', '-'})
      check name[0] != '-' and name[^1] != '-'
      check name notin ReservedNames

  test "Android opens the web form of every link in the app":
    const manifest = staticRead("../../mobile/android/qt6/AndroidManifest.xml")
    for entry in NavigationLinks:
      checkpoint entry.name
      check manifest.contains(
        "android:scheme=\"https\" android:host=\"status.app\" android:path=\"/" & entry.name & "\"")
      if entry.hasSubPaths:
        check manifest.contains(
          "android:scheme=\"https\" android:host=\"status.app\" android:pathPrefix=\"/" &
          entry.name & "/\"")

  test "the UI gets every link with its kind and target":
    let links = parseJson(navigationLinksJson())
    check links.len == NavigationLinks.len
    for i, entry in NavigationLinks:
      checkpoint entry.name
      check links[i]["name"].getStr == entry.name
      check links[i]["kind"].getStr == $entry.kind
      check links[i]["target"].getStr == entry.target
      check links[i]["hasSubPaths"].getBool == entry.hasSubPaths

  test "the kind names the UI matches on stay the same":
    check $NavigationLinkKind.Section == "Section"
    check $NavigationLinkKind.Chats == "Chats"
    check $NavigationLinkKind.ActivityCenter == "ActivityCenter"
    check $NavigationLinkKind.ContactRequests == "ContactRequests"
    check $NavigationLinkKind.Action == "Action"
    # a new kind also needs handling in NavigationLinksAdaptor.qml
    check NavigationLinkKind.high == NavigationLinkKind.Action

  test "published names never disappear":
    let names = NavigationLinks.mapIt(it.name)
    for name in ["home-page", "wallet", "market", "browser", "communities-portal",
        "settings", "chats", "ac", "contact-requests", "profile", "send", "swap", "buy",
        "receive"]:
      checkpoint name
      check name in names
