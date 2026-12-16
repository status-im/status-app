import QtQuick
import QtTest

import AppLayouts.Communities.helpers
import shared.stores

Item {
    id: root

    Component {
        id: brokerComponent

        TransactionFeesBroker {
            id: broker

            readonly property QtObject module: QtObject {
                signal suggestedRoutesReady(string uuid, var nativeCryptoCurrency, var fiatCurrency, string costPerPath, string errCode, string errDescription)
                signal routeReviewRequired(string uuid)
            }
            property var requests: []

            communityTokensStore: CommunityTokensStore {
                readonly property QtObject communityTokensModuleInst: broker.module

                function computeAirdropFee(uuid) { broker.requests.push(uuid) }
            }
        }
    }

    Component {
        id: subscriberComponent

        AirdropFeesSubscriber {
            communityId: "community"
            contractKeysAndAmounts: [{ contractUniqueKey: "key", amount: "1" }]
            addressesToAirdrop: ["0x1"]
            feeAccountAddress: "0x2"
            enabled: true
        }
    }

    TestCase {
        name: "CommunityTransactionFeesBroker"

        property TransactionFeesBroker broker
        property AirdropFeesSubscriber subscriber

        function init() {
            broker = createTemporaryObject(brokerComponent, root)
            subscriber = createTemporaryObject(subscriberComponent, root)
            broker.registerAirdropFeesSubscriber(subscriber)
            compare(broker.requests.length, 1)
            feesReceived()
            verify(!!subscriber.airdropFeesResponse)
        }

        function feesReceived() {
            broker.module.suggestedRoutesReady(broker.requests[0], {}, {}, "", "", "")
        }

        function test_refusedRouteIsRequestedAgain() {
            broker.module.routeReviewRequired(broker.requests[0])
            compare(broker.requests.length, 2)
            compare(broker.requests[1], broker.requests[0])
            verify(!subscriber.airdropFeesResponse, "the old fees can't be signed")
            feesReceived()
            verify(!!subscriber.airdropFeesResponse)
        }

        function test_notRequestedAgainWhenNotNeeded() {
            broker.module.routeReviewRequired("another transaction")
            compare(broker.requests.length, 1)

            subscriber.enabled = false
            broker.module.routeReviewRequired(broker.requests[0])
            compare(broker.requests.length, 1)
        }
    }
}
