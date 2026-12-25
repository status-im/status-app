# Timeouts before raising errors

UI_LOAD_TIMEOUT_SEC = 5
UI_LOAD_TIMEOUT_MSEC = UI_LOAD_TIMEOUT_SEC * 1000
BROWSER_PAGE_LOAD_TIMEOUT_MSEC = 60_000
COMMUNITY_LOAD_TIMEOUT_MSEC = 10000
LOADING_LIST_TIMEOUT_MSEC = 20000
# Inspector listens only after QGuiApplication, which is after Qt WebEngine init.
# 10s is too short for that on CI (software GL in Docker).
PROCESS_TIMEOUT_SEC = 20
PROCESS_TIMEOUT_SEC_WINDOWS = 20
APP_LOAD_TIMEOUT_MSEC = 60000
FAST_PASSWORD_TIMEOUT_MSEC = 5000
WALLET_SYNC_TIMEOUT_MSEC = APP_LOAD_TIMEOUT_MSEC
# Wallet balance sync after import/testnet toggle can exceed the default wallet sync timeout.
WALLET_TRANSACTION_SYNC_TIMEOUT_MSEC = 120_000
# History: Sending -> Sent on testnets can exceed wallet sync timeout on CI.
WALLET_HISTORY_TX_TIMEOUT_MSEC = 180_000
# Shared wallet nonce checks hit public RPC; keep a low poll rate.
WALLET_NONCE_RPC_POLL_INTERVAL_MSEC = 2000
COLLECTIBLES_SYNC_TIMEOUT_MSEC = 120_000
ROUTES_TIMEOUT_MSEC = 30000
# RecipientView validates typed addresses after 1s; wait a bit longer before clicking suggestions.
RECIPIENT_VALIDATION_MSEC = 1500
SWAP_QUOTE_TIMEOUT_MSEC = 90_000
MESSAGING_TIMEOUT_SEC = 60
MESSAGING_TIMEOUT_MSEC = MESSAGING_TIMEOUT_SEC * 1000
FEES_TIMEOUT_MSEC = 10000
KEYCARD_SIM_START_TIMEOUT_MSEC = 120000
