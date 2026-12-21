// Native Sailfish media volume. License: MIT
#pragma once
#include <QObject>
#include <QtGlobal>
#include <QTimer>
#include <QDBusConnection>

class PhoneVolume : public QObject
{
    Q_OBJECT
    Q_PROPERTY(bool enabled READ enabled WRITE setEnabled NOTIFY changed)
    Q_PROPERTY(bool available READ available NOTIFY changed)
    Q_PROPERTY(bool callActive READ callActive NOTIFY changed)
    Q_PROPERTY(int percent READ percent NOTIFY changed)
    Q_PROPERTY(int refreshInterval READ refreshInterval WRITE setRefreshInterval)
public:
    explicit PhoneVolume(QObject *parent = nullptr);
    ~PhoneVolume() override;
    bool enabled() const { return m_enabled; }
    bool available() const { return m_available; }
    bool callActive() const { return m_callActive; }
    int percent() const { return m_percent; }
    void setEnabled(bool enabled);
    int refreshInterval() const { return m_timer.interval(); }
    void setRefreshInterval(int interval) { m_timer.setInterval(qBound(500, interval, 10000)); }
    Q_INVOKABLE void setPercent(int percent);

    static int stepPercent(uint count, uint step);
    static uint percentStep(uint count, int percent);

signals:
    void changed();

private:
    void poll();
    void connectPeer(const QString &address);
    void readVolume();
    void invalidate();
    void publish(bool available, bool callActive, int percent);
    QTimer m_timer;
    QDBusConnection m_peer;
    bool m_enabled = false;
    bool m_available = false;
    bool m_callActive = false;
    bool m_busy = false;
    int m_percent = 0;
    int m_requested = -1;
    unsigned m_generation = 0;
};
