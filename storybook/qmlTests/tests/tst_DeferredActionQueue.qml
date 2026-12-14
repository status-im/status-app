import QtQuick
import QtTest

import mainui

Item {
    id: root

    Component {
        id: queueComponent

        DeferredActionQueue {}
    }

    QtObject {
        id: overlay

        property int openPopups: 0
    }

    Component {
        id: boundQueueComponent

        DeferredActionQueue {
            busy: overlay.openPopups > 0
        }
    }

    TestCase {
        name: "DeferredActionQueue"

        function init() {
            overlay.openPopups = 0
        }

        function createQueue(blocked) {
            return createTemporaryObject(queueComponent, root, { blocked })
        }

        function unblock(queue) {
            queue.blocked = false
            wait(0) // Process the deferred drain.
        }

        function test_runsImmediatelyWhenUnblocked() {
            const queue = createQueue(false)
            const calls = []
            queue.schedule("a", () => calls.push("a"))
            compare(calls, ["a"])
            compare(queue.pendingCount, 0)
        }

        function test_sameKeyRunsEachTimeWhenUnblocked() {
            const queue = createQueue(false)
            const calls = []
            queue.schedule("a", () => calls.push("a1"))
            queue.schedule("a", () => calls.push("a2"))
            compare(calls, ["a1", "a2"])
        }

        function test_busyDoesNotDelayUnblockedActions() {
            const queue = createQueue(false)
            queue.busy = true
            const calls = []
            queue.schedule("a", () => calls.push("a"))
            compare(calls, ["a"])
        }

        function test_idleOnlyActionWaitsAndCoalescesWhileBusy() {
            const queue = createQueue(false)
            queue.busy = true
            const calls = []
            queue.schedule("backup", () => calls.push("first"), true)
            queue.schedule("backup", () => calls.push("second"), true)
            compare(calls, [])
            compare(queue.pendingCount, 1)

            queue.blocked = true
            queue.busy = false
            tryVerify(() => JSON.stringify(calls) === JSON.stringify([]), 1000, JSON.stringify(calls))

            unblock(queue)
            compare(calls, ["second"])
            compare(queue.pendingCount, 0)
        }

        function test_holdsWhileBlockedAndRunsInOrderOnUnblock() {
            const queue = createQueue(true)
            const calls = []
            queue.schedule("a", () => calls.push("a"))
            queue.schedule("b", () => calls.push("b"))
            compare(calls, [])
            compare(queue.pendingCount, 2)

            unblock(queue)
            compare(calls, ["a", "b"])
            compare(queue.pendingCount, 0)
        }

        function test_rescheduledKeyReplacesActionAndKeepsPlace() {
            const queue = createQueue(true)
            const calls = []
            queue.schedule("a", () => calls.push("a1"))
            queue.schedule("b", () => calls.push("b"))
            queue.schedule("a", () => calls.push("a2"))
            compare(queue.pendingCount, 2)

            unblock(queue)
            compare(calls, ["a2", "b"])
        }

        function test_actionReblockingKeepsRestHeld() {
            const queue = createQueue(true)
            const calls = []
            queue.schedule("a", () => { calls.push("a"); queue.blocked = true })
            queue.schedule("b", () => calls.push("b"))

            unblock(queue)
            compare(calls, ["a"])
            compare(queue.pendingCount, 1)

            unblock(queue)
            compare(calls, ["a", "b"])
        }

        function test_heldActionsRunOneAtATimeWhileBusy() {
            const queue = createQueue(true)
            const calls = []
            queue.schedule("a", () => { calls.push("a"); queue.busy = true })
            queue.schedule("b", () => { calls.push("b"); queue.busy = true })
            queue.schedule("c", () => calls.push("c"))

            unblock(queue)
            compare(calls, ["a"])
            compare(queue.pendingCount, 2)

            queue.busy = false

            tryVerify(() => JSON.stringify(calls) === JSON.stringify(["a", "b"]), 1000, JSON.stringify(calls))

            queue.busy = false

            tryVerify(() => JSON.stringify(calls) === JSON.stringify(["a", "b", "c"]), 1000, JSON.stringify(calls))
            compare(queue.pendingCount, 0)
        }

        function test_heldActionsWaitForBusyToClearOnUnblock() {
            const queue = createQueue(true)
            queue.busy = true
            const calls = []
            queue.schedule("a", () => calls.push("a"))

            unblock(queue)
            compare(calls, [])

            queue.busy = false

            tryVerify(() => JSON.stringify(calls) === JSON.stringify(["a"]), 1000, JSON.stringify(calls))
        }

        function test_aheadActionRunsBeforeHeldActions() {
            const queue = createQueue(false)
            queue.busy = true
            const calls = []
            queue.schedule("backup", () => { calls.push("backup"); queue.busy = true }, true)
            queue.schedule("push", () => { calls.push("push"); queue.busy = true }, true, true)
            compare(queue.pendingCount, 2)

            queue.busy = false

            tryVerify(() => JSON.stringify(calls) === JSON.stringify(["push"]), 1000, JSON.stringify(calls))

            queue.busy = false

            tryVerify(() => JSON.stringify(calls) === JSON.stringify(["push", "backup"]), 1000, JSON.stringify(calls))
        }

        function test_aheadRescheduleMovesHeldKeyToFront() {
            const queue = createQueue(true)
            const calls = []
            queue.schedule("backup", () => calls.push("backup"))
            queue.schedule("push", () => calls.push("push1"))
            queue.schedule("push", () => calls.push("push2"), false, true)
            compare(queue.pendingCount, 2)

            unblock(queue)
            compare(calls, ["push2", "backup"])
        }

        function test_aheadRunsImmediatelyWhenIdle() {
            const queue = createQueue(false)
            const calls = []
            queue.schedule("push", () => calls.push("push"), true, true)
            compare(calls, ["push"])
            compare(queue.pendingCount, 0)
        }

        function test_actionOpeningPopupHoldsTheNextWhenBusyIsBound() {
            overlay.openPopups = 1
            const queue = createTemporaryObject(boundQueueComponent, root)
            const calls = []
            queue.schedule("push", () => { calls.push("push"); ++overlay.openPopups }, true)
            queue.schedule("backup", () => { calls.push("backup"); ++overlay.openPopups }, true)
            compare(queue.pendingCount, 2)

            overlay.openPopups = 0
            tryCompare(queue, "pendingCount", 1)
            compare(calls, ["push"])
            verify(queue.busy)

            overlay.openPopups = 0
            tryCompare(queue, "pendingCount", 0)
            compare(calls, ["push", "backup"])
        }

        function test_idleActionScheduledBeforeDeferredDrainKeepsOrder() {
            const queue = createQueue(false)
            queue.busy = true
            const calls = []
            queue.schedule("push", () => calls.push("push"), true)
            queue.busy = false
            queue.schedule("backup", () => calls.push("backup"), true)
            compare(calls, [])
            tryVerify(() => JSON.stringify(calls) === JSON.stringify(["push", "backup"]), 1000, JSON.stringify(calls))
        }

        function test_unblockDrainsOnNextEventLoopTurn() {
            const queue = createQueue(true)
            const calls = []
            queue.schedule("a", () => calls.push("a"))

            queue.blocked = false
            compare(calls, [])
            tryVerify(() => JSON.stringify(calls) === JSON.stringify(["a"]), 1000, JSON.stringify(calls))
        }

        function test_failingActionDoesNotStallTheRest() {
            const queue = createQueue(true)
            const calls = []
            queue.schedule("a", () => { throw new Error("boom") })
            queue.schedule("b", () => calls.push("b"))

            ignoreWarning(/DeferredActionQueue: action a failed:.*boom/)
            unblock(queue)
            compare(calls, ["b"])
            compare(queue.pendingCount, 0)
        }

        function test_actionSchedulingDuringDrainRunsNested() {
            const queue = createQueue(true)
            const calls = []
            queue.schedule("a", () => {
                calls.push("a")
                queue.schedule("c", () => calls.push("c"))
            })
            queue.schedule("b", () => calls.push("b"))

            unblock(queue)
            compare(calls, ["a", "c", "b"])
        }
    }
}
