#pragma once

#include <QObject>
#include <QQuickItem>

#include <StatusQ/backkey.h>

// Sends the Back key the way the iOS edge swipe does.
class BackKeySender : public QObject
{
    Q_OBJECT

public:
    using QObject::QObject;

    Q_INVOKABLE void send(QQuickItem *item)
    {
        sendBackKey(item->window());
        QCoreApplication::processEvents();
    }
};
