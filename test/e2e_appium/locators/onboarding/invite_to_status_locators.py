from ..base_locators import BaseLocators


class InviteToStatusLocators(BaseLocators):
    """Locators for the 'Invite to Status' share dialog (InviteToStatusDialog)."""

    DIALOG_ID = "InviteToStatusDialog"
    DIALOG = BaseLocators.object_name_contains(DIALOG_ID)
    TITLE = BaseLocators.label_exact("Invite to Status")
    CLOSE_BUTTON = BaseLocators.tid("headerActionsCloseButton")