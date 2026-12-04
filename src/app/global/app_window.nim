## Helpers for managing the main application window via a QQmlApplicationEngine.
## Ported from DOtherSide dos_app_is_active / dos_app_make_it_active.

import nimqml
import seaqt/qobject
import seaqt/qwindow
import seaqt/qquickwindow
import seaqt/qguiapplication
import seaqt/QtCore/gen_qnamespace
from seaqt/qqmlapplicationengine import rootObjects
import app_window_activity
import feature_flags

static:
  doAssert QWindowVisibilityEnum.Hidden == WindowHidden
  doAssert QWindowVisibilityEnum.Minimized == WindowMinimized

proc app_isActive*(): bool =
  QGuiApplication.applicationState() == ApplicationStateEnum.ApplicationActive

proc app_isInUse*(engine: QQmlApplicationEngine): bool =
  ## Active and the main window shown, see app_window_activity.isInUse.
  let appActive = app_isActive()
  for topObj in engine.seaqt.rootObjects():
    if topObj.objectName() == "mainWindow" and topObj.inherits("QQuickWindow"):
      let win = gen_qwindow_types.QWindow(h: topObj.h, owned: false)
      return isInUse(RESUME_AFTER_RESTART_ENABLED, appActive, int(win.visibility()))
  appActive

proc app_makeItActive*(engine: QQmlApplicationEngine) =
  ## Brings the main QQuickWindow to the front and requests focus.
  let rootObjs = engine.seaqt.rootObjects()
  for topObj in rootObjs:
    if topObj.objectName() == "mainWindow" and topObj.inherits("QQuickWindow"):
      let win = gen_qquickwindow_types.QQuickWindow(h: topObj.h, owned: false)
      win.show()
      win.raiseX()
      win.requestActivate()
