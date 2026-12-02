from .base_locators import BaseLocators, object_name_pred


class AppLocators(BaseLocators):
    # Any main-app section, in portrait or landscape; Welcome and login have neither.
    MAIN_APP_ANY = BaseLocators.xpath(
        f"//*[{object_name_pred('StatusSectionLayout')} or {object_name_pred('-navbar')}"
        f" or {object_name_pred('homeContainer')}]"
    )

    # Left primary navigation (visible when not on Home)
    LEFT_NAV_ANY = BaseLocators.object_name_contains("-navbar")

    LEFT_NAV_HOME = BaseLocators.object_name_contains("Home Page-navbar")
    LEFT_NAV_WALLET = BaseLocators.object_name_contains("Wallet-navbar")
    LEFT_NAV_MARKET = BaseLocators.object_name_contains("Market-navbar")
    LEFT_NAV_MESSAGES = BaseLocators.object_name_contains("Messages-navbar")
    LEFT_NAV_COMMUNITIES = BaseLocators.object_name_contains("Communities Portal-navbar")
    LEFT_NAV_BROWSER = BaseLocators.object_name_contains("Browser-navbar")

    # Home dock (visible only on Home)
    HOME_DOCK_CONTAINER = BaseLocators.object_name_contains("homeContainer.homeDock")
    DOCK_WALLET = BaseLocators.accessibility_id("Wallet")
    DOCK_MESSAGES = BaseLocators.accessibility_id("Messages")
    DOCK_COMMUNITIES = BaseLocators.accessibility_id("Communities Portal")
    DOCK_MARKET = BaseLocators.accessibility_id("Market")
    DOCK_SETTINGS = BaseLocators.accessibility_id("Settings")

    # Fallback: Settings tile on the shell grid (visible on Home)
    HOME_GRID_SETTINGS = BaseLocators.object_name_contains("homeContainer.homeGrid")

    # Profile menu
    PROFILE_NAV_BUTTON = BaseLocators.object_name_contains("statusProfileNavBarTabButton")
    COPY_PROFILE_LINK_ACTION = BaseLocators.object_name_contains("userStatusCopyLinkAction")
    SHARE_PROFILE_ACTION = BaseLocators.object_name_contains("userStatusShareProfileAction")
    SETTINGS_ACTION = BaseLocators.object_name_contains("userStatusSettingsAction")
    SIGN_OUT_ACTION = BaseLocators.object_name_contains("userStatusSignOutAction")
    # Only a profile whose password the app generated (zero onboarding) has these two.
    SET_PASSWORD_ACTION = BaseLocators.object_name_contains("userStatusSetPasswordAction")
    CREATE_OR_LOGIN_ACTION = BaseLocators.object_name_contains("userStatusCreateOrLoginAction")
    # The profile sheet's QML type name; there is no 'ProfileMenu' objectName.
    PROFILE_MENU_CONTAINER = BaseLocators.object_name_contains("UserStatusContextMenu")

    # Global banners (GlobalBanner.qml). One place shows one banner at a time.
    # The "Secure your recovery phrase" banner: its text is not in the
    # accessibility tree; its "Back up now" button is, and no other banner has one.
    BACKUP_RECOVERY_PHRASE_BANNER = BaseLocators.label_exact("Back up now")
    # A banner the user can close ("Internet connection lost", the recovery
    # phrase banner). A collapsible banner's button is "Collapse warning".
    CLOSABLE_BANNER = BaseLocators.label_exact("Close warning")

    # Toolbar
    TOOLBAR_BACK_BUTTON = BaseLocators.tid("toolBarBackButton")

    # Toast notifications
    TOAST_MESSAGE = BaseLocators.id("QGuiApplication.mainWindow.statusToastMessage")
    ANY_TOAST = BaseLocators.object_name_contains("statusToastMessage")
