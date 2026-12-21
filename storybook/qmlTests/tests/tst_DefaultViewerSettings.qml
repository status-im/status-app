import QtQuick
import QtTest

import AppLayouts.Profile.views.browser

import utils

Item {
    id: root

    width: 600
    height: 400

    Component {
        id: settingsComponent

        DefaultViewerSettings {
            property var platform: []
            property int resets: 0
            property int reads: 0

            width: 600
            typesFn: () => { reads++; return platform }
            resetFn: () => { resets++; platform = []; return true }
        }
    }

    Component {
        id: platformSettingsComponent

        DefaultViewerSettings {}
    }

    Component {
        id: signalSpy
        SignalSpy {}
    }

    TestCase {
        name: "DefaultViewerSettings"
        when: windowShown

        function makeSettings(props) {
            return createTemporaryObject(settingsComponent, root, props ?? {})
        }

        // The desktop opens no type by default and has nothing to reset.
        function test_thePlatformIsReachedAndListsNothingHere() {
            const settings = createTemporaryObject(platformSettingsComponent, root)
            compare(settings.typesFn(), [])
            compare(settings.resetFn(), true)
            compare(settings.types, [])
        }

        function test_theSwitchShowsAndChangesTheUsersChoice() {
            const settings = makeSettings({ suggested: false })
            const toggled = createTemporaryObject(signalSpy, root, { target: settings, signalName: "suggestedToggled" })
            const toggle = findChild(settings, "suggestDefaultViewerSwitch")
            verify(!toggle.checked)
            mouseClick(toggle)
            compare(toggled.count, 1)
            compare(toggled.signalArguments[0][0], true)
        }

        function typeItems(settings) {
            const items = []
            const walk = item => {
                if (item.objectName === "defaultViewerTypeItem")
                    items.push(item)
                for (const child of item.children)
                    walk(child)
            }
            walk(settings)
            return items
        }

        function test_theSwitchSaysWhatItSuggests() {
            const settings = makeSettings()
            const toggle = findChild(settings, "suggestDefaultViewerSwitch")
            verify(toggle.checked)
            let item = toggle.parent
            while (item && item.title === undefined)
                item = item.parent
            compare(item.title, "Suggest Status as the default app for files opened from outside Status")
        }

        function test_noSectionWhileStatusOpensNoType() {
            const settings = makeSettings()
            verify(!findChild(settings, "defaultViewerTypesHeader").visible)
            compare(typeItems(settings).length, 0)
        }

        function test_listsEachFormatStatusOpensOnceUnderTheSection() {
            const settings = makeSettings({ platform: ["application/pdf", "audio/mpeg", "audio/mp3"] })
            const header = findChild(settings, "defaultViewerTypesHeader")
            verify(header.visible)
            compare(header.text, "Status is the default app for")
            compare(typeItems(settings).map(item => item.title), ["PDFs", "MP3 audio"])
        }

        function test_namesBitmapsAndJsonLikeTheirSiblings() {
            const settings = makeSettings({ platform: ["application/json", "image/x-ms-bmp", "image/bmp"] })
            compare(typeItems(settings).map(item => item.title), ["JSON files", "BMP images"])
        }

        function test_oneButtonUnderTheListClearsEveryFormat() {
            const settings = makeSettings({ platform: ["application/pdf", "image/png"] })
            for (const item of typeItems(settings))
                compare(findChild(item, "clearDefaultViewerButton"), null)
            const button = findChild(settings, "clearDefaultViewerButton")
            verify(button.visible)
            compare(button.Accessible.name, "Stop opening all these files with Status")
            compare(button.parent, findChild(settings, "defaultViewerTypesHeader").parent)
            verify(findChild(settings, "defaultViewerResetNote").visible)
            mouseClick(button)
            compare(settings.resets, 0)
            confirmReset(settings)
            compare(settings.resets, 1)
            compare(settings.types, [])
            verify(!findChild(settings, "defaultViewerTypesHeader").visible)
            verify(!button.visible)
            verify(!findChild(settings, "defaultViewerResetNote").visible)
        }

        function test_theButtonWorksWithoutAPointer() {
            const settings = makeSettings({ platform: ["application/pdf"] })
            findChild(settings, "clearDefaultViewerButton").Accessible.pressAction()
            confirmReset(settings)
            compare(settings.resets, 1)
        }

        function confirmReset(settings) {
            const dialog = findChild(settings, "confirmDefaultViewerResetDialog")
            tryVerify(() => dialog.opened)
            mouseClick(findChild(dialog, "confirmDefaultViewerResetButton"))
            tryVerify(() => !dialog.visible)
        }

        function test_theResetAsksFirst() {
            const settings = makeSettings({ platform: ["application/pdf", "image/png"] })
            mouseClick(findChild(settings, "clearDefaultViewerButton"))
            const dialog = findChild(settings, "confirmDefaultViewerResetDialog")
            tryVerify(() => dialog.opened)
            compare(dialog.title, "Clear Status as the default app?")
            compare(findChild(dialog, "confirmDefaultViewerResetButton").text, "Clear")
            mouseClick(findChild(dialog, "confirmationDialogCancelButton"))
            tryVerify(() => !dialog.visible)
            compare(settings.resets, 0)
            compare(settings.types, ["application/pdf", "image/png"])
        }

        function test_noResetButtonWhileStatusOpensNoType() {
            const settings = makeSettings()
            verify(!findChild(settings, "clearDefaultViewerButton").visible)
        }

        function test_comingBackToTheAppDoesNotAskThePlatformAgain() {
            const settings = makeSettings()
            const reads = settings.reads
            settings.applicationActivated()
            compare(settings.reads, reads)
        }

        function test_comingBackFromStopReadsTheTypesAgain() {
            const settings = makeSettings({ platform: ["image/png"] })
            mouseClick(findChild(settings, "clearDefaultViewerButton"))
            confirmReset(settings)
            settings.platform = ["text/plain"]
            settings.applicationActivated()
            compare(settings.types, ["text/plain"])
            const reads = settings.reads
            settings.applicationActivated()
            compare(settings.reads, reads)
        }

        function test_showingThePageReadsTheTypesAgain() {
            const settings = makeSettings()
            settings.visible = false
            settings.platform = ["text/plain"]
            settings.visible = true
            compare(settings.types, ["text/plain"])
        }

        function test_readsTheTypesAgainOnRefresh() {
            const settings = makeSettings()
            settings.platform = ["text/plain"]
            settings.refresh()
            compare(typeItems(settings).map(item => item.title), ["text files"])
        }
    }
}
