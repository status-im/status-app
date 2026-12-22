## Decides what an incoming link is; the main module only acts on the result.

{.push raises: [], gcsafe.}

import std/strutils
import results
import ./navigation_links
import ../intake/external_intake

export navigation_links

type
  DeepLinkKind* {.pure.} = enum
    External ## not a Status link
    WebPage ## status.app address with no place in the app
    Unknown ## status-app link with no destination
    WalletConnect
    ThreadNotification
    Thread
    Message
    Navigation
    OneToOneChat
    GroupChat
    CommunityRequests ## sent by join request notifications
    Shared ## user, community or community channel

  DeepLink* = object
    kind*: DeepLinkKind
    url*: string ## `https://status.app/…` for the kinds status-go resolves
    chatId*: string
    communityId*: string
    navigation*: NavigationLink

const
  InternalScheme = "status-app:"
  InternalPrefix = InternalScheme & "//"
  WebPrefix = "https://status.app/"
  InsecureWebPrefix = "http://status.app/"
  ThreadNotificationName = "thread-notification"
  GroupChatIdParam = "a2="
  SharedPathPrefixes = ["u/", "u#", "c/", "c#", "cc/"]

func startsWithIgnoreCase(s, prefix: string): bool =
  s.len >= prefix.len and cmpIgnoreCase(s[0 ..< prefix.len], prefix) == 0

func statusPath(url: string): Opt[string] =
  for prefix in [InternalPrefix, WebPrefix, InsecureWebPrefix]:
    if url.startsWithIgnoreCase(prefix):
      return Opt.some(url[prefix.len .. ^1])
  Opt.none(string)

func valueUntilSeparator(value: string): string =
  let valueEnd = value.find({'?', '#', '&'})
  if valueEnd < 0:
    value
  else:
    value[0 ..< valueEnd]

func parseNavigationLink*(url: string): Opt[NavigationLink] =
  let path = ?statusPath(url.strip())
  parseNavigationPath(valueUntilSeparator(path))

proc classifyDeepLink*(url: string): DeepLink =
  let link = url.strip()
  if link.contains("/wc?"):
    return DeepLink(kind: DeepLinkKind.WalletConnect, url: link)

  let path = statusPath(link).valueOr:
    let kind =
      if isStatusWebUrl(link):
        DeepLinkKind.WebPage
      elif link.startsWithIgnoreCase(InternalScheme):
        DeepLinkKind.Unknown
      else:
        DeepLinkKind.External
    return DeepLink(kind: kind, url: link)

  let
    internal = link.startsWithIgnoreCase(InternalPrefix)
    name = valueUntilSeparator(path)
  if internal and name.strip(chars = {'/'}) == ThreadNotificationName:
    return DeepLink(kind: DeepLinkKind.ThreadNotification, url: link)

  let web = WebPrefix & path
  if isThreadDeepLink(web):
    return DeepLink(kind: DeepLinkKind.Thread, url: web)
  if path.startsWith("m/"):
    return DeepLink(kind: DeepLinkKind.Message, url: web)

  let navigation = parseNavigationPath(name)
  if navigation.isSome:
    return
      DeepLink(kind: DeepLinkKind.Navigation, url: link, navigation: navigation.get)

  if path.startsWith("p/"):
    let chatId = valueUntilSeparator(path["p/".len .. ^1])
    if chatId.len > 0:
      return DeepLink(kind: DeepLinkKind.OneToOneChat, url: web, chatId: chatId)
  if path.startsWith("g/"):
    let paramStart = path.find(GroupChatIdParam)
    if paramStart >= 0:
      let chatId = valueUntilSeparator(path[paramStart + GroupChatIdParam.len .. ^1])
      if chatId.len > 0:
        return DeepLink(kind: DeepLinkKind.GroupChat, url: web, chatId: chatId)
  if path.startsWith("cr/"):
    let communityId = valueUntilSeparator(path["cr/".len .. ^1])
    if communityId.len > 0:
      return DeepLink(
        kind: DeepLinkKind.CommunityRequests, url: web, communityId: communityId
      )

  for prefix in SharedPathPrefixes:
    if path.startsWith(prefix):
      return DeepLink(kind: DeepLinkKind.Shared, url: web)

  let kind = if internal: DeepLinkKind.Unknown else: DeepLinkKind.WebPage
  DeepLink(kind: kind, url: link)

proc isNavigationalLink*(url: string): bool =
  ## Links that only move around the app: shown as links, never unfurled.
  classifyDeepLink(url).kind in {DeepLinkKind.Message, DeepLinkKind.Navigation}
