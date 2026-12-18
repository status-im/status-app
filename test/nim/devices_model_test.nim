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

  test "zero and negative timestamps do not regress activity":
    let devices = newModel()

    for initial in [0'i64, -1'i64]:
      devices.setItems(@[initItem(InstallationDto(id: "phone", timestamp: initial), false)])
      devices.updateItem(InstallationDto(id: "phone", timestamp: 100))
      check devices.items[0].timestamp == 100

      for stale in [0'i64, -1'i64]:
        devices.updateItem(InstallationDto(id: "phone", timestamp: stale))
        check devices.items[0].timestamp == 100
