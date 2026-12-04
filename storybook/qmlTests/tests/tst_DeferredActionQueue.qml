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

        function createQueue(blocked) {
            return createTemporaryObject(queueComponent, root, { blocked })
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
            wait(0) // drain on busy change is deferred
            compare(calls, [])

            queue.blocked = false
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

            queue.blocked = false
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

            queue.blocked = false
            compare(calls, ["a2", "b"])
        }

        function test_actionReblockingKeepsRestHeld() {
            const queue = createQueue(true)
            const calls = []
            queue.schedule("a", () => { calls.push("a"); queue.blocked = true })
            queue.schedule("b", () => calls.push("b"))

            queue.blocked = false
            compare(calls, ["a"])
            compare(queue.pendingCount, 1)

            queue.blocked = false
            compare(calls, ["a", "b"])
        }

        function test_heldActionsRunOneAtATimeWhileBusy() {
            const queue = createQueue(true)
            const calls = []
            queue.schedule("a", () => { calls.push("a"); queue.busy = true })
            queue.schedule("b", () => { calls.push("b"); queue.busy = true })
            queue.schedule("c", () => calls.push("c"))

            queue.blocked = false
            compare(calls, ["a"])
            compare(queue.pendingCount, 2)

            queue.busy = false

            wait(0) // drain on busy change is deferred
            compare(calls, ["a", "b"])

            queue.busy = false

            wait(0) // drain on busy change is deferred
            compare(calls, ["a", "b", "c"])
            compare(queue.pendingCount, 0)
        }

        function test_heldActionsWaitForBusyToClearOnUnblock() {
            const queue = createQueue(true)
            queue.busy = true
            const calls = []
            queue.schedule("a", () => calls.push("a"))

            queue.blocked = false
            compare(calls, [])

            queue.busy = false

            wait(0) // drain on busy change is deferred
            compare(calls, ["a"])
        }

        function test_aheadActionRunsBeforeHeldActions() {
            const queue = createQueue(false)
            queue.busy = true
            const calls = []
            queue.schedule("backup", () => { calls.push("backup"); queue.busy = true }, true)
            queue.schedule("push", () => { calls.push("push"); queue.busy = true }, true, true)
            compare(queue.pendingCount, 2)

            queue.busy = false

            wait(0) // drain on busy change is deferred
            compare(calls, ["push"])

            queue.busy = false

            wait(0) // drain on busy change is deferred
            compare(calls, ["push", "backup"])
        }

        function test_aheadRescheduleMovesHeldKeyToFront() {
            const queue = createQueue(true)
            const calls = []
            queue.schedule("backup", () => calls.push("backup"))
            queue.schedule("push", () => calls.push("push1"))
            queue.schedule("push", () => calls.push("push2"), false, true)
            compare(queue.pendingCount, 2)

            queue.blocked = false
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
            overlay.openPopups = 0
        }

        function test_actionSchedulingDuringDrainRunsNested() {
            const queue = createQueue(true)
            const calls = []
            queue.schedule("a", () => {
                calls.push("a")
                queue.schedule("c", () => calls.push("c"))
            })
            queue.schedule("b", () => calls.push("b"))

            queue.blocked = false
            compare(calls, ["a", "c", "b"])
        }
    }
}
