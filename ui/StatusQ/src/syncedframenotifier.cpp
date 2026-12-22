#include "StatusQ/syncedframenotifier.h"

#include <QMutex>

#include <atomic>

struct SyncedFrameNotifier::RenderSide
{
    QMutex mutex;
    // Under the mutex; null once the notifier is gone
    SyncedFrameNotifier* notifier = nullptr;
    // 0: none
    std::atomic<quint32> arming{0};

    // Render thread
    void tell(void (SyncedFrameNotifier::*told)(quint32), quint32 arming)
    {
        QMutexLocker lock(&mutex);
        if (!notifier)
            return;
        QMetaObject::invokeMethod(notifier, [target = notifier, told, arming] {
            (target->*told)(arming);
        }, Qt::QueuedConnection);
    }
};

SyncedFrameNotifier::SyncedFrameNotifier(QObject* parent)
    : QObject(parent)
    , m_render(std::make_shared<RenderSide>())
{
    m_render->notifier = this;
}

SyncedFrameNotifier::~SyncedFrameNotifier()
{
    disconnectWindow();
    QMutexLocker lock(&m_render->mutex);
    m_render->notifier = nullptr;
}

QQuickWindow* SyncedFrameNotifier::window() const
{
    return m_window;
}

void SyncedFrameNotifier::setWindow(QQuickWindow* window)
{
    if (m_window == window)
        return;

    disconnectWindow();

    m_window = window;
    // A frame of the former window may still be on its way here
    if (armed())
        m_render->arming = nextArming();
    setFrameSynced(false);

    if (m_window) {
        // Of this window alone: a swap of the former one still running must not take its frame
        const auto syncedArming = std::make_shared<std::atomic<quint32>>(0);
        // Render thread; the GUI thread is blocked meanwhile
        m_synchronizing = connect(m_window, &QQuickWindow::afterSynchronizing, [render = m_render, syncedArming] {
            const quint32 arming = render->arming.load();
            *syncedArming = arming;
            if (arming != 0)
                render->tell(&SyncedFrameNotifier::onFrameSynced, arming);
        });
        // Render thread
        m_swapped = connect(m_window, &QQuickWindow::frameSwapped, [render = m_render, syncedArming] {
            const quint32 arming = syncedArming->exchange(0);
            if (arming != 0)
                render->tell(&SyncedFrameNotifier::onFrameSwapped, arming);
        });
    }

    emit windowChanged();
}

void SyncedFrameNotifier::disconnectWindow()
{
    disconnect(m_synchronizing);
    disconnect(m_swapped);
}

bool SyncedFrameNotifier::armed() const
{
    return m_render->arming != 0;
}

void SyncedFrameNotifier::setArmed(bool armed)
{
    if (this->armed() == armed)
        return;

    m_render->arming = armed ? nextArming() : 0;
    setFrameSynced(false);

    emit armedChanged();
}

bool SyncedFrameNotifier::frameSynced() const
{
    return m_frameSynced;
}

void SyncedFrameNotifier::setFrameSynced(bool frameSynced)
{
    if (m_frameSynced == frameSynced)
        return;

    m_frameSynced = frameSynced;
    emit frameSyncedChanged();
}

quint32 SyncedFrameNotifier::nextArming()
{
    if (++m_lastArming == 0)
        ++m_lastArming;
    return m_lastArming;
}

// Disarmed or armed anew meanwhile: the frame is not the one waited for
void SyncedFrameNotifier::onFrameSynced(quint32 arming)
{
    if (m_render->arming == arming)
        setFrameSynced(true);
}

void SyncedFrameNotifier::onFrameSwapped(quint32 arming)
{
    if (m_render->arming == arming)
        emit frameShown();
}
