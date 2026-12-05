import nimqml
import os, macros, strutils

proc boolToEnv*(defaultValue: bool): string =
  return if defaultValue: "1" else: "0"

# The `featureFlag` macro defines a feature flag based on an environment variable.
# If the `buildFlag` variable is true, the feature flag is determined at compile time.
# Otherwise, it is determined at runtime.
macro featureFlag(name: string, defaultValue: bool, buildFlag: static bool = false): untyped =
  let flagName = newIdentNode(name.strVal)
  if `buildFlag`:
    return quote do:
      const `flagName`* = static(getEnv("FLAG_" & `name`.toUpper, boolToEnv(`defaultValue`)) != "0")
  else:
    return quote do:
      let `flagName`* = getEnv("FLAG_" & `name`.toUpper, boolToEnv(`defaultValue`)) != "0"

const DEFAULT_FLAG_SEND_VIA_PERSONAL_CHAT_ENABLED  = true
const DEFAULT_FLAG_PAYMENT_REQUEST_ENABLED = true
const DEFAULT_FLAG_MARKET_ENABLED = true
const DEFAULT_FLAG_HOMEPAGE_ENABLED = true
const DEFAULT_FLAG_LOCAL_BACKUP_ENABLED = true
const DEFAULT_FLAG_PRIVACY_MODE_FEATURE_ENABLED = true
const DEFAULT_FLAG_MESSAGE_LINK_SHARING_ENABLED = true
const DEFAULT_FLAG_STATUS_SUPPORT_BOT_ENABLED = true
const DEFAULT_FLAG_THREADS_ENABLED = true
const DEFAULT_FLAG_THREADS_ENABLED_V2 = false
const DEFAULT_FLAG_ZERO_ONBOARDING = false

# Compile time feature flags
const DEFAULT_FLAG_DAPPS_ENABLED  = true
const DEFAULT_FLAG_BROWSER_ENABLED = true
const DEFAULT_FLAG_CONNECTOR_ENABLED  = true
const DEFAULT_FLAG_KEYCARD_ENABLED = true
const DEFAULT_FLAG_THREADPOOL_ENABLED = true
const DEFAULT_FLAG_SINGLE_STATUS_INSTANCE_ENABLED = true
const DEFAULT_FLAG_BUY_ENABLED = true

const DEFAULT_FLAG_SWAP_ENABLED = true
# Swap providers are opt-in; Swap itself is only usable when at least one is enabled.
const DEFAULT_FLAG_PARASWAP_ENABLED = false
const DEFAULT_FLAG_LIFI_ENABLED = false
const DEFAULT_FLAG_RELAY_ENABLED = true
const DEFAULT_FLAG_RESUME_AFTER_RESTART_ENABLED = false

# Public feature flags
featureFlag("SEND_VIA_PERSONAL_CHAT_ENABLED", DEFAULT_FLAG_SEND_VIA_PERSONAL_CHAT_ENABLED)
featureFlag("PAYMENT_REQUEST_ENABLED",        DEFAULT_FLAG_PAYMENT_REQUEST_ENABLED)
featureFlag("MARKET_ENABLED",                 DEFAULT_FLAG_MARKET_ENABLED)
featureFlag("HOMEPAGE_ENABLED",               DEFAULT_FLAG_HOMEPAGE_ENABLED)
featureFlag("LOCAL_BACKUP_ENABLED",           DEFAULT_FLAG_LOCAL_BACKUP_ENABLED)
featureFlag("PRIVACY_MODE_FEATURE_ENABLED",   DEFAULT_FLAG_PRIVACY_MODE_FEATURE_ENABLED)
featureFlag("MESSAGE_LINK_SHARING_ENABLED",   DEFAULT_FLAG_MESSAGE_LINK_SHARING_ENABLED)
featureFlag("STATUS_SUPPORT_BOT_ENABLED",     DEFAULT_FLAG_STATUS_SUPPORT_BOT_ENABLED)
featureFlag("THREADS_ENABLED",                DEFAULT_FLAG_THREADS_ENABLED)
featureFlag("THREADS_ENABLED_V2",             DEFAULT_FLAG_THREADS_ENABLED_V2)
# Build-time on mobile: an installed app gets no environment to read at runtime
featureFlag("ZERO_ONBOARDING",                DEFAULT_FLAG_ZERO_ONBOARDING, defined(android) or defined(ios))

featureFlag("DAPPS_ENABLED",                  DEFAULT_FLAG_DAPPS_ENABLED, true)
featureFlag("BROWSER_ENABLED",                DEFAULT_FLAG_BROWSER_ENABLED, true)
featureFlag("CONNECTOR_ENABLED",              DEFAULT_FLAG_CONNECTOR_ENABLED, true)
featureFlag("KEYCARD_ENABLED",                DEFAULT_FLAG_KEYCARD_ENABLED, true)
featureFlag("THREADPOOL_ENABLED",             DEFAULT_FLAG_THREADPOOL_ENABLED, true)
featureFlag("SINGLE_STATUS_INSTANCE_ENABLED", DEFAULT_FLAG_SINGLE_STATUS_INSTANCE_ENABLED, true)
featureFlag("BUY_ENABLED",                    DEFAULT_FLAG_BUY_ENABLED, true)
featureFlag("SWAP_ENABLED",                   DEFAULT_FLAG_SWAP_ENABLED, true)
featureFlag("PARASWAP_ENABLED",               DEFAULT_FLAG_PARASWAP_ENABLED, true)
featureFlag("LIFI_ENABLED",                   DEFAULT_FLAG_LIFI_ENABLED, true)
featureFlag("RELAY_ENABLED",                  DEFAULT_FLAG_RELAY_ENABLED, true)
featureFlag("RESUME_AFTER_RESTART_ENABLED",   DEFAULT_FLAG_RESUME_AFTER_RESTART_ENABLED, true)

# There is no fallback support for more than one swap/bridge provider.
# The app uses Relay (if enabled), then LI.FI (if enabled), Paraswap is not an option for now, since the UI doesn't
# support Paraswap due to a single chain swap only
const RELAY_PROVIDER_ENABLED* = RELAY_ENABLED
const LIFI_PROVIDER_ENABLED* = LIFI_ENABLED and not RELAY_ENABLED
# const PARASWAP_PROVIDER_ENABLED* = PARASWAP_ENABLED and not RELAY_ENABLED and not LIFI_ENABLED
const PARASWAP_PROVIDER_ENABLED* = false

# Only one provider at a time.
const SWAP_PROVIDER_ENABLED* = RELAY_PROVIDER_ENABLED or LIFI_PROVIDER_ENABLED or PARASWAP_PROVIDER_ENABLED

# The `featureGuard` macro conditionally replaces the guarded code
# There are two main usages:
# 1. With a statement list:
#    featureGuard(FEATURE_FLAG):
#      echo "Feature is enabled"
#    else:
#      echo "Feature is disabled"
# 2. As a pragma:
#    proc myProc(): void {.featureGuard(FEATURE_FLAG).} = echo "Feature is enabled"
macro featureGuard*(flag: static bool, n: varargs[untyped]): untyped =
  if n.len == 2 and n[1].kind == nnkElse:
    if flag:
      result = n[0]
    else:
      result = n[1][0]
  else:
    if not flag:
      if n[0].kind == nnkStmtList:
        result = newStmtList()
      elif n[0].kind == nnkProcDef:
        result = n[0]
        result[6] = newStmtList(
          newCall(bindSym"echo", newLit("Warning! Calling a disabled feature")),
          newTree(nnkDiscardStmt, newEmptyNode())
        ) # Replace body with `discard`
      else:
        result = newStmtList()
    else:
      result = n[0]

QtObject:
  type FeatureFlags* = ref object of QObject
    dappsEnabled: bool
    browserEnabled: bool
    swapEnabled: bool
    connectorEnabled: bool
    sendViaPersonalChatEnabled: bool
    paymentRequestEnabled: bool
    keycardEnabled: bool
    marketEnabled: bool
    homePageEnabled: bool
    localBackupEnabled: bool
    privacyModeFeatureEnabled: bool
    messageLinkSharingEnabled: bool
    statusSupportBotEnabled: bool
    buyEnabled: bool
    threadsEnabled: bool
    threadsEnabledV2: bool
    paraswapEnabled: bool
    lifiEnabled: bool
    relayEnabled: bool
    swapProvidersEnabled: bool
    zeroOnboardingEnabled: bool
    resumeAfterRestartEnabled: bool

  proc setup(self: FeatureFlags) =
    self.QObject.setup()
    self.dappsEnabled = DAPPS_ENABLED
    self.browserEnabled = BROWSER_ENABLED
    self.swapEnabled = SWAP_ENABLED
    self.connectorEnabled = CONNECTOR_ENABLED
    self.sendViaPersonalChatEnabled = SEND_VIA_PERSONAL_CHAT_ENABLED
    self.paymentRequestEnabled = PAYMENT_REQUEST_ENABLED
    self.keycardEnabled = KEYCARD_ENABLED
    self.marketEnabled = MARKET_ENABLED
    self.homePageEnabled = HOMEPAGE_ENABLED
    self.localBackupEnabled = LOCAL_BACKUP_ENABLED
    self.privacyModeFeatureEnabled = PRIVACY_MODE_FEATURE_ENABLED
    self.messageLinkSharingEnabled = MESSAGE_LINK_SHARING_ENABLED
    self.statusSupportBotEnabled = STATUS_SUPPORT_BOT_ENABLED
    self.buyEnabled = BUY_ENABLED
    self.threadsEnabled = THREADS_ENABLED
    self.threadsEnabledV2 = THREADS_ENABLED_V2
    self.paraswapEnabled = PARASWAP_PROVIDER_ENABLED
    self.lifiEnabled = LIFI_PROVIDER_ENABLED
    self.relayEnabled = RELAY_PROVIDER_ENABLED
    self.swapProvidersEnabled = SWAP_PROVIDER_ENABLED
    self.zeroOnboardingEnabled = ZERO_ONBOARDING
    self.resumeAfterRestartEnabled = RESUME_AFTER_RESTART_ENABLED

  proc newFeatureFlags*(): FeatureFlags =
    new(result)
    result.setup()

  proc delete*(self: FeatureFlags) =
    self.QObject.delete()

  proc getDappsEnabled*(self: FeatureFlags): bool {.slot.} =
    return self.dappsEnabled

  QtProperty[bool] dappsEnabled:
    read = getDappsEnabled

  proc getBrowserEnabled*(self: FeatureFlags): bool {.slot.} =
    return self.browserEnabled

  QtProperty[bool] browserEnabled:
    read = getBrowserEnabled

  proc getSwapEnabled*(self: FeatureFlags): bool {.slot.} =
    return self.swapEnabled

  QtProperty[bool] swapEnabled:
    read = getSwapEnabled

  proc getConnectorEnabled*(self: FeatureFlags): bool {.slot.} =
    return self.connectorEnabled

  QtProperty[bool] connectorEnabled:
    read = getConnectorEnabled

  proc getSendViaPersonalChatEnabled*(self: FeatureFlags): bool {.slot.} =
    return self.sendViaPersonalChatEnabled

  QtProperty[bool] sendViaPersonalChatEnabled:
    read = getSendViaPersonalChatEnabled

  proc getPaymentRequestEnabled*(self: FeatureFlags): bool {.slot.} =
    return self.paymentRequestEnabled

  QtProperty[bool] paymentRequestEnabled:
    read = getPaymentRequestEnabled

  QtProperty[bool] keycardEnabled:
    read = getKeycardEnabled

  proc getKeycardEnabled*(self: FeatureFlags): bool {.slot.} =
    return self.keycardEnabled

  QtProperty[bool] marketEnabled:
    read = getMarketEnabled

  proc getMarketEnabled*(self: FeatureFlags): bool {.slot.} =
    return self.marketEnabled

  QtProperty[bool] homePageEnabled:
    read = getHomePageEnabled

  proc getHomePageEnabled*(self: FeatureFlags): bool {.slot.} =
    return self.homePageEnabled

  QtProperty[bool] localBackupEnabled:
    read = getLocalBackupEnabled

  proc getLocalBackupEnabled*(self: FeatureFlags): bool {.slot.} =
    return self.localBackupEnabled

  QtProperty[bool] privacyModeFeatureEnabled:
    read = getPrivacyModeFeatureEnabled

  proc getPrivacyModeFeatureEnabled*(self: FeatureFlags): bool {.slot.} =
    return self.privacyModeFeatureEnabled

  proc getMessageLinkSharingEnabled*(self: FeatureFlags): bool {.slot.} =
    return self.messageLinkSharingEnabled

  QtProperty[bool] messageLinkSharingEnabled:
    read = getMessageLinkSharingEnabled

  proc getStatusSupportBotEnabled*(self: FeatureFlags): bool {.slot.} =
    return self.statusSupportBotEnabled

  QtProperty[bool] statusSupportBotEnabled:
    read = getStatusSupportBotEnabled

  QtProperty[bool] buyEnabled:
    read = getBuyEnabled

  proc getBuyEnabled*(self: FeatureFlags): bool {.slot.} =
    return self.buyEnabled

  QtProperty[bool] threadsEnabled:
    read = getThreadsEnabled

  proc getThreadsEnabled*(self: FeatureFlags): bool {.slot.} =
    return self.threadsEnabled

  QtProperty[bool] threadsEnabledV2:
    read = getThreadsEnabledV2

  proc getThreadsEnabledV2*(self: FeatureFlags): bool {.slot.} =
    return self.threadsEnabledV2

  proc getParaswapEnabled*(self: FeatureFlags): bool {.slot.} =
    return self.paraswapEnabled

  QtProperty[bool] paraswapEnabled:
    read = getParaswapEnabled

  proc getLifiEnabled*(self: FeatureFlags): bool {.slot.} =
    return self.lifiEnabled

  QtProperty[bool] lifiEnabled:
    read = getLifiEnabled

  proc getRelayEnabled*(self: FeatureFlags): bool {.slot.} =
    return self.relayEnabled

  QtProperty[bool] relayEnabled:
    read = getRelayEnabled

  proc getSwapProvidersEnabled*(self: FeatureFlags): bool {.slot.} =
    return self.swapProvidersEnabled

  QtProperty[bool] swapProvidersEnabled:
    read = getSwapProvidersEnabled

  proc getZeroOnboardingEnabled*(self: FeatureFlags): bool {.slot.} =
    return self.zeroOnboardingEnabled

  QtProperty[bool] zeroOnboardingEnabled:
    read = getZeroOnboardingEnabled

  proc getResumeAfterRestartEnabled*(self: FeatureFlags): bool {.slot.} =
    return self.resumeAfterRestartEnabled

  QtProperty[bool] resumeAfterRestartEnabled:
    read = getResumeAfterRestartEnabled
