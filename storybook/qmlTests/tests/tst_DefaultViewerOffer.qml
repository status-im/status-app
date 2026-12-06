import QtQuick
import QtTest

import AppLayouts.Browser

Item {
    id: root

    Component {
        id: offerComponent

        DefaultViewerOffer {
            // What the platform says about a type, else about every type.
            property var platform: ({})
            property string platformAll: "none"
            property bool wanted: true
            property var offers: []
            property var neverAskedFormats: []
            property string postponedRelease: ""
            property var confirmations: []

            appVersion: "2.40.1"

            fileTypeFn: file => ({ pdf: "application/pdf", png: "image/png", mp3: "audio/mpeg",
                                   html: "text/html" })[file.split(".").pop()] ?? ""
            defaultViewerFn: type => platform[type] ?? platformAll
            offerFn: type => { offers = offers.concat([type]); return true }
            suggestedFn: () => wanted
            neverAskedFn: () => neverAskedFormats
            neverAskFn: format => { neverAskedFormats = neverAskedFormats.concat([format]) }
            postponedReleaseFn: () => postponedRelease
            postponeFn: release => { postponedRelease = release }
            onConfirmed: typeName => { confirmations = confirmations.concat([typeName]) }
        }
    }

    Component {
        id: platformOfferComponent

        DefaultViewerOffer {}
    }

    TestCase {
        name: "DefaultViewerOffer"

        function makeOffer(props) {
            return createTemporaryObject(offerComponent, root, props ?? {})
        }

        // The desktop has no default viewer to offer.
        function test_thePlatformIsReachedAndOffersNothingHere() {
            const offer = createTemporaryObject(platformOfferComponent, root)
            compare(offer.defaultViewerFn("application/pdf"), "")
            compare(offer.offerFn("application/pdf"), false)
            compare(offer.fileTypeFn("file:///tmp/report.pdf"), "")
            compare(offer.suggestedFn(), true)
        }

        function test_offeredWhileAFileShowsAndAndroidAsksEachTime() {
            const offer = makeOffer({ openedFile: "content://media/doc/report.pdf" })
            verify(offer.shown)
            compare(offer.typeName, "PDFs")
        }

        // When the system shows nothing, the user can choose again.
        function test_anOfferTheSystemDidNotShowKeepsTheBanner() {
            const offer = makeOffer({ openedFile: "content://media/doc/report.pdf" })
            offer.offerFn = type => false
            offer.accept()
            verify(offer.shown)
        }

        function test_offeredForEveryTypeStatusClaims() {
            const offer = makeOffer({ openedFile: "content://media/doc/photo.png" })
            verify(offer.shown)
            compare(offer.typeName, "PNG images")
            offer.openedFile = "content://media/doc/song.mp3"
            verify(offer.shown)
            compare(offer.typeName, "MP3 audio")
        }

        function test_notOfferedForATypeStatusDoesNotClaim() {
            const offer = makeOffer({ openedFile: "content://media/doc/page.html" })
            verify(!offer.shown)
            compare(offer.typeName, "")
        }

        function test_offeredWhenATabStartsShowingAFile() {
            const offer = makeOffer({ openedFile: "" })
            offer.openedFile = "content://media/doc/report.pdf"
            verify(offer.shown)
        }

        function test_notOfferedWithoutAnOpenedFile() {
            const offer = makeOffer({ openedFile: "" })
            verify(!offer.shown)
        }

        function test_notOfferedOnceStatusOpensTheType() {
            const offer = makeOffer({ platformAll: "self", openedFile: "content://media/doc/report.pdf" })
            verify(!offer.shown)
        }

        function test_notOfferedWhereThePlatformCannotTell() {
            const offer = makeOffer({ platformAll: "", openedFile: "content://media/doc/report.pdf" })
            verify(!offer.shown)
        }

        // The user chose that app for the type after Status was installed.
        function test_notOfferedWhenAnotherAppOpensTheType() {
            const offer = makeOffer({ platformAll: "other:Drive", openedFile: "content://media/doc/report.pdf" })
            verify(!offer.shown)
        }

        function test_notOfferedWhenTheUserTurnedItOff() {
            const offer = makeOffer({ wanted: false, openedFile: "content://media/doc/report.pdf" })
            verify(!offer.shown)
        }

        function test_neverAskHidesTheOfferForThatTypeOnlyAndTellsTheHost() {
            const offer = makeOffer({ openedFile: "content://media/doc/report.pdf" })
            offer.neverAsk()
            verify(!offer.shown)
            compare(offer.neverAskedFormats, ["application/pdf"])
            verify(offer.suggestedFn())
            offer.openedFile = "content://media/doc/photo.png"
            verify(offer.shown)
            offer.openedFile = "content://media/doc/report.pdf"
            verify(!offer.shown)
        }

        function test_neverAskedTypeStaysHiddenInALaterRun() {
            const offer = makeOffer({ neverAskedFormats: ["application/pdf"],
                                      openedFile: "content://media/doc/report.pdf" })
            verify(!offer.shown)
        }

        // audio/mp3 and audio/mpeg are one format to the user.
        function test_neverAskCoversEverySpellingOfTheFormat() {
            const offer = makeOffer({ neverAskedFormats: ["audio/mpeg"] })
            offer.fileTypeFn = file => "audio/mp3"
            offer.openedFile = "content://media/doc/song.mp3"
            compare(offer.typeName, "MP3 audio")
            verify(!offer.shown)
        }

        function test_laterHidesTheOfferForEveryTypeAndTellsTheHostTheRelease() {
            const offer = makeOffer({ openedFile: "content://media/doc/report.pdf" })
            offer.postpone()
            verify(!offer.shown)
            compare(offer.postponedRelease, "2.40")
            compare(offer.neverAskedFormats, [])
            offer.openedFile = "content://media/doc/photo.png"
            verify(!offer.shown)
        }

        function test_laterHoldsThroughPatchReleases() {
            const offer = makeOffer({ postponedRelease: "2.40", appVersion: "2.40.3",
                                      openedFile: "content://media/doc/report.pdf" })
            verify(!offer.shown)
        }

        function test_offeredAgainAfterAMajorUpgrade() {
            const offer = makeOffer({ postponedRelease: "2.39", appVersion: "2.40.0",
                                      openedFile: "content://media/doc/report.pdf" })
            verify(offer.shown)
        }

        // A build whose version names no release cannot tell an upgrade.
        function test_laterHoldsForTheRunWhenTheVersionNamesNoRelease() {
            const offer = makeOffer({ appVersion: "abc1234", openedFile: "content://media/doc/report.pdf" })
            offer.postpone()
            verify(!offer.shown)
            compare(offer.postponedRelease, "")
            offer.refresh()
            verify(!offer.shown)
        }

        function test_readsTheUsersChoiceAgainOnRefresh() {
            const offer = makeOffer({ wanted: false, openedFile: "content://media/doc/report.pdf" })
            offer.wanted = true
            offer.refresh()
            verify(offer.shown)
        }

        function test_acceptingAsksTheSystemAboutTheTypeAndHidesItsOffer() {
            const offer = makeOffer({ openedFile: "content://media/doc/report.pdf" })
            offer.accept()
            compare(offer.offers, ["application/pdf"])
            verify(!offer.shown)
            compare(offer.neverAskedFormats, [])
            compare(offer.postponedRelease, "")
        }

        function test_stillOffersAnotherTypeAfterAnAnswer() {
            const offer = makeOffer({ openedFile: "content://media/doc/report.pdf" })
            offer.accept()
            offer.openedFile = "content://media/doc/photo.png"
            verify(offer.shown)
        }

        function test_confirmsOnceWhenStatusOpensTheTypeAfterTheOffer() {
            const offer = makeOffer({ openedFile: "content://media/doc/report.pdf" })
            offer.accept()
            compare(offer.confirmations, [])
            offer.platformAll = "self"
            offer.refresh()
            compare(offer.confirmations, ["PDFs"])
            verify(!offer.shown)
            offer.refresh()
            compare(offer.confirmations, ["PDFs"])
        }

        function test_noConfirmationWhenTheUserPickedNoApp() {
            const offer = makeOffer({ openedFile: "content://media/doc/report.pdf" })
            offer.accept()
            offer.refresh()
            compare(offer.confirmations, [])
        }

        function test_noConfirmationWhenStatusAlreadyOpenedTheType() {
            const offer = makeOffer({ platformAll: "self", openedFile: "content://media/doc/report.pdf" })
            offer.refresh()
            compare(offer.confirmations, [])
        }

        function test_noConfirmationForATypeItDidNotAskAbout() {
            const offer = makeOffer({ openedFile: "content://media/doc/report.pdf" })
            offer.accept()
            offer.platform = { "image/png": "self" }
            offer.openedFile = "content://media/doc/photo.png"
            compare(offer.confirmations, [])
        }

        function test_asksThePlatformAboutTheShownType() {
            const offer = makeOffer({ platform: { "application/pdf": "self" },
                                      openedFile: "content://media/doc/report.pdf" })
            verify(!offer.shown)
            offer.openedFile = "content://media/doc/photo.png"
            verify(offer.shown)
        }
    }
}
