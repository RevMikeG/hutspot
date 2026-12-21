// Read-only native Sailfish media-volume observation. License: MIT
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
    Q_PROPERTY(bool mediaActive READ mediaActive NOTIFY changed)
    Q_PROPERTY(int percent READ percent NOTIFY changed)
    Q_PROPERTY(int stepCount READ stepCount NOTIFY changed)
    Q_PROPERTY(int refreshInterval READ refreshInterval WRITE setRefreshInterval)
public:
    explicit PhoneVolume(QObject *parent = nullptr);
    ~PhoneVolume() override;
    bool enabled() const { return m_enabled; }
    bool available() const { return m_available; }
    bool callActive() const { return m_callActive; }
    bool mediaActive() const { return m_mediaActive; }
    int percent() const { return m_percent; }
    int stepCount() const { return m_stepCount; }
    void setEnabled(bool enabled);
    int refreshInterval() const { return m_timer.interval(); }
    void setRefreshInterval(int interval) { m_timer.setInterval(qBound(250, interval, 10000)); }
    static int stepPercent(uint count, uint step);

signals:
    void changed();

private:
    void poll();
    void connectPeer(const QString &address);
    void readVolume();
    void invalidate();
    void publish(bool available, bool callActive, bool mediaActive, int percent, int stepCount);
    QTimer m_timer;
    QDBusConnection m_peer;
    bool m_enabled = false;
    bool m_available = false;
    bool m_callActive = false;
    bool m_mediaActive = false;
    bool m_busy = false;
    int m_percent = 0;
    int m_stepCount = 0;
    unsigned m_generation = 0;
};
