## The notification manager treats the app as in use only when it is active and its main window is shown.
## With RESUME_AFTER_RESTART_ENABLED off it only looks at the application state, as on master.

import unittest
import app/global/app_window_activity

const
  Hidden = 0
  AutomaticVisibility = 1
  Windowed = 2
  Minimized = 3
  Maximized = 4
  FullScreen = 5

suite "isInUse":
  test "active with a shown window is in use":
    for visibility in [AutomaticVisibility, Windowed, Maximized, FullScreen]:
      check isInUse(true, true, visibility)

  test "active with a hidden window is not in use":
    check not isInUse(true, true, Hidden)

  test "active with a minimized window is not in use":
    check not isInUse(true, true, Minimized)

  test "inactive is never in use":
    for visibility in [Hidden, AutomaticVisibility, Windowed, Minimized, Maximized, FullScreen]:
      check not isInUse(true, false, visibility)

  test "flag off: active is in use whatever the window visibility":
    for visibility in [Hidden, AutomaticVisibility, Windowed, Minimized, Maximized, FullScreen]:
      check isInUse(false, true, visibility)

  test "flag off: inactive is not in use":
    for visibility in [Hidden, Windowed, Minimized]:
      check not isInUse(false, false, visibility)
