#pragma once

#include <QObject>
#include <QPointer>
#include <QQuickWindow>

#include <memory>

// Tells that a frame holding what the window had when armed is on screen.
// Decided on the render thread: the window's render signals reach QML queued,
// where one emitted before arming can't be told from one emitted after.
// "On screen" is the frame being handed over for display: one that then fails to show still counts.
class SyncedFrameNotifier : public QObject
{
    Q_OBJECT

    Q_PROPERTY(QQuickWindow* window READ window WRITE setWindow NOTIFY windowChanged)
    Q_PROPERTY(bool armed READ armed WRITE setArmed NOTIFY armedChanged)
    // That frame is being rendered: frameShown follows
    Q_PROPERTY(bool frameSynced READ frameSynced NOTIFY frameSyncedChanged)

public:
    explicit SyncedFrameNotifier(QObject* parent = nullptr);
    ~SyncedFrameNotifier() override;

    QQuickWindow* window() const;
    void setWindow(QQuickWindow* window);

    bool armed() const;
    void setArmed(bool armed);

    bool frameSynced() const;

signals:
    void windowChanged();
    void armedChanged();
    void frameSyncedChanged();
    void frameShown();

private:
    // Shared with the window's connections: the render thread may be in one while this goes
    struct RenderSide;

    void onFrameSynced(quint32 arming);
    void onFrameSwapped(quint32 arming);

    quint32 nextArming();
    void setFrameSynced(bool frameSynced);
    void disconnectWindow();

    QPointer<QQuickWindow> m_window;
    QMetaObject::Connection m_synchronizing;
    QMetaObject::Connection m_swapped;
    bool m_frameSynced = false;
    quint32 m_lastArming = 0;
    const std::shared_ptr<RenderSide> m_render;
};
