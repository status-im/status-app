#include "StatusQ/networkchecker.h"

#include <QDebug>
#include <QGuiApplication>
#include <QTimer>

#include <utility>

namespace {
using namespace std::chrono_literals;
constexpr auto kCheckDelay = 10s;
}

NetworkChecker::NetworkChecker(QObject *parent)
    : QObject(parent)
{
    if (!QNetworkInformation::loadDefaultBackend()) {
        qWarning() << "QNetworkInformation is not supported on this platform or backend.";
        setActive(false);
        return;
    }

    m_netinfo = QNetworkInformation::instance();

    // initial update; app becomes active, or 10s max
    QDeadlineTimer deadline(kCheckDelay);
    while (!deadline.hasExpired() || (QGuiApplication::applicationState() & Qt::ApplicationActive)) {
        init();
        break;
    }
}

void NetworkChecker::init()
{
    // subscribe for updates
    connect(m_netinfo, &QNetworkInformation::reachabilityChanged, this, &NetworkChecker::onReachabilityChanged);

    connect(qApp, &QGuiApplication::applicationStateChanged, this, [&](Qt::ApplicationState state) {
        QTimer::singleShot(kCheckDelay, this, [&]() { onReachabilityChanged(m_netinfo->reachability()); });
    });

    onReachabilityChanged(m_netinfo->reachability());
}

void NetworkChecker::onReachabilityChanged(QNetworkInformation::Reachability reachability)
{
    if (!m_active)
        return;

    const auto appStateFlags = QGuiApplication::applicationState();
    const auto online = reachability == QNetworkInformation::Reachability::Online;
    if (!(appStateFlags & Qt::ApplicationActive)) {
        m_lostWhileInactive |= !online;
        return;
    }

    const auto reconnected = std::exchange(m_lostWhileInactive, false) && online && m_online;
    setOnline(online);
    if (reconnected)
        emit reconnectedWhileInactive();
}

bool NetworkChecker::isOnline() const
{
    return m_online;
}

void NetworkChecker::setOnline(bool online)
{
    if (m_online == online)
        return;
    m_online = online;
    emit isOnlineChanged(m_online);
}

void NetworkChecker::checkNetwork()
{
    if (!m_netinfo)
        return;

    setActive(false);
    setChecking(true);
    setActive(true);
}

bool NetworkChecker::isActive() const
{
    return m_active;
}

void NetworkChecker::setActive(bool active)
{
    setChecking(false);

    if (active == m_active)
        return;

    m_active = active;
    emit activeChanged(active);

    // check immediately, when re-activating, or when called from checkNetwork()
    if (m_active) {
        setOnline(m_netinfo && m_netinfo->reachability() == QNetworkInformation::Reachability::Online);
    }
}

bool NetworkChecker::checking() const
{
    return m_checking;
}

void NetworkChecker::setChecking(bool checking)
{
    if (m_checking == checking)
        return;

    m_checking = checking;
    emit checkingChanged(m_checking);
}
