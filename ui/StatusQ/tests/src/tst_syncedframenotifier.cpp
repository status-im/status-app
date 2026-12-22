#include <StatusQ/syncedframenotifier.h>

#include <QGuiApplication>
#include <QQuickWindow>
#include <QSignalSpy>
#include <QTest>
#include <QThread>

class TestSyncedFrameNotifier : public QObject
{
    Q_OBJECT

    QThread m_renderThread;
    QObject* m_render = nullptr;

    // Like a scene graph synchronization: the caller is blocked meanwhile
    template <typename Functor>
    void onRenderThread(Functor&& functor)
    {
        QMetaObject::invokeMethod(m_render, std::forward<Functor>(functor), Qt::BlockingQueuedConnection);
    }

private slots:
    void initTestCase()
    {
        m_render = new QObject;
        m_render->moveToThread(&m_renderThread);
        m_renderThread.start();
    }

    void cleanupTestCase()
    {
        m_render->deleteLater();
        m_renderThread.quit();
        m_renderThread.wait();
    }

    void tellsOnceTheFrameSynchronizedWhileArmedIsSwapped()
    {
        QQuickWindow window;
        SyncedFrameNotifier notifier;
        notifier.setWindow(&window);
        QSignalSpy shown(&notifier, &SyncedFrameNotifier::frameShown);

        notifier.setArmed(true);
        onRenderThread([&] {
            emit window.afterSynchronizing();
            emit window.frameSwapped();
        });

        QCOMPARE(shown.count(), 0); // told on the notifier's thread
        QTRY_COMPARE(shown.count(), 1);
    }

    // The frame was synchronized without what the window got since
    void frameSynchronizedBeforeArmingDoesNotCount()
    {
        QQuickWindow window;
        SyncedFrameNotifier notifier;
        notifier.setWindow(&window);
        QSignalSpy shown(&notifier, &SyncedFrameNotifier::frameShown);

        onRenderThread([&] {
            emit window.afterSynchronizing();
            emit window.frameSwapped();
        });
        notifier.setArmed(true);

        QTest::qWait(50);
        QCOMPARE(shown.count(), 0);
    }

    void synchronizationBeforeArmingDoesNotCountForALaterSwap()
    {
        QQuickWindow window;
        SyncedFrameNotifier notifier;
        notifier.setWindow(&window);
        QSignalSpy shown(&notifier, &SyncedFrameNotifier::frameShown);

        onRenderThread([&] { emit window.afterSynchronizing(); });
        notifier.setArmed(true);
        onRenderThread([&] { emit window.frameSwapped(); });

        QTest::qWait(50);
        QCOMPARE(shown.count(), 0);
    }

    // Render-thread animations swap frames without a synchronization
    void swapWithoutSynchronizationDoesNotCount()
    {
        QQuickWindow window;
        SyncedFrameNotifier notifier;
        notifier.setWindow(&window);
        QSignalSpy shown(&notifier, &SyncedFrameNotifier::frameShown);

        notifier.setArmed(true);
        onRenderThread([&] {
            emit window.frameSwapped();
            emit window.frameSwapped();
        });

        QTest::qWait(50);
        QCOMPARE(shown.count(), 0);
    }

    void nothingIsToldOnceDisarmed()
    {
        QQuickWindow window;
        SyncedFrameNotifier notifier;
        notifier.setWindow(&window);
        QSignalSpy shown(&notifier, &SyncedFrameNotifier::frameShown);

        notifier.setArmed(true);
        onRenderThread([&] {
            emit window.afterSynchronizing();
            emit window.frameSwapped();
        });
        notifier.setArmed(false);

        QTest::qWait(50);
        QCOMPARE(shown.count(), 0);
    }

    void frameOfAnEarlierArmingDoesNotCount()
    {
        QQuickWindow window;
        SyncedFrameNotifier notifier;
        notifier.setWindow(&window);
        QSignalSpy shown(&notifier, &SyncedFrameNotifier::frameShown);

        notifier.setArmed(true);
        onRenderThread([&] {
            emit window.afterSynchronizing();
            emit window.frameSwapped();
        });
        notifier.setArmed(false);
        notifier.setArmed(true);

        QTest::qWait(50);
        QCOMPARE(shown.count(), 0);
    }

    void framesOfAnotherWindowDoNotCount()
    {
        QQuickWindow window;
        QQuickWindow other;
        SyncedFrameNotifier notifier;
        notifier.setWindow(&other);
        notifier.setWindow(&window);
        QSignalSpy shown(&notifier, &SyncedFrameNotifier::frameShown);

        notifier.setArmed(true);
        onRenderThread([&] {
            emit other.afterSynchronizing();
            emit other.frameSwapped();
        });

        QTest::qWait(50);
        QCOMPARE(shown.count(), 0);
    }

    // Swapped by the former window, told after the change
    void frameOfTheFormerWindowDoesNotCount()
    {
        QQuickWindow window;
        QQuickWindow next;
        SyncedFrameNotifier notifier;
        notifier.setWindow(&window);
        QSignalSpy shown(&notifier, &SyncedFrameNotifier::frameShown);

        notifier.setArmed(true);
        onRenderThread([&] {
            emit window.afterSynchronizing();
            emit window.frameSwapped();
        });
        notifier.setWindow(&next);

        QTest::qWait(50);
        QCOMPARE(shown.count(), 0);

        onRenderThread([&] {
            emit next.afterSynchronizing();
            emit next.frameSwapped();
        });
        QTRY_COMPARE(shown.count(), 1);
    }

    // The render thread may be in a slot when the notifier goes
    void canGoWhileItsWindowRenders()
    {
        QQuickWindow window;
        std::atomic<bool> rendering{true};
        QMetaObject::invokeMethod(m_render, [&] {
            while (rendering) {
                emit window.afterSynchronizing();
                emit window.frameSwapped();
            }
        }, Qt::QueuedConnection);

        for (int i = 0; i < 20000; ++i) {
            SyncedFrameNotifier notifier;
            notifier.setWindow(&window);
            notifier.setArmed(true);
        }

        rendering = false;
        onRenderThread([] {});
        QCoreApplication::processEvents();
    }

    void tellsThatAFrameIsSynchronizedBeforeItIsSwapped()
    {
        QQuickWindow window;
        SyncedFrameNotifier notifier;
        notifier.setWindow(&window);
        QSignalSpy shown(&notifier, &SyncedFrameNotifier::frameShown);
        QVERIFY(!notifier.frameSynced());

        notifier.setArmed(true);
        onRenderThread([&] { emit window.afterSynchronizing(); });

        QTRY_VERIFY(notifier.frameSynced());
        QCOMPARE(shown.count(), 0);
    }

    void synchronizationBeforeArmingIsNotTold()
    {
        QQuickWindow window;
        SyncedFrameNotifier notifier;
        notifier.setWindow(&window);

        onRenderThread([&] { emit window.afterSynchronizing(); });
        notifier.setArmed(true);

        QTest::qWait(50);
        QVERIFY(!notifier.frameSynced());
    }

    void synchronizedFrameIsForgottenWithItsArming()
    {
        QQuickWindow window;
        SyncedFrameNotifier notifier;
        notifier.setWindow(&window);

        notifier.setArmed(true);
        onRenderThread([&] { emit window.afterSynchronizing(); });
        QTRY_VERIFY(notifier.frameSynced());

        notifier.setArmed(false);
        QVERIFY(!notifier.frameSynced());

        // Told after the arming it was synchronized for
        notifier.setArmed(true);
        onRenderThread([&] { emit window.afterSynchronizing(); });
        notifier.setArmed(false);
        notifier.setArmed(true);
        QTest::qWait(50);
        QVERIFY(!notifier.frameSynced());
    }
};

QTEST_MAIN(TestSyncedFrameNotifier)
#include "tst_syncedframenotifier.moc"
