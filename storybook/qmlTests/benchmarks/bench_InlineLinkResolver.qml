import QtQuick
import QtQml.Models
import QtTest

import StatusQ.Components
import AppLayouts.Chat.controls
import utils

// Includes deferred resolution: each iteration settles updates for 200 messages.
// Domain reads are mocked and counted; this measures resolver CPU, not DB latency.
Item {
    id: root
    width: 800
    height: 800
    property int revision: 0
    property int reads: 0
    readonly property string url: "https://status.app/c#community"
    property string variant: ""

    ListModel {
        id: previews
        dynamicRoles: true
        Component.onCompleted: append({url: root.url, previewType: Constants.LinkPreviewType.StatusCommunity,
                                       statusCommunityPreview: {displayName: "Status"}, statusCommunityPreviewIcon: {url: ""}})
    }
    Instantiator {
        id: messages
        model: 0
        delegate: InlineLinkResolver {
            messageDetails: StatusMessageDetails {
                unparsedText: root.variant === "plain" ? "Hello team" : "Before " + root.url + " after"
            }
            previewModel: root.variant === "preview" ? previews : null
            revision: root.revision
            parseLink: url => ({url, kind: "community", communityId: "community"})
            resolveLink: target => {
                ++root.reads
                return {kind: "community", communityId: "community", communityName: "Status"}
            }
        }
    }
    TestCase {
        name: "BenchResolver"
        when: windowShown

        function prepare(variant) {
            messages.model = 0
            root.variant = variant
            messages.model = 200
            tryCompare(messages, "count", 200)
            tryVerify(() => {
                for (let i = 0; i < messages.count; ++i) {
                    if (!!messages.objectAt(i).links[root.url] !== (variant !== "plain"))
                        return false
                }
                return true
            })
            wait(0)
            return [{tag: variant}]
        }

        function init() { root.reads = 0 }
        function settle() { ++root.revision; wait(0); wait(0) }
        function benchmark_plain_data() { return prepare("plain") }
        function benchmark_plain() { settle() }
        function benchmark_preview_data() { return prepare("preview") }
        function benchmark_preview() { settle() }
        function benchmark_fallback_data() { return prepare("fallback") }
        function benchmark_fallback() { settle() }
        function cleanup() {
            if (root.variant !== "fallback")
                compare(root.reads, 0)
            else
                verify(root.reads >= messages.count)
        }
    }
}
