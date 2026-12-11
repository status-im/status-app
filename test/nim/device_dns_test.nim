import unittest

import app/core/device_dns

suite "chooseMobileNameserver":

  test "override wins over the device server":
    check chooseMobileNameserver("9.9.9.9", "192.168.1.1") == "9.9.9.9"

  test "device server is used without an override":
    check chooseMobileNameserver("", "192.168.1.1") == "192.168.1.1"

  test "public fallback when the device reports nothing":
    check chooseMobileNameserver("", "") == FALLBACK_MOBILE_NAMESERVER

  test "desktop build reports no device server":
    check deviceDnsServer() == ""
