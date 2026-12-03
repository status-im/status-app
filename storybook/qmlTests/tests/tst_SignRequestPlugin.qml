import QtQuick
import QtTest

import AppLayouts.Wallet.services.dapps
import AppLayouts.Wallet.services.dapps.plugins
import AppLayouts.Wallet.services.dapps.types

import shared.stores
import utils

Item {
    id: root

    Component {
        id: signRequestPluginComponent
        SignRequestPlugin {
            id: plugin
            property SignalSpy acceptedSpy: SignalSpy { target: plugin; signalName: "accepted" }
            property SignalSpy rejectedSpy: SignalSpy { target: plugin; signalName: "rejected" }
            property SignalSpy signCompletedSpy: SignalSpy { target: plugin; signalName: "signCompleted" }

            sdk: WalletConnectSDKBase {
                id: sdk
                enabled: true
                projectId: ""
                property bool sdkReady: true

                property var getActiveSessionsCallbacks: []
                getActiveSessions: function(callback) {
                    getActiveSessionsCallbacks.push({callback})
                }

                property var acceptSessionRequestCalls: []
                acceptSessionRequest: function(topic, id, signature) {
                    acceptSessionRequestCalls.push({topic, id, signature})
                }

                property var rejectSessionRequestCalls: []
                rejectSessionRequest: function(topic, id, error) {
                    rejectSessionRequestCalls.push({topic, id, error})
                }
            }
            store: DAppsStore {
                controller: QtObject {
                    signal signingRequested(string reason, string keyUid, string hash, string path, string address)
                    function onSigningResult(reason, signature) {}
                }
                id: dappsStore

                signal signingResult(string topic, string id, string data)

                signal estimatedTimeResponse(string topic, int timeCategory, bool success)
                signal suggestedFeesResponse(string topic, var suggestedFeesJsonObj, bool success)
                signal estimatedGasResponse(string topic, string gasEstimate, bool success)

                function hexToDec(hex) {
                    return parseInt(hex, 16)
                }

                // our buffered estimate; empty means it failed
                property string mockGasEstimate: ""
                property bool deferGasEstimate: false
                property string pendingGasEstimateTopic: ""
                property var lastGasEstimateTx: null
                function requestGasEstimate(topic, chainId, tx) {
                    lastGasEstimateTx = tx
                    if (deferGasEstimate) {
                        pendingGasEstimateTopic = topic
                        return
                    }
                    // answered asynchronously, like the real store
                    const gas = mockGasEstimate
                    Qt.callLater(() => estimatedGasResponse(topic, gas, !!gas))
                }

                function getEstimatedTime() {
                    return Constants.TransactionEstimatedTime.LessThanThreeMins
                }

                // suggested fees, in gwei; null leaves the fee request unanswered
                property var mockSuggestedFees: null
                property string feesTopic: ""
                function requestSuggestedFees(topic, chainId) {
                    feesTopic = topic
                    const fees = mockSuggestedFees
                    if (!!fees)
                        Qt.callLater(() => suggestedFeesResponse(topic, fees, true))
                }

                function convertFeesInfoToHex(feesInfoJson) {
                    const feesInfo = JSON.parse(feesInfoJson)
                    if (!feesInfo.maxFeePerGas)
                        return null
                    const toHex = (gwei) => "0x" + Math.round(gwei * 1e9).toString(16)
                    return JSON.stringify({ maxFeePerGas: toHex(feesInfo.maxFeePerGas),
                                            maxPriorityFeePerGas: toHex(feesInfo.maxPriorityFeePerGas) })
                }

                property var mockedSuggestedFees: ({
                    gasPrice: 2.0,
                    baseFee: 5.0,
                    maxPriorityFeePerGas: 2.0,
                    maxFeePerGasL: 1.0,
                    maxFeePerGasM: 1.1,
                    maxFeePerGasH: 1.2,
                    l1GasFee: 0.0,
                    eip1559Enabled: true
                })
                function getSuggestedFees() {
                    return mockedSuggestedFees
                }

                property var signMessageCalls: []
                function signMessage(topic, id, address, message) {
                    signMessageCalls.push({topic, id, address, message})
                }

                property var signMessageUnsafeCalls: []
                function signMessageUnsafe(topic, id, address, data) {
                    signMessageUnsafeCalls.push({topic, id, address, data})
                }

                property var safeSignTypedDataCalls: []
                function safeSignTypedData(topic, id, address, message, chainId, legacy) {
                    safeSignTypedDataCalls.push({topic, id, address, message, chainId, legacy})
                }

                property var signTransactionCalls: []
                function signTransaction(topic, id, address, chainId, txObj) {
                    signTransactionCalls.push({topic, id, address, chainId, txObj})
                }

                property var sendTransactionCalls: []
                function sendTransaction(topic, id, address, chainID, txObj) {
                    sendTransactionCalls.push({topic, id, address, chainID, txObj})
                }
            }
            dappsModel: ListModel {
                id: dappsModel
            }
            groupedAccountAssetsModel: ListModel {
                id: groupedAccountAssetsModel
            }
            networksModel: ListModel {
                id: networksModel
                ListElement {
                    chainId: 1
                    layer: 1
                }
            }
            accountsModel: ListModel {
                id: accountsModel
                ListElement {
                    address: "0x123"
                }
            }
            requests: SessionRequestsModel {}
            fiatSymbol: "USD"
            getFiatValue: (balance, cryptoSymbol) => {
                return parseFloat(balance)
            }
        }
    }

    TestCase {
        id: signRequestPluginTest

        property SignRequestPlugin componentUnderTest: null

        function populateDAppData(topic) {
            const dapp = {
                topic,
                name: "Example",
                url: "https://example.com",
                iconUrl: "https://example.com/icon.png",
                connectorId: 0,
                accountAddresses: [{address: "0x123"}],
                rawSessions: [{session: {topic}}]
            }
            componentUnderTest.dappsModel.append(dapp)
        }

        function executeRequest(signEvent) {
            populateDAppData(signEvent.topic)
            componentUnderTest.sdk.sessionRequestEvent(signEvent)
            // Execute the request
            const request = componentUnderTest.requests.get(0)
            if (SessionRequest.isTransactionMethod(request.requestItem.method)) {
                // executed once the gas is known
                request.requestItem.setActive()
                tryVerify(() => !!request.requestItem.gasLimit)
            }
            request.requestItem.execute()

            componentUnderTest.store.signingResult(signEvent.topic, signEvent.id, "result")
            compare(componentUnderTest.sdk.acceptSessionRequestCalls.length, 1, "Accept session request should be called")
            compare(componentUnderTest.sdk.acceptSessionRequestCalls[0].signature, "result", "Accept session request should be called with the correct signature")
            compare(componentUnderTest.sdk.acceptSessionRequestCalls[0].topic.toString(), signEvent.topic.toString(), "Accept session request should be called with the correct topic")
            compare(componentUnderTest.sdk.acceptSessionRequestCalls[0].id.toString(), signEvent.id.toString(), "Accept session request should be called with the correct id")

            compare(componentUnderTest.acceptedSpy.count, 1, "Accepted signal should be emitted") 
        }

        function init() {
            componentUnderTest = createTemporaryObject(signRequestPluginComponent, root)
        }

        function test_signMessage() {
            const signEvent = {"id":1730896110928724,"params":{"chainId":"eip155:1","request":{"method":"personal_sign","params":["0x4578616d706c652060706572736f6e616c5f7369676e60206d657373616765","0x123","Example password"]}},"topic":"43a74a4c6c71e3ab67ef80283dc43f392445642c8dce3dabe63f89ab83cfcfc3","verifyContext":{"verified":{"origin":"https://metamask.github.io/test-dapp/","validation":"UNKNOWN","verifyUrl":"https://verify.walletconnect.org"}}}
            // Case 1: DApp missing — wait for model before reject
            init()
            componentUnderTest.sdk.sessionRequestEvent(signEvent)
            compare(componentUnderTest.sdk.rejectSessionRequestCalls.length, 0)
            compare(componentUnderTest.requests.count, 0)
            populateDAppData(signEvent.topic)
            tryVerify(() => componentUnderTest.requests.count === 1)
            compare(componentUnderTest.sdk.rejectSessionRequestCalls.length, 0)

            // Case 2: DApp missing — reject after lookup timeout
            init()
            ignoreWarning(`Error finding dapp for topic ${signEvent.topic} id ${signEvent.id}`)
            componentUnderTest.dappLookupTimeoutMs = 100
            componentUnderTest.sdk.sessionRequestEvent(signEvent)
            tryVerify(() => componentUnderTest.sdk.rejectSessionRequestCalls.length === 1)

            // Case 3: DApp found
            init()
            executeRequest(signEvent)
            compare(componentUnderTest.store.signMessageCalls.length, 1, "Sign message should be called")
            componentUnderTest.sdk.sessionRequestUserAnswerResult(signEvent.topic, signEvent.id, true, null)

            const requestItem = componentUnderTest.requests.get(0).requestItem
            compare(requestItem.requestId, signEvent.id.toString(), "Request id should be set")
            compare(requestItem.topic, signEvent.topic.toString(), "Topic should be set")
            compare(requestItem.method, signEvent.params.request.method, "Method should be set")
            compare(requestItem.accountAddress, signEvent.params.request.params[1], "Account address should be set")
            compare(requestItem.chainId, signEvent.params.chainId.split(':').pop().trim(), "Chain id should be set")
            compare(requestItem.sourceId, componentUnderTest.dappsModel.get(0).connectorId, "Source id should be set")

            compare(componentUnderTest.signCompletedSpy.count, 1, "Sign completed signal should be emitted")
        }

        function test_signMessageUnsafe() {
            const signEvent = {"id":1730896224189361,"params":{"chainId":"eip155:1","request":{"method":"eth_sign","params":["0x123","0x123"]}},"topic":"43a74a4c6c71e3ab67ef80283dc43f392445642c8dce3dabe63f89ab83cfcfc3","verifyContext":{"verified":{"origin":"https://metamask.github.io/test-dapp/","validation":"UNKNOWN","verifyUrl":"https://verify.walletconnect.org"}}}

            executeRequest(signEvent)

            compare(componentUnderTest.store.signMessageUnsafeCalls.length, 1, "Sign message unsafe should be called")
            componentUnderTest.sdk.sessionRequestUserAnswerResult(signEvent.topic, signEvent.id, true, null)

            compare(componentUnderTest.signCompletedSpy.count, 1, "Sign completed signal should be emitted")
        }

        function test_safeSignTypedData() {
            const signEvent = {"id":1730896495619543,"params":{"chainId":"eip155:1","request":{"method":"eth_signTypedData_v4","params":["0x123","{\"domain\":{\"chainId\":\"1\",\"name\":\"Ether Mail\",\"verifyingContract\":\"0xCcCCccccCCCCcCCCCCCcCcCccCcCCCcCcccccccC\",\"version\":\"1\"},\"message\":{\"contents\":\"Hello, Bob!\",\"from\":{\"name\":\"Cow\",\"wallets\":[\"0xCD2a3d9F938E13CD947Ec05AbC7FE734Df8DD826\",\"0xDeaDbeefdEAdbeefdEadbEEFdeadbeEFdEaDbeeF\"]},\"to\":[{\"name\":\"Bob\",\"wallets\":[\"0xbBbBBBBbbBBBbbbBbbBbbbbBBbBbbbbBbBbbBBbB\",\"0xB0BdaBea57B0BDABeA57b0bdABEA57b0BDabEa57\",\"0xB0B0b0b0b0b0B000000000000000000000000000\"]}],\"attachment\":\"0x\"},\"primaryType\":\"Mail\",\"types\":{\"EIP712Domain\":[{\"name\":\"name\",\"type\":\"string\"},{\"name\":\"version\",\"type\":\"string\"},{\"name\":\"chainId\",\"type\":\"uint256\"},{\"name\":\"verifyingContract\",\"type\":\"address\"}],\"Group\":[{\"name\":\"name\",\"type\":\"string\"},{\"name\":\"members\",\"type\":\"Person[]\"}],\"Mail\":[{\"name\":\"from\",\"type\":\"Person\"},{\"name\":\"to\",\"type\":\"Person[]\"},{\"name\":\"contents\",\"type\":\"string\"},{\"name\":\"attachment\",\"type\":\"bytes\"}],\"Person\":[{\"name\":\"name\",\"type\":\"string\"},{\"name\":\"wallets\",\"type\":\"address[]\"}]}}"]}},"topic":"43a74a4c6c71e3ab67ef80283dc43f392445642c8dce3dabe63f89ab83cfcfc3","verifyContext":{"verified":{"origin":"https://metamask.github.io/test-dapp/","validation":"UNKNOWN","verifyUrl":"https://verify.walletconnect.org"}}}

            executeRequest(signEvent)

            compare(componentUnderTest.store.safeSignTypedDataCalls.length, 1, "Safe sign typed data should be called")
            componentUnderTest.sdk.sessionRequestUserAnswerResult(signEvent.topic, signEvent.id, true, null)

            compare(componentUnderTest.signCompletedSpy.count, 1, "Sign completed signal should be emitted")
        }

        function test_sendTransaction() {
            const signEvent = {"id":1730899979094571,"params":{"chainId":"eip155:1","request":{"method":"eth_sendTransaction","params":[{"from":"0x123","gasLimit":"0x5028","maxFeePerGas":"0x2540be400","maxPriorityFeePerGas":"0x3b9aca00","to":"0x0c54FcCd2e384b4BB6f2E405Bf5Cbc15a017AaFb","value":"0x0"}]}},"topic":"147fa9ddffcf9d782b5e002eb36b041e43a1db2bad79a598da6926105ce6680f","verifyContext":{"verified":{"origin":"https://metamask.github.io/test-dapp/","validation":"UNKNOWN","verifyUrl":"https://verify.walletconnect.org"}}}
            componentUnderTest.store.mockGasEstimate = "0x5208"

            executeRequest(signEvent)

            compare(componentUnderTest.store.sendTransactionCalls.length, 1, "Send transaction should be called")
            componentUnderTest.sdk.sessionRequestUserAnswerResult(signEvent.topic, signEvent.id, true, null)

            compare(componentUnderTest.signCompletedSpy.count, 1, "Sign completed signal should be emitted")
        }

        function sendTransactionEvent(txParams) {
            return {"id":1730899979094572,"params":{"chainId":"eip155:1","request":{"method":"eth_sendTransaction","params":[Object.assign({"from":"0x123","maxFeePerGas":"0x2540be400","maxPriorityFeePerGas":"0x3b9aca00","to":"0x0c54FcCd2e384b4BB6f2E405Bf5Cbc15a017AaFb","value":"0x0"}, txParams)]}},"topic":"247fa9ddffcf9d782b5e002eb36b041e43a1db2bad79a598da6926105ce6680f","verifyContext":{"verified":{"origin":"https://metamask.github.io/test-dapp/","validation":"UNKNOWN","verifyUrl":"https://verify.walletconnect.org"}}}
        }

        function test_sendTransactionSignsTheGasTheFeesWereShownFor_data() {
            return [
                // e.g. ETH to a new account after Glamsterdam
                { tag: "our estimate above the dApp's gas", txParams: { gasLimit: "0x5208" }, estimate: "0x34410", expected: "0x34410" },
                { tag: "the dApp's gas above our estimate", txParams: { gasLimit: "0x7a120" }, estimate: "0x5208", expected: "0x7a120" },
                { tag: "the dApp's gas as `gas`", txParams: { gas: "0x5208" }, estimate: "0x34410", expected: "0x34410" },
                { tag: "no dApp gas", txParams: {}, estimate: "0x5208", expected: "0x5208" },
            ]
        }

        // e.g. a dApp's 21000 for ETH to a new account after Glamsterdam: signing it burns the fee
        function test_dappGasIsNotSignedWhenOurEstimateFails() {
            const store = componentUnderTest.store
            store.mockGasEstimate = ""
            const signEvent = sendTransactionEvent({ gasLimit: "0x5208" })
            populateDAppData(signEvent.topic)
            componentUnderTest.sdk.sessionRequestEvent(signEvent)

            const request = componentUnderTest.requests.get(0).requestItem
            request.setActive()
            tryCompare(request, "gasEstimateFailed", true)
            compare(request.gasLimit, "", "the dApp's gas alone is not offered for signing")

            // asked again; a later answer makes the request signable
            store.mockGasEstimate = "0x34410"
            tryCompare(request, "gasLimit", "0x34410", 10000)
            compare(request.gasEstimateFailed, false)
        }

        function test_executeIsRefusedWhenOurEstimateFails() {
            componentUnderTest.store.mockGasEstimate = ""
            const signEvent = sendTransactionEvent({ gasLimit: "0x5208" })
            populateDAppData(signEvent.topic)
            componentUnderTest.sdk.sessionRequestEvent(signEvent)

            const request = componentUnderTest.requests.get(0).requestItem
            request.setActive()
            tryCompare(request, "gasEstimateFailed", true)

            request.execute()
            compare(componentUnderTest.store.sendTransactionCalls.length, 0)
        }

        function test_sendTransactionSignsTheGasTheFeesWereShownFor(data) {
            componentUnderTest.store.mockGasEstimate = data.estimate
            const signEvent = sendTransactionEvent(data.txParams)
            populateDAppData(signEvent.topic)
            componentUnderTest.sdk.sessionRequestEvent(signEvent)

            const request = componentUnderTest.requests.get(0).requestItem
            request.setActive() // as the sign modal does when it opens
            tryCompare(request, "gasLimit", data.expected)

            request.execute()
            compare(componentUnderTest.store.sendTransactionCalls.length, 1)
            const txObj = componentUnderTest.store.sendTransactionCalls[0].txObj
            compare(txObj.gas, data.expected, "the signed gas is the one the fees were shown for")
            verify(!txObj.hasOwnProperty("gasLimit"))
        }

        function test_dappGasIsNotUsedBeforeOurEstimateAnswers() {
            componentUnderTest.store.deferGasEstimate = true
            const signEvent = sendTransactionEvent({ gasLimit: "0x5208" })
            populateDAppData(signEvent.topic)
            componentUnderTest.sdk.sessionRequestEvent(signEvent)

            const request = componentUnderTest.requests.get(0).requestItem
            request.setActive() // as the sign modal does when it opens
            tryVerify(() => !!componentUnderTest.store.pendingGasEstimateTopic)
            compare(request.gasLimit, "", "no fees are shown for the dApp's gas alone")

            // estimate pending: refused
            request.execute()
            compare(componentUnderTest.store.sendTransactionCalls.length, 0)
            compare(componentUnderTest.sdk.rejectSessionRequestCalls.length, 1)
        }

        function test_estimateAnswersThenGasIsUsed() {
            componentUnderTest.store.deferGasEstimate = true
            const signEvent = sendTransactionEvent({ gasLimit: "0x5208" })
            populateDAppData(signEvent.topic)
            componentUnderTest.sdk.sessionRequestEvent(signEvent)

            const request = componentUnderTest.requests.get(0).requestItem
            request.setActive()
            tryVerify(() => !!componentUnderTest.store.pendingGasEstimateTopic)
            componentUnderTest.store.estimatedGasResponse(componentUnderTest.store.pendingGasEstimateTopic, "0x34410", true)
            tryCompare(request, "gasLimit", "0x34410")
        }

        function suggestedFees(mediumGwei) {
            return { maxFeePerGasLow: 1.0, maxFeePerGasMedium: mediumGwei, maxFeePerGasHigh: 9.0,
                     maxPriorityFeePerGas: 0.5, eip1559Enabled: true }
        }

        function test_gasIsEstimatedWithTheSignedFees() {
            const store = componentUnderTest.store
            store.mockGasEstimate = "0x5208"
            store.mockSuggestedFees = suggestedFees(2.0)
            const signEvent = sendTransactionEvent({ gasPrice: "0x3b9aca00" })
            populateDAppData(signEvent.topic)
            componentUnderTest.sdk.sessionRequestEvent(signEvent)

            const request = componentUnderTest.requests.get(0).requestItem
            request.setActive()
            // the medium fee, not the dApp's
            tryVerify(() => !!store.lastGasEstimateTx && store.lastGasEstimateTx.maxFeePerGas === "0x77359400")
            tryCompare(request, "gasLimit", "0x5208")
            compare(store.lastGasEstimateTx.maxPriorityFeePerGas, "0x1dcd6500")
            verify(!store.lastGasEstimateTx.hasOwnProperty("gasPrice"))

            request.execute()
            const txObj = store.sendTransactionCalls[0].txObj
            compare(txObj.maxFeePerGas, store.lastGasEstimateTx.maxFeePerGas)
            compare(txObj.maxPriorityFeePerGas, store.lastGasEstimateTx.maxPriorityFeePerGas)
            compare(txObj.gas, "0x5208")
        }

        // estimated at 2 gwei, then the fees rise to 3 gwei and the re-estimate is pending
        function requestReestimatingForNewFees() {
            const store = componentUnderTest.store
            store.mockGasEstimate = "0x5208"
            store.mockSuggestedFees = suggestedFees(2.0)
            const signEvent = sendTransactionEvent({})
            populateDAppData(signEvent.topic)
            componentUnderTest.sdk.sessionRequestEvent(signEvent)

            const request = componentUnderTest.requests.get(0).requestItem
            request.setActive()
            tryVerify(() => !!store.lastGasEstimateTx && store.lastGasEstimateTx.maxFeePerGas === "0x77359400")
            tryCompare(request, "gasLimit", "0x5208")

            store.deferGasEstimate = true
            store.suggestedFeesResponse(store.feesTopic, suggestedFees(3.0), true)
            tryVerify(() => store.lastGasEstimateTx.maxFeePerGas === "0xb2d05e00")
            return request
        }

        function test_gasIsReestimatedWhenTheSignedFeesChange() {
            const store = componentUnderTest.store
            const request = requestReestimatingForNewFees()
            // the old gas isn't offered for the new fees
            compare(request.gasLimit, "")

            store.estimatedGasResponse(store.pendingGasEstimateTopic, "0x6000", true)
            tryCompare(request, "gasLimit", "0x6000")
        }

        function test_failedReestimateClearsTheOldFees() {
            const store = componentUnderTest.store
            const request = requestReestimatingForNewFees()
            verify(!!request.nativeTokenMaxFees, "the last gas shows the fees while re-estimating")

            store.estimatedGasResponse(store.pendingGasEstimateTopic, "", false)
            tryCompare(request, "gasEstimateFailed", true)
            compare(request.nativeTokenMaxFees, null, "no fees for a gas we don't have")
            compare(request.gasLimit, "")
        }

        // Sign runs accept() -> execute() at once; authentication follows in the signing popup
        function test_feeChangeAfterSignKeepsTheSignedRequest() {
            const store = componentUnderTest.store
            store.mockGasEstimate = "0x5208"
            store.mockSuggestedFees = suggestedFees(2.0)
            const signEvent = sendTransactionEvent({})
            populateDAppData(signEvent.topic)
            componentUnderTest.sdk.sessionRequestEvent(signEvent)

            const request = componentUnderTest.requests.get(0).requestItem
            request.setActive()
            tryVerify(() => !!store.lastGasEstimateTx && store.lastGasEstimateTx.maxFeePerGas === "0x77359400")
            tryCompare(request, "gasLimit", "0x5208")

            request.accept()
            compare(store.sendTransactionCalls.length, 1)
            const txObj = store.sendTransactionCalls[0].txObj
            compare(txObj.gas, "0x5208")
            compare(txObj.maxFeePerGas, "0x77359400")

            store.deferGasEstimate = true
            store.suggestedFeesResponse(store.feesTopic, suggestedFees(3.0), true)
            wait(50)
            compare(componentUnderTest.sdk.rejectSessionRequestCalls.length, 0)
            compare(store.sendTransactionCalls.length, 1)
            compare(txObj.maxFeePerGas, "0x77359400", "the signed pair is fixed at Sign")
        }

        function test_oldGasIsNotSignedWhileReestimating() {
            const request = requestReestimatingForNewFees()
            request.execute()
            compare(componentUnderTest.store.sendTransactionCalls.length, 0)
        }

        function reject_sign() {
            const signEvent = {"id":1730896495619543,"params":{"chainId":"eip155:1","request":{"method":"eth_signTypedData_v4","params":["0x123","{\"domain\":{\"chainId\":\"1\",\"name\":\"Ether Mail\",\"verifyingContract\":\"0xCcCCccccCCCCcCCCCCCcCcCccCcCCCcCcccccccC\",\"version\":\"1\"},\"message\":{\"contents\":\"Hello, Bob!\",\"from\":{\"name\":\"Cow\",\"wallets\":[\"0xCD2a3d9F938E13CD947Ec05AbC7FE734Df8DD826\",\"0xDeaDbeefdEAdbeefdEadbEEFdeadbeEFdEaDbeeF\"]},\"to\":[{\"name\":\"Bob\",\"wallets\":[\"0xbBbBBBBbbBBBbbbBbbBbbbbBBbBbbbbBbBbbBBbB\",\"0xB0BdaBea57B0BDABeA57b0bdABEA57b0BDabEa57\",\"0xB0B0b0b0b0b0B000000000000000000000000000\"]}],\"attachment\":\"0x\"},\"primaryType\":\"Mail\",\"types\":{\"EIP712Domain\":[{\"name\":\"name\",\"type\":\"string\"},{\"name\":\"version\",\"type\":\"string\"},{\"name\":\"chainId\",\"type\":\"uint256\"},{\"name\":\"verifyingContract\",\"type\":\"address\"}],\"Group\":[{\"name\":\"name\",\"type\":\"string\"},{\"name\":\"members\",\"type\":\"Person[]\"}],\"Mail\":[{\"name\":\"from\",\"type\":\"Person\"},{\"name\":\"to\",\"type\":\"Person[]\"},{\"name\":\"contents\",\"type\":\"string\"},{\"name\":\"attachment\",\"type\":\"bytes\"}],\"Person\":[{\"name\":\"name\",\"type\":\"string\"},{\"name\":\"wallets\",\"type\":\"address[]\"}]}}"]}},"topic":"43a74a4c6c71e3ab67ef80283dc43f392445642c8dce3dabe63f89ab83cfcfc3","verifyContext":{"verified":{"origin":"https://metamask.github.io/test-dapp/","validation":"UNKNOWN","verifyUrl":"https://verify.walletconnect.org"}}}
            populateDAppData(signEvent.topic)
            componentUnderTest.sdk.sessionRequestEvent(signEvent)
            // Execute the request
            const request = componentUnderTest.requests.get(0)
            request.requestItem.rejected(false)

            compare(componentUnderTest.sdk.rejectSessionRequestCalls.length, 1, "Reject session request should be called")
            compare(componentUnderTest.rejectedSpy.count, 1, "Rejected signal should be emitted")
            compare(componentUnderTest.signCompletedSpy.count, 0, "Sign completed signal should not be emitted")
        }

        function test_signMessageFails() {
            const signEvent = {"id":1730896495619543,"params":{"chainId":"eip155:1","request":{"method":"eth_signTypedData_v4","params":["0x123","{\"domain\":{\"chainId\":\"1\",\"name\":\"Ether Mail\",\"verifyingContract\":\"0xCcCCccccCCCCcCCCCCCcCcCccCcCCCcCcccccccC\",\"version\":\"1\"},\"message\":{\"contents\":\"Hello, Bob!\",\"from\":{\"name\":\"Cow\",\"wallets\":[\"0xCD2a3d9F938E13CD947Ec05AbC7FE734Df8DD826\",\"0xDeaDbeefdEAdbeefdEadbEEFdeadbeEFdEaDbeeF\"]},\"to\":[{\"name\":\"Bob\",\"wallets\":[\"0xbBbBBBBbbBBBbbbBbbBbbbbBBbBbbbbBbBbbBBbB\",\"0xB0BdaBea57B0BDABeA57b0bdABEA57b0BDabEa57\",\"0xB0B0b0b0b0b0B000000000000000000000000000\"]}],\"attachment\":\"0x\"},\"primaryType\":\"Mail\",\"types\":{\"EIP712Domain\":[{\"name\":\"name\",\"type\":\"string\"},{\"name\":\"version\",\"type\":\"string\"},{\"name\":\"chainId\",\"type\":\"uint256\"},{\"name\":\"verifyingContract\",\"type\":\"address\"}],\"Group\":[{\"name\":\"name\",\"type\":\"string\"},{\"name\":\"members\",\"type\":\"Person[]\"}],\"Mail\":[{\"name\":\"from\",\"type\":\"Person\"},{\"name\":\"to\",\"type\":\"Person[]\"},{\"name\":\"contents\",\"type\":\"string\"},{\"name\":\"attachment\",\"type\":\"bytes\"}],\"Person\":[{\"name\":\"name\",\"type\":\"string\"},{\"name\":\"wallets\",\"type\":\"address[]\"}]}}"]}},"topic":"43a74a4c6c71e3ab67ef80283dc43f392445642c8dce3dabe63f89ab83cfcfc3","verifyContext":{"verified":{"origin":"https://metamask.github.io/test-dapp/","validation":"UNKNOWN","verifyUrl":"https://verify.walletconnect.org"}}}
            
            populateDAppData(signEvent.topic)
            componentUnderTest.sdk.sessionRequestEvent(signEvent)
            // Execute the request
            const request = componentUnderTest.requests.get(0)
            request.requestItem.execute()

            componentUnderTest.store.signingResult(signEvent.topic, signEvent.id, "")
            compare(componentUnderTest.sdk.rejectSessionRequestCalls.length, 1, "Reject session request should be called")
            compare(componentUnderTest.rejectedSpy.count, 1, "Rejected signal should be emitted")
            compare(componentUnderTest.signCompletedSpy.count, 0, "Sign completed signal should not be emitted")
        }
    }
}