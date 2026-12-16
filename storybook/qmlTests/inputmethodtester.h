#pragma once

#include <QCoreApplication>
#include <QInputMethodEvent>
#include <QJSValue>
#include <QObject>
#include <QQuickItem>
#include <QScopedValueRollback>
#include <private/qinputmethod_p.h>

// Test-only helper: synthesizes a real QInputMethodEvent and dispatches it to a QQuickItem, so
// tests can exercise e.g. the InputMethodEventFilter path.
class InputMethodTester : public QObject
{
    Q_OBJECT

    class CommitContext : public QPlatformInputContext
    {
    public:
        QString preedit;

        void commit() override
        {
            if (auto* focusObject = QGuiApplication::focusObject()) {
                QInputMethodEvent event;
                event.setCommitString(preedit);
                preedit.clear();
                QCoreApplication::sendEvent(focusObject, &event);
            }
        }
    };

public:
    using QObject::QObject;

    // Respond to InputMethod.commit() during the action, as a platform IME would.
    Q_INVOKABLE QJSValue withComposition(QQuickItem* item, const QString& text, QJSValue action)
    {
        CommitContext context;
        context.preedit = text;
        auto* method = QInputMethodPrivate::get(QGuiApplication::inputMethod());
        QScopedValueRollback rollback(method->testContext, static_cast<QPlatformInputContext*>(&context));
        setPreedit(item, text);
        return action.call();
    }

    // Deliver `commitString` as an IME commit to `item`. If the item's installed InputMethodEventFilter
    // accepts it the raw insert is suppressed; otherwise the item inserts the text itself.
    Q_INVOKABLE void commit(QQuickItem* item, const QString& commitString)
    {
        if (!item)
            return;
        QInputMethodEvent event;
        event.setCommitString(commitString);
        QCoreApplication::sendEvent(item, &event);
    }

    // Deliver an IME commit that replaces `length` characters starting `start` characters from the
    // caret. With an empty `commitString` it only removes them, as Android's keyboards do.
    Q_INVOKABLE void replace(QQuickItem* item, int start, int length, const QString& commitString)
    {
        if (!item)
            return;
        QInputMethodEvent event;
        event.setCommitString(commitString, start, length);
        QCoreApplication::sendEvent(item, &event);
    }

    // Set `preeditString` as the active IME composition (preedit) on `item`, the way an IME shows
    // in-progress text before it is committed. An empty string clears the composition.
    Q_INVOKABLE void setPreedit(QQuickItem* item, const QString& preeditString)
    {
        if (!item)
            return;
        QList<QInputMethodEvent::Attribute> attributes;
        if (!preeditString.isEmpty())
            attributes.append(QInputMethodEvent::Attribute(
                QInputMethodEvent::Cursor, preeditString.length(), 1, QVariant()));
        QInputMethodEvent event(preeditString, attributes);
        QCoreApplication::sendEvent(item, &event);
    }
};
