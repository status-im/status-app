import QtQuick
import QtQuick.Layouts
import QtQml.Models

import StatusQ.Controls

// StackLayout keeps each step alive and the wizard remembers its scroll position.
// By default the dialog adapts to the current step. Set useMaximumStepHeight
// to reserve space for the tallest step within the adaptive dialog's size limit.
//
// Use nextStep() and previousStep() for linear navigation. Back appears after
// the first step. Override footerLeftButtons for custom routing or set it to null
// to hide Back. If currentIndex is bound to external state, update that state
// from the navigation buttons to preserve the binding.
//
// Migrate fixed sequences first. Supply titles, primary actions, validation
// and any reset on reuse. Use Loader for deferred or transient steps.
// Keep branching, signing and retry logic in the owning flow.
// Use a ListView step directly so it can virtualize rows within the viewport.
StatusAdaptiveDialog {
    id: root

    required property list<Item> steps
    property int currentIndex: 0
    property bool useMaximumStepHeight: false
    readonly property Item currentItem: steps[currentIndex] ?? null

    function nextStep() {
        if (currentIndex + 1 < steps.length)
            currentIndex++
    }

    function previousStep() {
        if (currentIndex > 0)
            currentIndex--
    }

    readonly property ObjectModel defaultBackButtons: ObjectModel {
        StatusBackButton {
            onClicked: root.previousStep()
        }
    }

    footerLeftButtons: currentIndex > 0 ? defaultBackButtons : null

    Binding {
        target: root.hostedItem
        property: "wizard"
        value: root
        when: !!root.hostedItem
    }

    contentComponent: Flickable {
        id: viewport

        property StatusAdaptiveWizardDialog wizard
        readonly property var offsets: []
        readonly property int requestedIndex: wizard?.currentIndex ?? 0
        readonly property Item step: wizard?.steps[stack.currentIndex] ?? null
        readonly property bool scrollsItself: step instanceof Flickable

        function stepHeight(step: Item): real {
            return Math.max(step?.implicitHeight ?? 0, (step as Flickable)?.contentHeight ?? 0)
        }

        // A list requests its natural height but owns scrolling within the capped viewport.
        implicitHeight: wizard?.useMaximumStepHeight
                        ? wizard.steps.reduce((height, item) => Math.max(height, stepHeight(item)), 0)
                        : stepHeight(step)
        contentHeight: scrollsItself ? 0 : stepHeight(step)

        onRequestedIndexChanged: {
            cancelFlick()
            // Save before changing the step, since a shorter body can clamp contentY.
            offsets[stack.currentIndex] = contentY + topMargin
            stack.currentIndex = requestedIndex
            contentY = (offsets[requestedIndex] ?? 0) - topMargin
            returnToBounds()
        }

        StackLayout {
            id: stack

            width: viewport.width
            height: viewport.scrollsItself
                    ? Math.max(0, viewport.height - viewport.topMargin - viewport.bottomMargin)
                    : viewport.contentHeight
            children: viewport.wizard?.steps ?? []
        }
    }
}
