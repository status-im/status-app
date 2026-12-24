import std/[os, unittest]
import nimqml
import seaqt/QtQml/gen_qqmlapplicationengine
import seaqt/QtCore/[gen_qobject, gen_qvariant]

import app/modules/main/chat_section/chat_content/chat_details

putEnv("QT_QPA_PLATFORM", "offscreen")

suite "ChatDetails":
  test "QML bindings follow hasUnreadMessages":
    let app = newQGuiApplication()
    let details = newChatDetails()
    let detailsVariant = newQVariant(details)
    let engine = newQQmlApplicationEngine()
    engine.setRootContextProperty("details", detailsVariant)
    engine.loadData("""
      import QtQml
      QtObject {
          readonly property bool unread: details.hasUnreadMessages
      }
    """)

    let roots = engine.seaqt.rootObjects()
    check roots.len == 1
    check not roots[0].property("unread").toBool()

    details.setHasUnreadMessages(true)
    check roots[0].property("unread").toBool()

    details.setHasUnreadMessages(false)
    check not roots[0].property("unread").toBool()

    engine.delete()
    detailsVariant.delete()
    details.delete()
    app.delete()
