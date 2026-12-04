## Whether the user is looking at the app, from the application state and the main window visibility.

const
  WindowHidden* = 0 # QWindow::Hidden
  WindowMinimized* = 3 # QWindow::Minimized

proc isInUse*(resumeAfterRestartEnabled: bool, appActive: bool, mainWindowVisibility: int): bool =
  ## On macOS the app stays active with its window hidden in the tray or minimized.
  ## With RESUME_AFTER_RESTART_ENABLED off only the application state counts, as on master.
  if not resumeAfterRestartEnabled:
    return appActive
  appActive and mainWindowVisibility != WindowHidden and mainWindowVisibility != WindowMinimized
