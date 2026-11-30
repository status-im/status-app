import QtQuick
import QtTest

import utils

/// A hold that ends while the app is in the background.
Item {
    id: root

    Component {
        id: policyComponent
        SectionDropPolicy {
            property int droppings: 0
            property int heldDrops: 0
            shown: false
            inBackground: false
            dropDelay: 60000
            onDropping: droppings++
            onDropHeld: heldDrops++
        }
    }

    TestCase {
        name: "ReviewDropPolicy"

        function test_aHoldEndedInTheBackgroundDoesNotBlockTheNextBackgroundDrop() {
            const policy = createTemporaryObject(policyComponent, root,
                                                 { shown: true, current: true, held: true })
            policy.shown = false
            policy.current = false
            policy.inBackground = true      // due drop is deferred: held
            compare(policy.heldDrops, 1)
            policy.held = false             // the hold ends while frozen
            policy.inBackground = false     // back, still in another section
            verify(policy.keepLoaded)

            policy.inBackground = true      // out again: nothing holds it now

            verify(!policy.keepLoaded, "an unheld section the user left is dropped on the way out")
            compare(policy.droppings, 1)
        }
    }
}
