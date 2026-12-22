import std/unittest
import app/modules/main/communities/pending_community_fetch

suite "pending community fetch":
  const messageLink = "https://status.app/m/target-channel?message-id=target-message"

  test "retry keeps the original message link and ignores results from the previous attempt":
    var pending = PendingCommunityFetch(communityId: "community", communityName: "Dream Comms",
                                        messageLink: messageLink)
    pending.beginAttempt(1, "original-section")

    pending.markFailed()
    check pending.canRetry()
    check not pending.matches("community", 1)

    pending.beginAttempt(2, "current-section")
    check not pending.matches("community", 1)
    check not pending.matches("other-community", 2)
    check pending.matches("community", 2)
    check pending.communityName == "Dream Comms"
    check pending.messageLink == messageLink
    check pending.previousSectionId == "current-section"

  test "dismissing a failed fetch clears the message link and rejects late results":
    var pending = PendingCommunityFetch(communityId: "community", communityName: "Dream Comms",
                                        messageLink: messageLink)
    pending.beginAttempt(1, "original-section")

    pending.markFailed()
    pending.clear()

    check not pending.canRetry()
    check not pending.matches("community", 1)
    check pending.communityName.len == 0
    check pending.messageLink.len == 0
