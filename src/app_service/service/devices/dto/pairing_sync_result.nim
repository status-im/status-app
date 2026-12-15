import std/json

proc pairingSyncResult*(installationId: string, notifications: JsonNode, error: string,
    installations: JsonNode = nil): JsonNode =
  %* {
    "installationId": installationId,
    "installations": (if installations.isNil: newJArray() else: installations),
    "notifications": (if notifications.isNil: newJArray() else: notifications),
    "error": error,
  }
