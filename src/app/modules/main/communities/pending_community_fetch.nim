type PendingCommunityFetch* = object
  communityId*: string
  channelUuid*: string
  communityName*: string
  messageLink*: string
  previousSectionId*: string
  requestId*: int
  active*: bool

proc beginAttempt*(fetch: var PendingCommunityFetch, requestId: int, previousSectionId: string) =
  fetch.requestId = requestId
  fetch.previousSectionId = previousSectionId
  fetch.active = true

proc matches*(fetch: PendingCommunityFetch, communityId: string, requestId: int): bool =
  fetch.active and fetch.communityId == communityId and fetch.requestId == requestId

proc markFailed*(fetch: var PendingCommunityFetch) =
  fetch.active = false

proc canRetry*(fetch: PendingCommunityFetch): bool =
  not fetch.active and fetch.communityId.len > 0

proc clear*(fetch: var PendingCommunityFetch) =
  fetch = PendingCommunityFetch()
