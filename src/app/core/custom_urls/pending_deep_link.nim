## Holds a link until the app can open it: the main module is loaded and the
## main UI listens for the signals a link ends in.

{.push raises: [], gcsafe.}

import results

export results

type PendingDeepLink* = object
  url: string
  mainLoaded: bool
  handlersReady: bool

func take(self: var PendingDeepLink): Opt[string] =
  if self.url.len == 0 or not (self.mainLoaded and self.handlersReady):
    return Opt.none(string)
  let url = self.url
  self.url = ""
  Opt.some(url)

func submit*(self: var PendingDeepLink, url: string): Opt[string] =
  ## The link to open now, if any; otherwise `url` waits, replacing an earlier one.
  self.url = url
  self.take()

func onMainLoaded*(self: var PendingDeepLink): Opt[string] =
  self.mainLoaded = true
  self.take()

func onHandlersReady*(self: var PendingDeepLink): Opt[string] =
  self.handlersReady = true
  self.take()
