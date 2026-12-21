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
void PhoneVolume::setEnabled(bool enabled)
{
    if (m_enabled == enabled) return;
    m_enabled = enabled;
    ++m_generation;
    m_busy = false;
    m_available = false;
    m_callActive = false;
    m_mediaActive = false;
    m_stepCount = 0;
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
void PhoneVolume::publish(bool available, bool callActive, bool mediaActive, int percent, int stepCount)
{
    if (m_available == available && m_callActive == callActive &&
        m_mediaActive == mediaActive && m_percent == percent && m_stepCount == stepCount) return;
    m_available = available;
    m_callActive = callActive;
    m_mediaActive = mediaActive;
    m_percent = percent;
    m_stepCount = stepCount;
    emit changed();
}
void PhoneVolume::invalidate()
{
    publish(false, false, false, m_percent, 0);
    QDBusConnection::disconnectFromPeer(peerName);
    m_peer = QDBusConnection(peerName);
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
    // Some MainVolume2 implementations incorrectly return MediaState for
    // CallState in GetAll. Obtain the real call state with a separate Get.
    QDBusMessage message = QDBusMessage::createMethodCall(QString(), volumePath, props, QStringLiteral("Get"));
    message.setArguments({volumeInterface, QStringLiteral("CallState")});
    auto *watcher = new QDBusPendingCallWatcher(m_peer.asyncCall(message, 2000), this);
    connect(watcher, &QDBusPendingCallWatcher::finished, this, [this, generation](QDBusPendingCallWatcher *w) {
        QDBusPendingReply<QDBusVariant> callReply = *w;
        w->deleteLater();
        if (generation != m_generation || !m_enabled) return;
        if (callReply.isError()) { m_busy = false; invalidate(); return; }
        const QString call = callReply.value().variant().toString();
        if (call != QStringLiteral("inactive")) {
            m_busy = false;
            publish(false, !call.isEmpty(), false, m_percent, 0);
            return;
        }
        QDBusMessage all = QDBusMessage::createMethodCall(QString(), volumePath, props, QStringLiteral("GetAll"));
        all.setArguments({volumeInterface});
        auto *reader = new QDBusPendingCallWatcher(m_peer.asyncCall(all, 2000), this);
        connect(reader, &QDBusPendingCallWatcher::finished, this, [this, generation](QDBusPendingCallWatcher *w) {
            QDBusPendingReply<QVariantMap> reply = *w;
            w->deleteLater();
            if (generation != m_generation || !m_enabled) return;
            m_busy = false;
            if (reply.isError()) { invalidate(); return; }
            const QVariantMap state = reply.value();
            bool countOk = false, stepOk = false;
            const uint count = state.value(QStringLiteral("StepCount")).toUInt(&countOk);
            const uint step = state.value(QStringLiteral("CurrentStep")).toUInt(&stepOk);
            const int percent = stepPercent(count, step);
            const QString media = state.value(QStringLiteral("MediaState")).toString();
            const bool mediaActive = media == QStringLiteral("foreground") ||
                media == QStringLiteral("background") || media == QStringLiteral("active");
            const bool valid = countOk && stepOk && count <= 1000 && percent >= 0;
            publish(valid, false, mediaActive, valid ? percent : m_percent, valid ? int(count) : 0);
        });
    });
}
