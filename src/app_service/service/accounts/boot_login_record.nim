## The boot-login record: the init and login requests of the last login with "Stay logged
## in" on, replayed by the Android service after a phone restart. It never holds a login
## secret: the service adds the DEK from the secure store.

import std/json

const BOOT_LOGIN_RECORD_VERSION* = 1

const loginSecretKeys = ["password", "dek", "mnemonic", "keycardWhisperPrivateKey"]

proc buildBootLoginRecord*(keyUid: string, initRequest: JsonNode, loginRequest: JsonNode): string =
  if keyUid.len == 0:
    return ""
  let login = loginRequest.copy()
  for key in loginSecretKeys:
    if login.hasKey(key):
      login.delete(key)
  return $(%* {
    "version": BOOT_LOGIN_RECORD_VERSION,
    "keyUid": keyUid,
    "initRequest": initRequest,
    "loginRequest": login,
  })

proc resumedSessionKeepsBootLoginRecord*(stayLoggedIn: bool, keycardProfile: bool): bool =
  ## A resumed session runs no post-login tasks: the stay-logged-in task's rule applies.
  stayLoggedIn and not keycardProfile
