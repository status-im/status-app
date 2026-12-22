import std/json

type PairingFallbackTarget* = object
  installationId*: string
  keyUid*: string

proc pairingFallbackTarget*(response: JsonNode): PairingFallbackTarget =
  let installationId = response{"installationId"}.getStr
  let keyUid = response{"keyUID"}.getStr
  if installationId.len > 0 and keyUid.len > 0:
    result = PairingFallbackTarget(installationId: installationId, keyUid: keyUid)

proc takePairingFallbackInstallation*(target: var PairingFallbackTarget, loggedInKeyUid: string): string =
  if target.keyUid.len > 0 and target.keyUid == loggedInKeyUid:
    result = target.installationId
  target = default(PairingFallbackTarget)
