import AppLayouts.Communities.popups
import AppLayouts.Communities.stores as CommunitiesStores

CommunityFetchPopup {
    id: root

    required property CommunitiesStores.CommunitiesStore communitiesStore

    state: root.communitiesStore.communityFetchState
    communityName: root.communitiesStore.communityFetchName
    timeoutSeconds: root.communitiesStore.communityFetchTimeoutSeconds

    onCancelRequested: root.communitiesStore.cancelPendingCommunityFetch()
    onTimeoutRequested: root.communitiesStore.timeoutPendingCommunityFetch()
    onDismissFailedRequested: root.communitiesStore.cancelPendingCommunityFetch()
    onRetryRequested: root.communitiesStore.retryCommunityFetch()
}
