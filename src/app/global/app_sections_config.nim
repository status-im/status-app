const CHAT_SECTION_NAME* = "Messages"
const CHAT_SECTION_ICON* = "chat"

const LOADING_SECTION_ID* = "loadingSection"
const LOADING_SECTION_NAME* = "Messages are loading..."
const LOADING_SECTION_ICON* = "loading"

const HOMEPAGE_SECTION_ID* = "homePage"
const HOMEPAGE_SECTION_NAME* = "Home Page"
const HOMEPAGE_SECTION_ICON* = "home"

const COMMUNITIESPORTAL_SECTION_ID* = "communitiesPortal"
const COMMUNITIESPORTAL_SECTION_NAME* = "Communities Portal"
const COMMUNITIESPORTAL_SECTION_ICON* = "communities"

const WALLET_SECTION_ID* = "wallet"
const WALLET_SECTION_NAME* = "Wallet"
const WALLET_SECTION_ICON* = "wallet"

const BROWSER_SECTION_ID* = "browser"
const BROWSER_SECTION_NAME* = "Browser"
const BROWSER_SECTION_ICON* = "browser"

const QR_SCANNER_SECTION_ID* = "qrScannerDialog"
const QR_SCANNER_SECTION_NAME* = "QR Scanner"
const QR_SCANNER_SECTION_ICON* = "qr-scan"

const SETTINGS_SECTION_ID* = "profileSettings"
const SETTINGS_SECTION_NAME* = "Settings"
const SETTINGS_SECTION_ICON* = "settings"

const SWAP_SECTION_ID* = "swap"
const SWAP_SECTION_NAME* = "Swap"
const SWAP_SECTION_ICON* = "swap"

const MARKET_SECTION_ID* = "market"
const MARKET_SECTION_NAME* = "Market"
const MARKET_SECTION_ICON* = "market"

# A start with no section of its own to return to opens the messenger
proc defaultsToMessenger*(savedSectionId: string, homePageEnabled: bool): bool =
  savedSectionId == "" or savedSectionId == SETTINGS_SECTION_ID or
    (savedSectionId == HOMEPAGE_SECTION_ID and not homePageEnabled)
