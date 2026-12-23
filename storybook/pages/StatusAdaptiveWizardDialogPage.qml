import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import QtQml.Models

import Storybook

import StatusQ.Core
import StatusQ.Controls
import StatusQ.Popups.Dialog

SplitView {
    id: root

    property StatusAdaptiveWizardDialog draft: null

    orientation: Qt.Vertical

    Logs { id: logs }

    PopupBackground {
        SplitView.fillWidth: true
        SplitView.fillHeight: true

        ColumnLayout {
            anchors.centerIn: parent
            width: Math.min(parent.width - 32, 400)
            spacing: 16

            StatusButton {
                Layout.alignment: Qt.AlignHCenter
                text: root.draft ? "Start over" : "Open wizard"
                onClicked: {
                    if (root.draft)
                        root.draft.destroy()
                    const start = Date.now()
                    root.draft = wizardComponent.createObject(root, {
                        logger: logs,
                        heightOption: tallestStep,
                        backOption: customBack,
                        failureOption: failFirst,
                        memberCount: longList.checked ? 40 : 3,
                        showAll: longReview.checked,
                        deferred: deferMembers.checked
                    })
                    logs.logEvent("Created wizard in %1 ms".arg(Date.now() - start))
                    root.draft.open()
                }
            }

            StatusButton {
                Layout.alignment: Qt.AlignHCenter
                visible: !!root.draft
                text: "Resume draft"
                onClicked: root.draft.open()
            }
        }
    }

    LogsAndControlsPanel {
        SplitView.preferredHeight: 300
        logsView.logText: logs.logText

        ColumnLayout {
            CheckBox {
                id: customBack
                text: "Use custom Back button"
            }
            CheckBox {
                id: tallestStep
                text: "Use tallest step height"
            }
            CheckBox {
                id: longList
                text: "Show 40 members instead of 3"
            }
            CheckBox {
                id: longReview
                text: "Show all members in review"
            }
            CheckBox {
                id: deferMembers
                text: "Create member rows on first visit"
            }
            CheckBox {
                id: failFirst
                text: "Fail the first save"
            }
        }
    }

    Component {
        id: wizardComponent

        StatusAdaptiveWizardDialog {
            id: wizard

            required property Logs logger
            required property CheckBox heightOption
            required property CheckBox backOption
            required property CheckBox failureOption

            property bool failed: false
            readonly property bool saving: currentIndex === 3

            // Snapshot the options so changing them cannot erase a saved selection.
            property int memberCount
            property bool showAll
            property bool deferred

            useMaximumStepHeight: heightOption.checked
            destroyOnClose: false
            title: ["Name your group", "Choose members", "Review group", "Saving group"][currentIndex]
            footerLeftButtons: {
                if (currentIndex === 0 || saving)
                    return null
                return backOption.checked ? backButtons : defaultBackButtons
            }
            footerRightButtons: saving ? null : nextButtons
            onOpened: logger.logEvent("%1 (%2 member rows loaded)".arg(title).arg(members.count))
            onCurrentIndexChanged: {
                if (currentIndex < 2)
                    failed = false
                if (currentIndex === 1)
                    skipMembers.checked = false
                if (currentIndex === 1 && deferred) {
                    const start = Date.now()
                    deferred = false
                    logger.logEvent("Created %1 member rows in %2 ms".arg(members.count).arg(Date.now() - start))
                }
                logger.logEvent(title)
            }
            onClosed: {
                if (saving)
                    currentIndex = 2
                logger.logEvent("Wizard closed")
            }

            ObjectModel {
                id: backButtons

                StatusButton {
                    text: wizard.currentIndex === 1 || skipMembers.checked ? "Back to name" : "Back to members"
                    onClicked: {
                        if (skipMembers.checked)
                            wizard.currentIndex = 0
                        else
                            wizard.previousStep()
                    }
                }
            }

            ObjectModel {
                id: nextButtons

                StatusButton {
                    text: wizard.currentIndex < 2 ? "Next" : wizard.failed ? "Retry" : "Save"
                    enabled: groupName.text.trim().length > 0
                    onClicked: {
                        if (wizard.currentIndex === 0 && skipMembers.checked)
                            wizard.currentIndex = 2
                        else
                            wizard.nextStep()
                    }
                }
            }

            steps: [
                ColumnLayout {
                    StatusInput {
                        id: groupName
                        Layout.fillWidth: true
                        label: "Group name"
                        placeholderText: "Enter a name to continue"
                    }
                    StatusCheckBox {
                        id: skipMembers
                        text: "Skip member selection"
                    }
                },
                ColumnLayout {
                    Repeater {
                        id: members
                        model: wizard.deferred ? 0 : wizard.memberCount

                        StatusCheckBox {
                            required property int index
                            text: "Member " + (index + 1)
                        }
                    }
                },
                ColumnLayout {
                    StatusBaseText {
                        Layout.fillWidth: true
                        wrapMode: Text.Wrap
                        textFormat: Text.PlainText
                        text: groupName.text.trim()
                    }
                    StatusBaseText {
                        Layout.fillWidth: true
                        wrapMode: Text.WordWrap
                        text: {
                            if (skipMembers.checked)
                                return "Member selection skipped"
                            const names = []
                            for (let i = 0; i < members.count; ++i) {
                                const member = members.itemAt(i) as StatusCheckBox
                                if (wizard.showAll && member)
                                    names.push(member.text + (member.checked ? " — invited" : " — not invited"))
                                else if (member?.checked)
                                    names.push(member.text)
                            }
                            return names.length ? names.join(wizard.showAll ? "\n" : ", ") : "No members selected"
                        }
                    }
                    StatusWarningBox {
                        Layout.fillWidth: true
                        visible: wizard.failed
                        text: "Save failed. Try again."
                    }
                },
                BusyIndicator {
                    running: wizard.saving && wizard.opened
                }
            ]

            Timer {
                running: wizard.saving && wizard.opened
                interval: 1500
                onTriggered: {
                    if (wizard.failureOption.checked && !wizard.failed) {
                        wizard.failed = true
                        wizard.logger.logEvent("Save failed")
                        wizard.previousStep()
                    } else {
                        wizard.logger.logEvent("Group saved (simulated)")
                        wizard.destroyOnClose = true
                        wizard.close()
                    }
                }
            }
        }
    }
}

// category: Popups
