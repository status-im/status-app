import QtQuick
import QtTest

import AppLayouts.Browser.popups

Item {
    id: root

    width: 400
    height: 800

    Component {
        id: menuComponent

        MobileSettingsMenu {
            incognitoMode: false
            supportsIncognito: false
            supportsZoom: false
            zoomFactor: 1
            supportsFind: false
        }
    }

    TestCase {
        name: "MobileSettingsMenu"
        when: windowShown

        function openMenu() {
            const menu = createTemporaryObject(menuComponent, root)
            menu.open()
            tryCompare(menu, "opened", true)
            return menu
        }

        function test_rowsThatDoNotFitScrollInsteadOfLeavingTheSheet() {
            const menu = openMenu()
            const rows = findChild(menu.contentItem, "menuRows")
            menu.height = rows.implicitHeight / 2
            tryVerify(() => menu.contentItem.height < rows.implicitHeight)
            compare(rows.height, rows.implicitHeight)
            compare(menu.contentItem.contentHeight, rows.implicitHeight)
        }

        function test_savingAFileIsOfferedOnlyForAnOpenedFile() {
            const menu = openMenu()
            const item = findChild(menu.contentItem, "saveFileItem")
            verify(!!item)
            verify(!item.visible)

            menu.canSaveFile = true
            verify(item.visible)
            tryVerify(() => item.height > 0)
            waitForRendering(item)
            const spy = createTemporaryQmlObject("import QtTest; SignalSpy {}", root)
            spy.target = menu
            spy.signalName = "saveFileRequested"
            mouseClick(item)
            compare(spy.count, 1)
            tryCompare(menu, "opened", false)
        }

        function rowByTitle(menu, title) {
            const rows = findChild(menu.contentItem, "menuRows")
            verify(!!rows, "menu rows")
            for (let i = 0; i < rows.children.length; ++i) {
                const child = rows.children[i]
                if (child && child.title === title)
                    return child
            }
            return null
        }

        function clickRow(menu, title, signalName) {
            const item = rowByTitle(menu, title)
            verify(!!item, title)
            verify(item.visible)
            tryVerify(() => item.height > 0)
            waitForRendering(item)
            const spy = createTemporaryQmlObject("import QtTest; SignalSpy {}", root)
            spy.target = menu
            spy.signalName = signalName
            mouseClick(item)
            compare(spy.count, 1)
            tryCompare(menu, "opened", false)
        }

        function test_clearSiteDataHiddenUntilTheBackendSupportsIt() {
            const menu = openMenu()
            const item = rowByTitle(menu, qsTr("Clear site data"))
            verify(!!item)
            verify(!item.visible)

            menu.clearSiteDataSupported = true
            clickRow(menu, qsTr("Clear site data"), "clearSiteData")
        }

        function test_clearBrowsingData() {
            clickRow(openMenu(), qsTr("Clear browsing data"), "clearBrowsingData")
        }

        function test_forceReload() {
            clickRow(openMenu(), qsTr("Force reload"), "forceReload")
        }
    }
}
