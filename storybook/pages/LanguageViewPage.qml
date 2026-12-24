import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

import StatusQ

import AppLayouts.stores as AppLayoutStores
import AppLayouts.Profile.views

import Storybook

import utils

SplitView {
    id: root

    Logs { id: logs }

    Component.onCompleted: LanguageService.userUID = "0xdeadbeef"

    SplitView {
        orientation: Qt.Vertical
        SplitView.fillWidth: true

        LanguageView {
            SplitView.fillWidth: true
            SplitView.fillHeight: true
            contentWidth: parent.width - 150

            // translation language
            availableLanguages: ["de", "cs", "en", "en_CA", "en_US", "ko", "ar", "fr", "fr_CA", "pt_BR", "pt", "uk", "ja", "el", "be", "bg", "kk", "ro", "ru", "sr", "sr_Latn", "pl", "it"]
            currentLanguage: "en"

            onChangeLanguageRequested: function(newLanguageCode) {
                logs.logEvent("onChangeLanguageRequested", ["newLanguageCode"], arguments)
                currentLanguage = newLanguageCode
            }

            // spellcheck
            spellCheckEnabled: LanguageService.spellCheckEnabled
            spellCheckSkipCapitalizedWords: LanguageService.spellCheckSkipCapitalizedWords
            availableSpellcheckLanguages: LanguageService.availableSpellcheckLanguages
            activeSpellcheckLanguages: LanguageService.activeSpellcheckLanguages

            onSpellCheckEnabledChangeRequested: function(enabled) {
                logs.logEvent("onSpellCheckEnabledChangeRequested", ["enabled"], arguments)
                LanguageService.spellCheckEnabled = enabled
            }
            onSpellCheckSkipCapitalizedWordsChangeRequested: function (enabled) {
                logs.logEvent("onSpellCheckSkipCapitalizedWordsChangeRequested", ["enabled"], arguments)
                LanguageService.spellCheckSkipCapitalizedWords = enabled
            }
            onEnableSpellcheckLanguageRequested: function(code, enabled) {
                logs.logEvent("onEnableSpellcheckLanguageRequested", ["code", "enabled"], arguments)
                LanguageService.toggleSpellcheckLanguage(code, enabled)
            }

            currentCurrency: "USD"
            currenciesModel: ListModel {
                ListElement {
                    key: "usd"
                    shortName: "USD"
                    name: qsTr("US Dollars")
                    symbol: "$"
                    category: ""
                    imageSource: ""
                    emoji: "🇺🇸"
                    selected: false
                    isToken: false
                }

                ListElement {
                    key: "gbp"
                    shortName: "GBP"
                    name: qsTr("British Pound")
                    symbol: "£"
                    category: ""
                    imageSource: ""
                    emoji: "🇬🇧"
                    selected: false
                    isToken: false
                }

                ListElement {
                    key: "eur"
                    shortName: "EUR"
                    name: qsTr("Euros")
                    symbol: "€"
                    category: ""
                    imageSource: ""
                    emoji: "🇪🇺"
                    selected: true
                    isToken: false
                }
            }
            onChangeCurrencyRequested: function(newCurrency) {
                logs.logEvent("onChangeCurrencyRequested", ["newCurrency"], arguments)
                currentCurrency = newCurrency
            }
        }

        LogsAndControlsPanel {
            id: logsAndControlsPanel

            SplitView.minimumHeight: 100
            SplitView.preferredHeight: 200

            logsView.logText: logs.logText

            Label {
                text: "Spellcheck dicts dir: '%1'".arg(LanguageService.spellCheckDictsDir)
            }
        }
    }
}

// category: Components
// status: good
// https://www.figma.com/file/idUoxN7OIW2Jpp3PMJ1Rl8/%E2%9A%99%EF%B8%8F-Settings-%7C-Desktop?node-id=701%3A74776
// https://www.figma.com/file/idUoxN7OIW2Jpp3PMJ1Rl8/%E2%9A%99%EF%B8%8F-Settings-%7C-Desktop?node-id=1592%3A112840
// https://www.figma.com/file/idUoxN7OIW2Jpp3PMJ1Rl8/%E2%9A%99%EF%B8%8F-Settings-%7C-Desktop?node-id=701%3A75345
