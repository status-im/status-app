import std/json

proc pairingSyncResult*(installationId: string, notifications: JsonNode, error: string): JsonNode =
  %* {
    "installationId": installationId,
    "notifications": (if notifications.isNil: newJArray() else: notifications),
    "error": error,
  }
