from ..base_locators import BaseLocators


class SyncingSettingsLocators(BaseLocators):
    SETUP_SYNCING_BUTTON = BaseLocators.tid("setupSyncingStatusButton")
    SETUP_SYNCING_POPUP = BaseLocators.object_name_contains("SetupSyncingPopup")
    # Only the popup's code view has it; its error view does not.
    SYNC_CODE_COPY_BUTTON = BaseLocators.tid("syncCodeCopyButton")
