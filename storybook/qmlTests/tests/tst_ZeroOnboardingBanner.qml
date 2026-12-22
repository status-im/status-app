import QtQuick
import QtTest

import shared.panels

import mainui

Item {
    id: root
    width: 900
    height: 300

    Component {
        id: passwordBannerComponent
        ZeroOnboardingBanner {
            width: root.width
        }
    }

    Component {
        id: termsBannerComponent
        TermsOfUseBanner {
            width: root.width
        }
    }

    SignalSpy {
        id: spy
    }

    TestCase {
        name: "ZeroOnboardingBanner"
        when: windowShown

        function cleanup() {
            spy.target = null
            spy.clear()
        }

        function createBanner(component) {
            const banner = createTemporaryObject(component, root)
            verify(!!banner)
            banner.show()
            tryCompare(banner, "visible", true)
            return banner
        }

        function test_passwordBannerContent() {
            const banner = createBanner(passwordBannerComponent)
            compare(banner.type, ModuleWarning.Warning)
            compare(findChild(banner, "bannerText").visible, false)

            const setPassword = findChild(banner, "setPasswordButton")
            compare(setPassword.text, qsTr("Set password"))
            compare(setPassword.icon.name, "password")
            compare(findChild(banner, "orText").text, qsTr("or"))
            const createOrLogin = findChild(banner, "createOrLoginButton")
            compare(createOrLogin.text, qsTr("Create / Log in"))
            compare(createOrLogin.icon.name, "profile/contacts")
            verify(setPassword.mapToItem(banner, 0, 0).x < createOrLogin.mapToItem(banner, 0, 0).x)
        }

        // The border encloses the padding: no style inset draws it over the text
        function test_buttonBorderEnclosesThePadding_data() {
            return [
                { tag: "set password", banner: passwordBannerComponent, button: "setPasswordButton" },
                { tag: "create or log in", banner: passwordBannerComponent, button: "createOrLoginButton" },
                { tag: "ok", banner: termsBannerComponent, button: "okButton" },
            ]
        }
        function test_buttonBorderEnclosesThePadding(data) {
            const button = findChild(createBanner(data.banner), data.button)
            compare(button.background.y, 0)
            compare(button.background.height, button.height)
            verify(button.contentItem.y >= button.topPadding)
        }

        // Closing leaves no expand button: the profile button's dot takes over
        function test_passwordBannerCloses() {
            const banner = createBanner(passwordBannerComponent)
            compare(banner.collapsible, false)
            spy.target = banner
            spy.signalName = "closeClicked"
            mouseClick(findChild(banner, "closeButton"))
            compare(spy.count, 1)
            compare(banner.collapsed, false)
        }

        function test_passwordBannerButtons_data() {
            return [
                { tag: "set password", button: "setPasswordButton", signal: "setPasswordRequested" },
                { tag: "create or log in", button: "createOrLoginButton", signal: "createOrLoginRequested" },
            ]
        }
        function test_passwordBannerButtons(data) {
            const banner = createBanner(passwordBannerComponent)
            spy.target = banner
            spy.signalName = data.signal
            mouseClick(findChild(banner, data.button))
            compare(spy.count, 1)
        }

        function test_termsBannerContent() {
            const banner = createBanner(termsBannerComponent)
            compare(banner.type, ModuleWarning.Success)
            compare(banner.closeBtnVisible, false)
            compare(banner.collapsible, false)
            compare(findChild(banner, "closeButton").visible, false)
            compare(findChild(banner, "actionButton").visible, false)
            const termsText = findChild(banner, "termsText")
            const text = termsText.text
            verify(text.startsWith(qsTr("By using Status you accept the")))
            verify(text.includes(">" + qsTr("Terms of Use") + "</a>"))
            verify(text.includes(">" + qsTr("Privacy Policy") + "</a>"))
            verify(!text.includes("<style"))
        }

        // "Ok" follows the text instead of sitting at the banner's right edge
        function test_termsBannerOkAfterText() {
            const banner = createBanner(termsBannerComponent)
            const termsText = findChild(banner, "termsText")
            const ok = findChild(banner, "okButton")
            compare(ok.text, qsTr("Ok"))
            const textEnd = termsText.mapToItem(banner, termsText.width, 0).x
            const okStart = ok.mapToItem(banner, 0, 0).x
            verify(okStart >= textEnd)
            verify(okStart - textEnd <= 16)
        }

        // One line keeps the standard banner height
        function test_bannersKeepStandardHeightOnWideScreen_data() {
            return [
                { tag: "password 900", component: passwordBannerComponent, width: 900 },
                { tag: "terms 900", component: termsBannerComponent, width: 900 },
                { tag: "terms 1200", component: termsBannerComponent, width: 1200 },
            ]
        }
        function test_bannersKeepStandardHeightOnWideScreen(data) {
            const banner = createTemporaryObject(data.component, root, { width: data.width })
            banner.show()
            tryCompare(banner, "visible", true)
            tryCompare(banner, "height", 32)
            const termsText = findChild(banner, "termsText")
            if (termsText)
                compare(termsText.lineCount, 1)
        }

        function phoneWidths() {
            return [{ tag: "360", width: 360 }, { tag: "393", width: 393 }, { tag: "412", width: 412 }]
        }

        function narrowWidths() {
            return phoneWidths().concat([{ tag: "240", width: 240 }])
        }

        function rightEdge(item, banner) {
            return item.mapToItem(banner, item.width, 0).x
        }

        // "Ok" is the only way to dismiss it, and the links must stay readable
        function test_termsBannerFitsPhoneWidth_data() { return narrowWidths() }
        function test_termsBannerFitsPhoneWidth(data) {
            const banner = createTemporaryObject(termsBannerComponent, root, { width: data.width, extraInnerLeftMargin: 0 })
            banner.show()
            tryCompare(banner, "visible", true)
            const termsText = findChild(banner, "termsText")
            const ok = findChild(banner, "okButton")
            // Padded above and below once the show animation is over
            tryVerify(() => {
                const top = termsText.mapToItem(banner, 0, 0).y
                return top >= 4 && top + termsText.height <= banner.height - 4
            })

            verify(termsText.mapToItem(banner, 0, 0).x >= 0)
            verify(rightEdge(termsText, banner) <= ok.mapToItem(banner, 0, 0).x)
            verify(rightEdge(ok, banner) <= banner.width)
            verify(!termsText.truncated)
            const textTop = termsText.mapToItem(banner, 0, 0).y
            verify(textTop >= 0 && textTop + termsText.height <= banner.height)
        }

        function test_passwordBannerFitsPhoneWidth_data() { return phoneWidths() }
        function test_passwordBannerFitsPhoneWidth(data) {
            const banner = createTemporaryObject(passwordBannerComponent, root, { width: data.width, extraInnerLeftMargin: 0 })
            banner.show()
            tryCompare(banner, "visible", true)
            const setPassword = findChild(banner, "setPasswordButton")
            const createOrLogin = findChild(banner, "createOrLoginButton")
            const close = findChild(banner, "closeButton")

            verify(setPassword.mapToItem(banner, 0, 0).x >= 0)
            verify(rightEdge(createOrLogin, banner) <= close.mapToItem(banner, 0, 0).x)
        }

        function test_termsBannerOk() {
            const banner = createBanner(termsBannerComponent)
            spy.target = banner
            spy.signalName = "acceptRequested"
            mouseClick(findChild(banner, "okButton"))
            compare(spy.count, 1)
        }

        function test_termsBannerLinks_data() {
            return [
                { tag: "terms", link: "#terms", signal: "termsOfUseRequested" },
                { tag: "privacy", link: "#privacy", signal: "privacyPolicyRequested" },
            ]
        }
        function test_termsBannerLinks(data) {
            const banner = createBanner(termsBannerComponent)
            spy.target = banner
            spy.signalName = data.signal
            banner.linkActivated(data.link)
            compare(spy.count, 1)
        }
    }
}
