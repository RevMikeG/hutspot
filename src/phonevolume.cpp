// Native Sailfish media volume. License: MIT
#include "phonevolume.h"
#include <QDBusMessage>
#include <QDBusPendingCallWatcher>
#include <QDBusPendingReply>
#include <QDBusVariant>
#include <QVariantMap>
#include <QtGlobal>

namespace {
const QString peerName = QStringLiteral("hutspot-phone-volume");
const QString volumePath = QStringLiteral("/com/meego/mainvolume2");
const QString volumeInterface = QStringLiteral("com.Meego.MainVolume2");
const QString props = QStringLiteral("org.freedesktop.DBus.Properties");
}

PhoneVolume::PhoneVolume(QObject *parent) : QObject(parent), m_peer(peerName)
{
    m_timer.setInterval(1000);
    connect(&m_timer, &QTimer::timeout, this, &PhoneVolume::poll);
}
PhoneVolume::~PhoneVolume()
{
    QDBusConnection::disconnectFromPeer(peerName);
}
int PhoneVolume::stepPercent(uint count, uint step)
{
    if (count < 2 || step >= count) return -1;
    return qRound(100.0 * step / (count - 1));
}
uint PhoneVolume::percentStep(uint count, int percent)
{
    if (count < 2) return 0;
    return uint(qRound((count - 1) * (qBound(0, percent, 100) / 100.0)));
}
void PhoneVolume::setEnabled(bool enabled)
{
    if (m_enabled == enabled) return;
    m_enabled = enabled;
    ++m_generation;
    m_requested = -1;
    m_busy = false;
    m_available = false;
    m_callActive = false;
    emit changed();
    if (enabled) {
        m_timer.start();
        poll();
    } else {
        m_timer.stop();
        QDBusConnection::disconnectFromPeer(peerName);
        m_peer = QDBusConnection(peerName);
    }
}
void PhoneVolume::publish(bool available, bool callActive, int percent)
{
    if (m_available == available && m_callActive == callActive && m_percent == percent) return;
    m_available = available;
    m_callActive = callActive;
    m_percent = percent;
    emit changed();
}
void PhoneVolume::invalidate()
{
    m_requested = -1;
    publish(false, m_callActive, m_percent);
    QDBusConnection::disconnectFromPeer(peerName);
    m_peer = QDBusConnection(peerName);
}
void PhoneVolume::setPercent(int percent)
{
    if (!m_enabled || !m_available || m_callActive) return;
    m_requested = qBound(0, percent, 100);
    // Re-read CallState and the step range before any write.
    poll();
}
void PhoneVolume::poll()
{
    if (!m_enabled || m_busy) return;
    if (m_peer.isConnected()) {
        readVolume();
        return;
    }
    const QString address = QString::fromLocal8Bit(qgetenv("PULSE_DBUS_SERVER"));
    if (address.startsWith(QStringLiteral("unix:"))) {
        connectPeer(address);
        return;
    }
    m_busy = true;
    const unsigned generation = m_generation;
    QDBusMessage message = QDBusMessage::createMethodCall(
        QStringLiteral("org.pulseaudio.Server"),
        QStringLiteral("/org/pulseaudio/server_lookup1"), props, QStringLiteral("Get"));
    message.setArguments({QStringLiteral("org.PulseAudio.ServerLookup1"), QStringLiteral("Address")});
    auto *watcher = new QDBusPendingCallWatcher(QDBusConnection::sessionBus().asyncCall(message, 2000), this);
    connect(watcher, &QDBusPendingCallWatcher::finished, this, [this, generation](QDBusPendingCallWatcher *w) {
        QDBusPendingReply<QDBusVariant> reply = *w;
        w->deleteLater();
        if (generation != m_generation || !m_enabled) return;
        m_busy = false;
        if (reply.isError()) { invalidate(); return; }
        connectPeer(reply.value().variant().toString());
    });
}
void PhoneVolume::connectPeer(const QString &address)
{
    // Never send volume data to a network address.
    if (!address.startsWith(QStringLiteral("unix:")) || address.contains(QLatin1Char(';'))) {
        invalidate();
        return;
    }
    m_peer = QDBusConnection::connectToPeer(address, peerName);
    if (m_peer.isConnected()) readVolume();
    else invalidate();
}
void PhoneVolume::readVolume()
{
    m_busy = true;
    const unsigned generation = m_generation;
    QDBusMessage message = QDBusMessage::createMethodCall(QString(), volumePath, props, QStringLiteral("GetAll"));
    message.setArguments({volumeInterface});
    auto *watcher = new QDBusPendingCallWatcher(m_peer.asyncCall(message, 2000), this);
    connect(watcher, &QDBusPendingCallWatcher::finished, this, [this, generation](QDBusPendingCallWatcher *w) {
        QDBusPendingReply<QVariantMap> reply = *w;
        w->deleteLater();
        if (generation != m_generation || !m_enabled) return;
        m_busy = false;
        if (reply.isError()) { invalidate(); return; }
        const QVariantMap state = reply.value();
        bool countOk = false, stepOk = false;
        const uint count = state.value(QStringLiteral("StepCount")).toUInt(&countOk);
        const uint step = state.value(QStringLiteral("CurrentStep")).toUInt(&stepOk);
        const QString call = state.value(QStringLiteral("CallState")).toString();
        const int percent = stepPercent(count, step);
        const bool safe = call == QStringLiteral("inactive");
        const bool callActive = !call.isEmpty() && !safe;
        const bool valid = countOk && stepOk && count <= 1000 && percent >= 0 && safe;
        // This interface also exposes call volume. Never write to it during a
        // call, or when the receiver cannot explicitly confirm the call state.
        const int request = m_requested;
        m_requested = -1;
        publish(valid, callActive, valid ? percent : m_percent);
        if (!valid || request < 0 || generation != m_generation || !m_enabled) return;
        const uint desired = percentStep(count, request);
        if (step == desired) return;
        m_busy = true;
        QDBusMessage set = QDBusMessage::createMethodCall(QString(), volumePath, props, QStringLiteral("Set"));
        set.setArguments({volumeInterface, QStringLiteral("CurrentStep"),
                          QVariant::fromValue(QDBusVariant(QVariant::fromValue(desired)))});
        auto *writer = new QDBusPendingCallWatcher(m_peer.asyncCall(set, 2000), this);
        connect(writer, &QDBusPendingCallWatcher::finished, this, [this, generation](QDBusPendingCallWatcher *w) {
            QDBusPendingReply<> reply = *w;
            w->deleteLater();
            if (generation != m_generation || !m_enabled) return;
            m_busy = false;
            if (reply.isError()) invalidate();
            else poll();
        });
    });
}
