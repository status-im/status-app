import QtQuick
import QtTest
import "LanguageSelectorTestUtils.js" as LanguageSelectorTestUtils
import StatusQ

import AppLayouts.Profile.views

Item {
    id: root

    width: 800
    height: 700

    Component {
        id: componentUnderTest

        LanguageView {
            width: 700
            height: 600
            contentWidth: 500

            availableLanguages: ["en", "ko", "ro", "sr", "sr_Latn", "bg", "ru", "it", "kk", "pl", "be"]
            currentLanguage: "en"
            availableSpellcheckLanguages: LanguageService.availableSpellcheckLanguages
            activeSpellcheckLanguages: LanguageService.activeSpellcheckLanguages
            onEnableSpellcheckLanguageRequested: (code, enabled) => LanguageService.toggleSpellcheckLanguage(code, enabled)
            currentCurrency: "USD"
            currenciesModel: ListModel {
                ListElement {
                    key: "usd"
                    shortName: "USD"
                    name: "US Dollars"
                    symbol: "$"
                    category: ""
                    imageSource: ""
                    selected: true
                    isToken: false
                }
            }
        }
    }

    SignalSpy {
        id: languageSpy
        signalName: "changeLanguageRequested"
    }

    SignalSpy {
        id: spellCheckSpy
        signalName: "spellCheckEnabledChangeRequested"
    }

    SignalSpy {
        id: capitalizationSpy
        signalName: "spellCheckSkipCapitalizedWordsChangeRequested"
    }

    property LanguageView controlUnderTest: null

    TestCase {
        id: testCase
        name: "LanguageView"
        when: windowShown
        property string originalUID

        function languageDelegate(dropdown, listView, code) {
            return LanguageSelectorTestUtils.languageDelegate(
                testCase, dropdown, listView, code, qsTr("Search"))
        }

        function init() {
            originalUID = LanguageService.userUID
            LanguageService.toggleSpellcheckLanguage("cs_CZ", false)
            controlUnderTest = createTemporaryObject(componentUnderTest, root)
            verify(!!controlUnderTest)
            languageSpy.target = controlUnderTest
            languageSpy.clear()
            spellCheckSpy.target = controlUnderTest
            spellCheckSpy.clear()
            capitalizationSpy.target = controlUnderTest
            capitalizationSpy.clear()
        }

        function cleanup() {
            LanguageService.userUID = originalUID
            LanguageService.toggleSpellcheckLanguage("cs_CZ", false)
            if (controlUnderTest) {
                controlUnderTest.destroy()
                controlUnderTest = null
            }
            languageSpy.clear()
        }

        function openKoreanDialog() {
            const selector = findChild(controlUnderTest, "languageViewLanguageSelector")
            verify(!!selector)
            mouseClick(selector)

            const dropdown = findChild(selector, "statusLanguageSelectorDropdown")
            verify(!!dropdown)
            tryCompare(dropdown, "opened", true)
            waitForRendering(selector)

            const listView = findChild(dropdown.contentItem, "statusLanguageSelectorListView")
            verify(!!listView)
            waitForRendering(listView)
            const item = languageDelegate(dropdown, listView, "ko")
            verify(!!item)
            mouseClick(item)

            const dialog = findChild(controlUnderTest, "ConfirmationDialog")
            verify(!!dialog)
            tryCompare(dialog, "opened", true)
            return dialog
        }

        function test_confirm_requestsLanguageChange() {
            const dialog = openKoreanDialog()
            const confirmButton = findChild(dialog, "languageViewLanguageChangeConfirmButton")
            verify(!!confirmButton)
            mouseClick(confirmButton)

            compare(languageSpy.count, 1)
            compare(languageSpy.signalArguments[0][0], "ko")
        }

        function test_spellCheckDefaultsAndToggles() {
            const enabled = findChild(controlUnderTest, "languageViewSpellCheckEnabled")
            const skip = findChild(controlUnderTest, "languageViewSpellCheckSkipCapitalizedWords")
            verify(enabled.checked)
            verify(skip.checked)
            mouseClick(skip)
            compare(capitalizationSpy.count, 1)
            compare(capitalizationSpy.signalArguments[0][0], false)
            mouseClick(enabled)
            compare(spellCheckSpy.count, 1)
            compare(spellCheckSpy.signalArguments[0][0], false)
            controlUnderTest.spellCheckEnabled = false
            verify(!skip.visible)
        }

        function test_switchingProfilesPreservesAvailableDictionaries() {
            const defaultLang = LanguageService.defaultSpellcheckLanguageCode
            LanguageService.toggleSpellcheckLanguage("cs_CZ", true)
            LanguageService.userUID = originalUID + "-other"
            verify(LanguageService.availableSpellcheckLanguages.includes(defaultLang))
            verify(LanguageService.availableSpellcheckLanguages.includes("cs_CZ"))
            verify(LanguageService.activeSpellcheckLanguages.includes(defaultLang))
            verify(!LanguageService.activeSpellcheckLanguages.includes("cs_CZ"))
            LanguageService.userUID = originalUID
            verify(LanguageService.activeSpellcheckLanguages.includes(defaultLang))
            verify(LanguageService.activeSpellcheckLanguages.includes("cs_CZ"))
        }

        function test_offeredLanguagesAreRendered() {
            const selector = findChild(controlUnderTest, "languageViewLanguageSelector")
            verify(!!selector)
            mouseClick(selector)

            const dropdown = findChild(selector, "statusLanguageSelectorDropdown")
            verify(!!dropdown)
            tryCompare(dropdown, "opened", true)
            waitForRendering(selector)

            const listView = findChild(dropdown.contentItem, "statusLanguageSelectorListView")
            verify(!!listView)
            waitForRendering(listView)
            for (const code of ["ro", "sr", "sr_Latn", "bg", "ru", "it", "kk", "pl", "be"]) {
                const item = languageDelegate(dropdown, listView, code)
                verify(!!item, code)
            }
        }

        function test_cancel_keepsCurrentLanguage() {
            const dialog = openKoreanDialog()
            dialog.close()

            compare(languageSpy.count, 0)
            compare(controlUnderTest.currentLanguage, "en")
        }
    }
}
