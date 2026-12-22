# Deep links

A deep link opens a place in the app. Every link works in three forms:

- `status-app://<path>`
- `https://status.app/<path>`
- `http://status.app/<path>`

Navigation link names and Settings subsections match in any case
(`status-app://Wallet` works). Share links are case-sensitive, their first
segment included.

## Where a link can come from

| Source | Notes |
| --- | --- |
| The OS | macOS, Windows, iOS and Android register the `status-app` scheme. Linux does not; use `--uri` there |
| `--uri=<link>` | A second launch on the same data directory hands the link to the running app and exits |
| A click inside the app | Chat messages, link preview cards, the news message and its button, the QR scanner |
| A notification tap (mobile) | status-go attaches the link to the notification |

Chat messages only turn the `https://` and `http://` forms into clickable links.

A link that arrives while the app is logged out is held and opened after login,
once the main module is loaded and the main UI is there to act on it.

## Share links

These carry data and are created by "Copy link" actions or by status-go.

| Path | Opens |
| --- | --- |
| `u/<data>#<chat_key>`, `u#<chat_key>` | The 1:1 chat with a contact, otherwise the user's profile. `u#<ens_name>` is in the spec but status-go does not resolve it yet, so it cannot be opened |
| `c/<data>#<chat_key>`, `c#<chat_key>` | The community; one that is not joined opens as spectated or is fetched first |
| `cc/<data>#<chat_key>`, `cc/<channel_uuid>#<chat_key>` | The community channel |
| `m/<chat_id>?message-id=<id>` | The message in a 1:1 chat, group chat or community channel |
| `cc/…?thread-id=<id>#<chat_key>`, `p/?thread-id=<id>`, `g/?a2=<chat_id>&thread-id=<id>` | The thread |
| `p/<chat_id>` | The 1:1 chat, created if needed |
| `g/?a2=<chat_id>` | The group chat, for its members |
| `cr/<community_id>` | The community; its membership requests for those who manage members. Sent by join request notifications |
| `wc?uri=<uri>` | WalletConnect pairing |
| `thread-notification?chatId=…&threadId=…&messageId=…` | The thread of a notification. `status-app://` only |

## Navigation links

These carry no data. Their names are permanent: once published, a name keeps
opening the same place.

| Path | Opens | Not available when |
| --- | --- | --- |
| `home-page` | Home | The home page is disabled |
| `wallet` | Wallet | The wallet is disabled |
| `market` | Market | The market is disabled |
| `browser` | Browser | The browser is disabled |
| `communities-portal` | Discover Communities | |
| `chats` | Messages, on the chat list | |
| `ac` | Activity Center | |
| `contact-requests` | Activity Center, on contact requests | |
| `settings` | Settings | |
| `settings/profile` | Settings > Profile | |
| `settings/password` | Settings > Password | The profile uses a Keycard |
| `settings/keycard` | Settings > Keycard | Keycard is disabled |
| `settings/notifications` | Settings > Notifications | |
| `profile` | Your own profile popup | |
| `send` | The Send modal | The wallet is disabled |
| `swap` | The Swap modal | The wallet or swap is disabled |
| `buy` | The Buy modal | The wallet or buy is disabled |
| `receive` | The Receive modal | The wallet is disabled |

Navigation links take no parameters; a query or fragment is ignored.

## When a link cannot be opened

| Link | Result |
| --- | --- |
| A share or navigation link that does not resolve, or whose place is not available | The toast "Couldn't open this link. It may be unavailable or you may not have access." |
| A thread link that does not resolve | The toast "Couldn't open this thread. It may be unavailable or you may not have access." |
| A `settings/<key>` link with an unknown or hidden key | Settings opens on the tab it shows |
| `status-app://` with a path the app does not know | The same toast |
| Another `status.app` address, such as a help page, handed over by the OS | A tab in the in-app browser |
| The same address activated inside the app | The "Opening external link" confirmation, as for any web link |
| Any other address | Handed to the system |

## Android and iOS

Outside the app, the web form of a link opens Status only when the platform
claims its path:

- Android: `mobile/android/qt6/AndroidManifest.xml` lists the exact lowercase
  path of each navigation link. A unit test fails when a link has no entry.
- iOS: the paths are listed in the `apple-app-site-association` file of
  status.app, which lives outside this repository.

## How it is built

| Piece | Role |
| --- | --- |
| `src/app/core/custom_urls/navigation_links.nim` | The table of navigation links: public name, kind, internal target |
| `src/app/core/custom_urls/deep_link.nim` | `classifyDeepLink` decides what any link is |
| `activateStatusDeepLink` in `src/app/modules/main/module.nim` | Acts on the classified link |
| `ui/app/mainui/Handlers/NavigationActionHandler.qml` | Opens `profile`, `send`, `swap`, `buy`, `receive`, and knows when each is available |
| `linkKey` in `ui/app/AppLayouts/Profile/helpers/SettingsEntriesModel.qml` | The Settings subsections a link can open |
| `ui/app/mainui/adaptors/NavigationLinksAdaptor.qml` | Lists every navigation link with name, icon, parent and availability, for pickers |

### Adding a navigation link

1. Add a row to `NavigationLinks`. Use a lowercase name with dashes that no
   share link uses as its first segment.
2. For a new action, add it to `NavigationActionHandler`. For a new Settings
   subsection, give its entry a `linkKey`.
3. Add the path to the Android manifest.
4. Add the name to the pinned list in `test/nim/navigation_links_test.nim`
   and a row to `test/e2e/tests/critical_tests_prs/test_navigation_links.py`.
5. Add a row to the table above.

When an internal id changes, change `target` in the table and keep `name`.

## Tests

| Test | Covers |
| --- | --- |
| `test/nim/navigation_links_test.nim` | The link table, name rules, the Android manifest |
| `test/nim/deep_link_test.nim` | Classification of every kind of link |
| `test/nim/pending_deep_link_test.nim` | Holding a link until the app can open it |
| `storybook/qmlTests/tests/tst_NavigationActionHandler.qml` | Actions and their availability |
| `storybook/qmlTests/tests/tst_SettingsEntriesModel.qml` | Settings link keys |
| `storybook/qmlTests/tests/tst_NavigationLinksAdaptor.qml` | The list of places for pickers |
| `test/e2e/tests/critical_tests_prs/test_navigation_links.py` | In the running app: every navigation link |
| `test/e2e/tests/test_deep_links.py` | In the running app: the community, channel, message, join request, profile and 1:1 chat links; an unknown link; a link received while logged out |

To try a link by hand while the app runs:

```bash
make run ARGS='--uri=status-app://settings/keycard'
```
