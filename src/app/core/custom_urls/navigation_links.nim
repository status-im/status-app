## Public names of places in the app, as in `status-app://<name>`.
## A published name is permanent: change `target`, never `name`.

{.push raises: [], gcsafe.}

import std/[json, strutils]
import results
import ../../global/app_sections_config

export results

type
  NavigationLinkKind* {.pure.} = enum
    Section ## `target` is the section id
    Chats
    ActivityCenter
    ContactRequests
    Action ## `target` is one of the NavigationAction* names

  NavigationLinkEntry* = object
    name*: string
    kind*: NavigationLinkKind
    target*: string
    hasSubPaths*: bool

  NavigationLink* = object
    kind*: NavigationLinkKind
    target*: string
    subPath*: string ## lowercase, e.g. the subsection of a settings link

const
  NavigationActionProfile* = "profile"
  NavigationActionSend* = "send"
  NavigationActionSwap* = "swap"
  NavigationActionBuy* = "buy"
  NavigationActionReceive* = "receive"

  NavigationLinks* = [
    NavigationLinkEntry(
      name: "home-page", kind: NavigationLinkKind.Section, target: HOMEPAGE_SECTION_ID
    ),
    NavigationLinkEntry(
      name: "wallet", kind: NavigationLinkKind.Section, target: WALLET_SECTION_ID
    ),
    NavigationLinkEntry(
      name: "market", kind: NavigationLinkKind.Section, target: MARKET_SECTION_ID
    ),
    NavigationLinkEntry(
      name: "browser", kind: NavigationLinkKind.Section, target: BROWSER_SECTION_ID
    ),
    NavigationLinkEntry(
      name: "communities-portal",
      kind: NavigationLinkKind.Section,
      target: COMMUNITIESPORTAL_SECTION_ID,
    ),
    NavigationLinkEntry(
      name: "settings",
      kind: NavigationLinkKind.Section,
      target: SETTINGS_SECTION_ID,
      hasSubPaths: true,
    ),
    NavigationLinkEntry(name: "chats", kind: NavigationLinkKind.Chats),
    NavigationLinkEntry(name: "ac", kind: NavigationLinkKind.ActivityCenter),
    NavigationLinkEntry(
      name: "contact-requests", kind: NavigationLinkKind.ContactRequests
    ),
    NavigationLinkEntry(
      name: "profile", kind: NavigationLinkKind.Action, target: NavigationActionProfile
    ),
    NavigationLinkEntry(
      name: "send", kind: NavigationLinkKind.Action, target: NavigationActionSend
    ),
    NavigationLinkEntry(
      name: "swap", kind: NavigationLinkKind.Action, target: NavigationActionSwap
    ),
    NavigationLinkEntry(
      name: "buy", kind: NavigationLinkKind.Action, target: NavigationActionBuy
    ),
    NavigationLinkEntry(
      name: "receive", kind: NavigationLinkKind.Action, target: NavigationActionReceive
    ),
  ]

func parseNavigationPath*(path: string): Opt[NavigationLink] =
  ## Any case matches: Qt lowercases the first segment of a custom-scheme URL.
  let
    parts = path.toLowerAscii().strip(chars = {'/'}).split('/', maxsplit = 1)
    name = parts[0]
    subPath =
      if parts.len > 1:
        parts[1].strip(chars = {'/'})
      else:
        ""

  for entry in NavigationLinks:
    if entry.name == name:
      if subPath.len > 0 and not entry.hasSubPaths:
        return Opt.none(NavigationLink)
      return Opt.some(
        NavigationLink(kind: entry.kind, target: entry.target, subPath: subPath)
      )

  Opt.none(NavigationLink)

func navigationLinksJson*(): string =
  let links = newJArray()
  for entry in NavigationLinks:
    links.add(
      %*{
        "name": entry.name,
        "kind": $entry.kind,
        "target": entry.target,
        "hasSubPaths": entry.hasSubPaths,
      }
    )
  $links
