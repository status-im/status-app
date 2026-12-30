from .base_locators import BaseLocators, object_name_pred


class AppLocators(BaseLocators):
    # Any main-app section, in portrait or landscape; Welcome and login have none of these.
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
    QUIT_ACTION = BaseLocators.object_name_contains("userStatusQuitAction")
    PROFILE_DISPLAY_NAME = BaseLocators.object_name_contains("userStatusDisplayName")
    # Only a profile the app created silently (zero onboarding) has this.
    CREATE_OR_LOGIN_ACTION = BaseLocators.object_name_contains("userStatusCreateOrLoginAction")
    # The profile sheet's QML type name; there is no 'ProfileMenu' objectName.
    PROFILE_MENU_CONTAINER = BaseLocators.object_name_contains("UserStatusContextMenu")
    # Empty Messages opens this sheet; close it from the header button.
    INVITE_TO_STATUS_DIALOG = BaseLocators.object_name_contains("InviteToStatusDialog")
    INVITE_TO_STATUS_CLOSE_BUTTON = BaseLocators.xpath(
        f"//*[{object_name_pred('InviteToStatusDialog')} and "
        f"{object_name_pred('headerActionsCloseButton')}]"
    )

    # Toolbar
    TOOLBAR_BACK_BUTTON = BaseLocators.tid("toolBarBackButton")

    # Toast notifications
    TOAST_MESSAGE = BaseLocators.id("QGuiApplication.mainWindow.statusToastMessage")
    ANY_TOAST = BaseLocators.object_name_contains("statusToastMessage")
