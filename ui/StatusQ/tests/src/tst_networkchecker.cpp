#include <StatusQ/networkchecker.h>

#include <QGuiApplication>
#include <QSignalSpy>
#include <QTest>

#include <qpa/qwindowsysteminterface.h>

using Reachability = QNetworkInformation::Reachability;

class TestNetworkChecker : public QObject
{
    Q_OBJECT

    static void setAppState(Qt::ApplicationState state)
    {
        QWindowSystemInterface::handleApplicationStateChanged<QWindowSystemInterface::SynchronousDelivery>(state);
        QCOMPARE(QGuiApplication::applicationState(), state);
    }

    static void report(NetworkChecker& checker, Reachability reachability)
    {
        QVERIFY(QMetaObject::invokeMethod(&checker, "onReachabilityChanged", Qt::DirectConnection,
                                          Q_ARG(QNetworkInformation::Reachability, reachability)));
    }

private slots:
    void init()
    {
        setAppState(Qt::ApplicationActive);
    }

    void reconnectWhileInactiveIsReportedOnActivation()
    {
        NetworkChecker checker;
        checker.setProperty("active", true);
        report(checker, Reachability::Online);
        QSignalSpy onlineSpy(&checker, &NetworkChecker::isOnlineChanged);
        QSignalSpy reconnectedSpy(&checker, &NetworkChecker::reconnectedWhileInactive);

        setAppState(Qt::ApplicationInactive);
        report(checker, Reachability::Disconnected);
        report(checker, Reachability::Online);
        QCOMPARE(reconnectedSpy.count(), 0);

        setAppState(Qt::ApplicationActive);
        report(checker, Reachability::Online);
        QCOMPARE(reconnectedSpy.count(), 1);
        QCOMPARE(onlineSpy.count(), 0);

        report(checker, Reachability::Online);
        QCOMPARE(reconnectedSpy.count(), 1);
    }

    void activationWithoutLossIsNotReported()
    {
        NetworkChecker checker;
        checker.setProperty("active", true);
        report(checker, Reachability::Online);
        QSignalSpy reconnectedSpy(&checker, &NetworkChecker::reconnectedWhileInactive);

        setAppState(Qt::ApplicationInactive);
        setAppState(Qt::ApplicationActive);
        report(checker, Reachability::Online);
        QCOMPARE(reconnectedSpy.count(), 0);
    }

    void stillOfflineOnActivationChangesIsOnline()
    {
        NetworkChecker checker;
        checker.setProperty("active", true);
        report(checker, Reachability::Online);
        QSignalSpy onlineSpy(&checker, &NetworkChecker::isOnlineChanged);
        QSignalSpy reconnectedSpy(&checker, &NetworkChecker::reconnectedWhileInactive);

        setAppState(Qt::ApplicationInactive);
        report(checker, Reachability::Disconnected);
        setAppState(Qt::ApplicationActive);
        report(checker, Reachability::Disconnected);
        report(checker, Reachability::Online);
        QCOMPARE(onlineSpy.count(), 2);
        QCOMPARE(reconnectedSpy.count(), 0);
    }
};

QTEST_MAIN(TestNetworkChecker)
#include "tst_networkchecker.moc"
