import QtQuick

import QtTest

import utils
import StatusQ
import StatusQ.Core.Theme

Item {
    id: root

    readonly property string cloudinaryImage:
        "https://res.cloudinary.com/alchemyapi/image/upload/convert-png/nft"
    readonly property string cloudinaryVideo:
        "https://res.cloudinary.com/alchemyapi/video/fetch/f_png,so_0/nft.mp4"

    ListModel {
        id: activeNetworks

        ListElement { chainId: 1; layer: 1 }
        ListElement { chainId: 11155111; layer: 1 }
    }

    TestCase {
        name: "Utils_preferredOrFirstL1ChainId"

        function test_prefersAnActiveChain() {
            compare(Utils.preferredOrFirstL1ChainId(activeNetworks, 11155111), 11155111)
        }

        function test_fallsBackToTheFirstLayerOneChain() {
            compare(Utils.preferredOrFirstL1ChainId(activeNetworks, 84532), 1)
        }

        function test_prefersSepoliaWhenTestnetsAreEnabled() {
            compare(Utils.defaultSwapLaunchChainId(activeNetworks, true), 11155111)
        }

        function test_usesFirstLayerOneWhenTestnetsAreDisabled() {
            compare(Utils.defaultSwapLaunchChainId(activeNetworks, false), 1)
        }
    }

    TestCase {
        name: "Utils_resizedMediaSource"

        function test_pointsAreTurnedIntoPixels_data() {
            return [
                {tag: "grid tile", points: 150, expected: "w_300"},
                {tag: "detail view", points: 240, expected: "w_480"},
                {tag: "rounded up", points: 33.4, expected: "w_67"},
            ]
        }

        function test_pointsAreTurnedIntoPixels(data) {
            const result = Utils.resizedMediaSource(root.cloudinaryImage, data.points)
            compare(result, "https://res.cloudinary.com/alchemyapi/image/upload/"
                          + data.expected + ",c_limit,f_auto,q_auto/convert-png/nft")
        }

        function test_noWidthFallsBackToTheTileWidth() {
            // The default is a tile, so it must agree with what a tile asks for.
            compare(Utils.resizedMediaSource(root.cloudinaryImage),
                    Utils.resizedMediaSource(root.cloudinaryImage,
                                             Utils.defaultCollectibleTileWidth))
        }

        function test_videoFetchIsTransformedAheadOfTheStillFrameChain() {
            // A transformation placed before f_png,so_0 chains with it rather
            // than replacing it, which is what keeps the still frame a still.
            compare(Utils.resizedMediaSource(root.cloudinaryVideo, 240),
                    "https://res.cloudinary.com/alchemyapi/video/fetch/"
                    + "w_480,c_limit,f_auto,q_auto/f_png,so_0/nft.mp4")
        }

        function test_untouched_data() {
            return [
                {tag: "not cloudinary",
                 url: "https://i.seadn.io/s/raw/files/nft.jpg?w=1000"},
                {tag: "cloudinary, other delivery path",
                 url: "https://res.cloudinary.com/alchemyapi/raw/upload/blob"},
                {tag: "already carries a width",
                 url: "https://res.cloudinary.com/alchemyapi/image/upload/w_300,c_limit/nft"},
                {tag: "already carries a width, not first",
                 url: "https://res.cloudinary.com/alchemyapi/image/upload/c_limit,w_300/nft"},
                {tag: "local status-go media server",
                 url: "http://localhost:52286/collectibles?uid=1"},
            ]
        }

        function test_untouched(data) {
            compare(Utils.resizedMediaSource(data.url, 240), data.url)
        }

        function test_emptyStaysEmpty() {
            compare(Utils.resizedMediaSource("", 240), "")
            compare(Utils.resizedMediaSource(undefined, 240), "")
        }
    }

    TestCase {
        name: "Utils_collectibleSources"

        readonly property string thumbnail:
            "https://res.cloudinary.com/alchemyapi/image/upload/thumbnailv2/nft"
        readonly property string image:
            "https://res.cloudinary.com/alchemyapi/image/upload/convert-png/nft"

        function test_thumbnailIsPreferredOverTheImage() {
            compare(Utils.collectibleMediaSource(thumbnail, image), thumbnail)
            compare(Utils.collectibleMediaSource("", image), image)
            compare(Utils.collectibleMediaSource("", ""), "")
        }

        function test_thumbnailSourceCarriesTheHint() {
            compare(Utils.collectibleThumbnailSource(thumbnail, image, 150),
                    Utils.resizedMediaSource(thumbnail, 150))
        }

        function test_mediaSourceIsTheFallbackWithoutAHint() {
            // What the media components degrade to, so it must stay untouched.
            compare(Utils.collectibleMediaSource(thumbnail, image), thumbnail)
        }
    }

    TestCase {
        name: "Utils_isStatusDeepLink"

        function test_recognizesOnlyStatusDeepLinks_data() {
            return [
                {tag: "Status custom scheme", link: "status-app://cc/community-id", expected: true},
                {tag: "Status HTTPS link", link: "https://status.app/cc/community-id", expected: true},
                {tag: "Status HTTP link", link: "http://status.app/cc/community-id", expected: true},
                {tag: "lookalike host", link: "https://status.app.attacker.example/cc/community-id", expected: false},
                {tag: "Status host in query", link: "https://attacker.example/?next=status.app", expected: false},
                {tag: "custom scheme in query", link: "https://attacker.example/?next=status-app://cc/community-id", expected: false},
                {tag: "unsupported Status scheme", link: "ftp://status.app/cc/community-id", expected: false},
                {tag: "invalid URL", link: "status.app/cc/community-id", expected: false}
            ]
        }

        function test_recognizesOnlyStatusDeepLinks(data) {
            compare(Utils.isStatusDeepLink(data.link), data.expected)
        }
    }

    TestCase {
        name: "Utils_gifLinks"

        function test_isGifLink_data() {
            return [
                {tag: "Klipy", url: "https://static.klipy.com/ii/935d7ab9d8c6202580a668421940ec81/23/12/Baqa16H5.gif", expected: true},
                {tag: "uppercase extension", url: "https://media.example.com/animation.GIF", expected: true},
                {tag: "query string", url: "https://media.example.com/animation.gif?width=320", expected: true},
                {tag: "fragment", url: "https://media.example.com/animation.gif#preview", expected: true},
                {tag: "other image", url: "https://media.example.com/image.webp", expected: false},
                {tag: "suffix only", url: "https://media.example.com/animation.gifx", expected: false},
                {tag: "bare filename", url: "animation.gif", expected: false}
            ]
        }

        function test_isGifLink(data) {
            compare(Utils.isGifLink(data.url), data.expected)
        }

        function test_gifLinks_data() {
            return [
                {tag: "single GIF", text: "https://media.example.com/animation.gif", expected: 1},
                {tag: "spaces", text: "https://media.example.com/one.gif  https://media.example.com/two.gif", expected: 2},
                {tag: "newlines", text: "https://media.example.com/one.gif\nhttps://media.example.com/two.gif", expected: 2},
                {tag: "mixed whitespace", text: "\thttps://media.example.com/one.gif\r\n https://media.example.com/two.gif ", expected: 2},
                {tag: "non-GIF", text: "https://media.example.com/image.png", expected: 0},
                {tag: "missing", text: undefined, expected: 0}
            ]
        }

        function test_gifLinks(data) {
            compare(Utils.gifLinks(data.text).length, data.expected)
        }

        function test_isGifOnlyText_data() {
            return [
                {tag: "single GIF", text: "https://media.example.com/animation.gif", expected: true},
                {tag: "multiple GIFs", text: "https://media.example.com/one.gif\nhttps://media.example.com/two.gif", expected: true},
                {tag: "surrounding whitespace", text: "  https://media.example.com/animation.gif  ", expected: true},
                {tag: "text and GIF", text: "look at this https://media.example.com/animation.gif", expected: false},
                {tag: "empty", text: "", expected: false},
                {tag: "missing", text: undefined, expected: false},
                {tag: "non-GIF", text: "https://media.example.com/image.png", expected: false}
            ]
        }

        function test_isGifOnlyText(data) {
            compare(Utils.isGifOnlyText(data.text), data.expected)
        }
    }

    TestCase {
        name: "Utils_swapProviderDappDetails"

        function test_knownProviderIsResolvedByProcessorName() {
            const details = Utils.getSwapProviderDappDetails(Constants.swap.relayProcessorName)
            verify(!!details)
            compare(details.name, Constants.swap.relayName)
            compare(details.url, Constants.swap.relayUrl)
            compare(details.icon, Assets.png("swap/%1".arg(Constants.swap.relayIcon)))

            compare(Utils.getSwapProviderDappDetails(Constants.swap.lifiProcessorName).name, Constants.swap.lifiName)
            compare(Utils.getSwapProviderDappDetails(Constants.swap.paraswapProcessorName).name, Constants.swap.paraswapName)
        }

        function test_unknownOrEmptyProviderYieldsNothing() {
            compare(Utils.getSwapProviderDappDetails("SomethingElse"), undefined)
            compare(Utils.getSwapProviderDappDetails(""), undefined)
            compare(Utils.getSwapProviderDappDetails(undefined), undefined)
        }

        function test_swapProviderDisplayName_data() {
            return [
                { tag: "Relay", processorName: Constants.swap.relayProcessorName, expected: Constants.swap.relayName },
                { tag: "LiFi", processorName: Constants.swap.lifiProcessorName, expected: Constants.swap.lifiName },
                { tag: "Paraswap", processorName: Constants.swap.paraswapProcessorName, expected: Constants.swap.paraswapName },
                { tag: "a processor without a brand name is shown as it is", processorName: "Hop", expected: "Hop" },
                { tag: "nothing known", processorName: "", expected: "" },
            ]
        }

        function test_swapProviderDisplayName(data) {
            compare(Utils.swapProviderDisplayName(data.processorName), data.expected)
        }
    }

    TestCase {
        name: "Utils_quotedOriginalDetails"

        readonly property var original: ({
            isEdited: true,
            sticker: "sticker-url",
            messageImage: "image-1",
            albumMessageImages: ["image-1", "image-2"],
            albumImagesCount: 2
        })

        function test_imageReplyTakesTheImageAndAlbum() {
            compare(Utils.quotedOriginalDetails(original, Constants.messageContentType.imageType),
                    { edited: true, content: "image-1", albumImages: "image-1 image-2", albumImagesCount: 2 })
        }

        function test_stickerReplyTakesTheSticker() {
            compare(Utils.quotedOriginalDetails(original, Constants.messageContentType.stickerType),
                    { edited: true, content: "sticker-url", albumImages: "", albumImagesCount: 0 })
        }

        function test_textReplyTakesOnlyTheEditedState() {
            compare(Utils.quotedOriginalDetails(original, Constants.messageContentType.messageType),
                    { edited: true, content: "", albumImages: "", albumImagesCount: 0 })
        }

        // getMessageByIdAsJson gives null or false when the original is not loaded
        function test_noOriginalGivesNothing_data() {
            return [{ tag: "null", original: null }, { tag: "undefined", original: undefined },
                    { tag: "false", original: false }]
        }

        function test_noOriginalGivesNothing(data) {
            compare(Utils.quotedOriginalDetails(data.original, Constants.messageContentType.imageType),
                    { edited: false, content: "", albumImages: "", albumImagesCount: 0 })
        }
    }

    TestCase {
        name: "Utils_getImageAndCropInfoJson"

        function test_keepsFileUriAndCropRect_data() {
            return [
                { tag: "encoded at",
                  imgPath: "file:///home/jenkins/workspace/status-app/e2e/prs%402/ext/test_images/comm_banner.jpeg" },
                { tag: "encoded space",
                  imgPath: "file:///J:/Users/jenkins/my%20logo.jpeg" },
            ]
        }

        function test_keepsFileUriAndCropRect(data) {
            const parsed = JSON.parse(Utils.getImageAndCropInfoJson(data.imgPath, Qt.rect(0, 20, 1300, 1300)))
            compare(parsed.imagePath, data.imgPath)
            compare(parsed.cropRect.x, 0)
            compare(parsed.cropRect.y, 20)
            compare(parsed.cropRect.width, 1300)
            compare(parsed.cropRect.height, 1300)
        }
    }

    TestCase {
        name: "Utils_getBlackOrWhiteOn"

        function test_returnsBlackOrWhite_data() {
            return [
                { tag: "light background", background: "#ffffff", expected: "#000000" },
                { tag: "dark background", background: "#000000", expected: "#ffffff" },
                { tag: "no account", background: "transparent", expected: "#ffffff" },
            ]
        }

        // Colors the account name over the account color, see status-app#19516
        function test_returnsBlackOrWhite(data) {
            const result = Utils.getBlackOrWhiteOn(Qt.color(data.background))

            compare(result.toString(), data.expected)
        }
    }

    TestCase {
        name: "Utils_bareStatusUrls"

        function urls(text) {
            return Utils.bareStatusUrls(MarkdownUtils.toChatTextSegments(text, {}))
        }

        function test_mayContainStatusLink() {
            verify(Utils.mayContainStatusLink("See https://status.app/u#key"))
            verify(Utils.mayContainStatusLink("See HTTPS://STATUS.APP/u#key"))
            verify(Utils.mayContainStatusLink("status-app://cc/channel#community"))
            verify(!Utils.mayContainStatusLink("The status of the app"))
            verify(!Utils.mayContainStatusLink("https://example.org"))
        }

        function test_picksBareStatusLinks_data() {
            const profile = "https://status.app/u#key"
            const channel = "status-app://cc/channel#community"
            return [
                {tag: "embedded", text: "See " + profile + " now", urls: [profile]},
                {tag: "in order, each once", text: channel + " and " + profile + " " + channel,
                    urls: [channel, profile]},
                {tag: "only a link", text: " " + profile + " ", urls: [profile]},
                {tag: "labelled", text: "a [" + profile + "](" + profile + ") b", urls: []},
                {tag: "inline code", text: "a `" + profile + "` b", urls: []},
                {tag: "code block", text: "a\n```\n" + profile + "\n```", urls: []},
                {tag: "other site", text: "a https://example.org/u#key b", urls: []},
                {tag: "no links", text: "plain text", urls: []}
            ]
        }

        function test_picksBareStatusLinks(data) {
            compare(urls(data.text), data.urls)
        }

        function test_standaloneStatusUrl_data() {
            const profile = "https://status.app/u#key"
            return [
                {tag: "only the link", text: " " + profile + " ", url: profile},
                {tag: "bold", text: "**" + profile + "**", url: profile},
                {tag: "with text", text: "See " + profile, url: ""},
                {tag: "twice", text: profile + " " + profile, url: ""},
                {tag: "labelled", text: "[" + profile + "](" + profile + ")", url: ""},
                {tag: "other site", text: "https://example.org/u#key", url: ""},
                {tag: "no link", text: "plain", url: ""}
            ]
        }

        function test_standaloneStatusUrl(data) {
            compare(Utils.standaloneStatusUrl(MarkdownUtils.toChatTextSegments(data.text, {})), data.url)
        }

        function test_bareStatusUrlsKeepsLoneLink() {
            const profile = "https://status.app/u#key"
            const segments = text => MarkdownUtils.toChatTextSegments(text, {})
            compare(Utils.bareStatusUrls(segments(" " + profile + " ")), [profile])
            compare(Utils.bareStatusUrls(segments("a `" + profile + "` b")), [])
            compare(Utils.bareStatusUrls(segments("See " + profile + " " + profile)), [profile])
        }
    }

    TestCase {
        name: "Utils_minorVersion"

        function test_minorVersion_data() {
            return [
                { tag: "plain", version: "2.38.1", expected: "2.38" },
                { tag: "v prefix", version: "v2.40.0", expected: "2.40" },
                { tag: "suffix", version: "2.41.0-rc.1", expected: "2.41" },
                { tag: "empty", version: "", expected: "" },
                { tag: "garbage", version: "dev", expected: "" },
            ]
        }

        function test_minorVersion(data) {
            compare(Utils.minorVersion(data.version), data.expected)
        }

        function test_isAtLeastMinorVersion_data() {
            return [
                { tag: "equal", version: "2.38", minimum: "2.38", expected: true },
                { tag: "newer minor", version: "2.40", minimum: "2.38", expected: true },
                { tag: "newer major", version: "3.0", minimum: "2.38", expected: true },
                { tag: "older minor", version: "2.37", minimum: "2.38", expected: false },
                { tag: "malformed", version: "", minimum: "2.38", expected: false },
            ]
        }

        function test_isAtLeastMinorVersion(data) {
            compare(Utils.isAtLeastMinorVersion(data.version, data.minimum), data.expected)
        }

        function test_urlFromExplorer_data() {
            return [
                { tag: "no slash", explorerUrl: "https://etherscan.io" },
                { tag: "one slash", explorerUrl: "https://etherscan.io/" },
                { tag: "more slashes", explorerUrl: "https://etherscan.io//" }
            ]
        }

        function test_urlFromExplorer(data) {
            compare(Utils.getTxUrlFromExplorer(data.explorerUrl, "0x1"), "https://etherscan.io/tx/0x1")
            compare(Utils.getAddressUrlFromExplorer(data.explorerUrl, "0x1"), "https://etherscan.io/address/0x1")
            compare(Utils.getTokenUrlFromExplorer(data.explorerUrl, "0x1"), "https://etherscan.io/token/0x1")
            compare(Utils.getCollectibleUrlFromExplorer(data.explorerUrl, "eth", "0x1", "7"), "https://etherscan.io/nft/0x1/7")
            compare(Utils.getCollectibleUrlFromExplorer(data.explorerUrl, "oeth", "0x1", "7"), "https://etherscan.io/token/0x1?a=7")
        }

        function test_pushNotificationsPromptDue_data() {
            return [
                { tag: "first ask", seen: false, version: "2.40", expected: true },
                { tag: "first ask, unknown version", seen: false, version: "", expected: true },
                { tag: "first ask, enabled and granted", seen: false, enabled: true, granted: true, expected: false },
                { tag: "new minor", seen: true, lastShown: "2.39", version: "2.40", expected: true },
                { tag: "same minor", seen: true, lastShown: "2.40", version: "2.40", expected: false },
                { tag: "new minor, in-app on", seen: true, lastShown: "2.39", version: "2.40", enabled: true, expected: false },
                { tag: "new minor, don't ask again", seen: true, lastShown: "2.39", version: "2.40", dontAsk: true, expected: false },
                { tag: "below 2.38", seen: true, lastShown: "2.36", version: "2.37", expected: false },
                { tag: "unknown version", seen: true, lastShown: "2.39", version: "", expected: false },
            ]
        }

        function test_pushNotificationsPromptDue(data) {
            const settings = {
                enablePushNotificationsFreshInstallSeen: data.seen,
                enablePushNotificationsDontAskAgain: !!data.dontAsk,
                enablePushNotificationsLastShownVersion: data.lastShown ?? ""
            }
            compare(Utils.pushNotificationsPromptDue(settings, data.version ?? "2.40",
                                                     !!data.enabled, !!data.granted), data.expected)
        }
    }
}
