import std/unittest

import app/global/app_sections_config

suite "Section a start opens":
  test "nothing saved, Settings and a disabled home page default to the messenger":
    check defaultsToMessenger("", homePageEnabled = true)
    check defaultsToMessenger(SETTINGS_SECTION_ID, homePageEnabled = true)
    check defaultsToMessenger(HOMEPAGE_SECTION_ID, homePageEnabled = false)

  test "a section that can be returned to does not":
    check not defaultsToMessenger(HOMEPAGE_SECTION_ID, homePageEnabled = true)
    check not defaultsToMessenger(WALLET_SECTION_ID, homePageEnabled = false)
    check not defaultsToMessenger("0x02community", homePageEnabled = false)
