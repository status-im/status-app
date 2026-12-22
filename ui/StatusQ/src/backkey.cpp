#include <StatusQ/backkey.h>

#include <QQuickItem>
#include <QQuickWindow>

#include <qpa/qwindowsysteminterface.h>

namespace {

bool isPopupFocused(QQuickWindow *window)
{
    for (auto item = window->activeFocusItem(); item; item = item->parentItem()) {
        if (item->inherits("QQuickPopupItem"))
            return true;
    }
    return false;
}

} // namespace

void sendBackKey(QQuickWindow *window)
{
    if (!window)
        return;

    const int key = isPopupFocused(window) ? Qt::Key_Escape : Qt::Key_Back;
    QWindowSystemInterface::handleKeyEvent(window, QEvent::KeyPress, key, Qt::NoModifier);
    QWindowSystemInterface::handleKeyEvent(window, QEvent::KeyRelease, key, Qt::NoModifier);
}
