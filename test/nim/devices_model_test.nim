import unittest
import app/modules/main/profile_section/devices/[item, model]
import app_service/service/devices/dto/installation

suite "device presence model":
  test "newer activity survives stale updates":
    let devices = newModel()

    devices.setItems(@[initItem(InstallationDto(id: "phone", timestamp: 100), false)])
    devices.updateItem(InstallationDto(id: "phone", timestamp: 200))
    check devices.items[0].timestamp == 200

    devices.updateItem(InstallationDto(id: "phone", timestamp: 150))
    check devices.items[0].timestamp == 200

