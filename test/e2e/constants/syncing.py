import re
from enum import Enum

INSTALLATION_ID_RE = re.compile(
    r'[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}'
)


class SyncingSettings(Enum):
    SYNC_A_NEW_DEVICE_INSTRUCTIONS_HEADER = 'Sync a New Device'
    SYNC_A_NEW_DEVICE_INSTRUCTIONS_SUBTITLE = 'You own your data. Sync it among your devices.'
    SYNC_CODE_IS_WRONG_TEXT = 'This does not look like a sync code'
    SYNC_SETUP_ERROR_PRIMARY = 'Failed to generate sync code'
    SYNC_SETUP_ERROR_SECONDARY = 'Failed to start pairing server'


class PairingActivityCenter(Enum):
    NEW_DEVICE_DETECTED = 'New device detected'
    SYNC_YOUR_PROFILE = 'Sync your profile'
    PAIR_AND_SYNC = 'Pair and Sync'


class PairingProgress(Enum):
    FAILED_TO_PAIR_DEVICES = 'Failed to pair devices'
