import std/[json, unittest]
import json_serialization

import app_service/service/devices/dto/pairing_sync_result

suite "Pair and Sync worker result":
  test "RPC error serializes without notifications":
    let payload = Json.encode(pairingSyncResult("other-device", nil, "publish failed"))
    check payload.parseJson == %* {
      "installationId": "other-device",
      "installations": [],
      "notifications": [],
      "error": "publish failed",
    }

  test "success serializes when the RPC omits notifications":
    let response = %*{}
    let payload = Json.encode(pairingSyncResult("other-device", response{"activityCenterNotifications"}, ""))
    check payload.parseJson == %* {
      "installationId": "other-device",
      "installations": [],
      "notifications": [],
      "error": "",
    }

  test "success preserves returned notifications":
    let notifications = %*[{"id": "pairing-notification", "deleted": true}]
    let payload = Json.encode(pairingSyncResult("other-device", notifications, ""))
    check payload.parseJson["notifications"] == notifications

  test "success preserves returned installations for the device list":
    let installations = %*[{"id": "other-device", "enabled": true}]
    let payload = Json.encode(pairingSyncResult("other-device", nil, "", installations))
    check payload.parseJson["installations"] == installations
