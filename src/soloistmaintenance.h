#ifndef SOLOISTMAINTENANCE_H
#define SOLOISTMAINTENANCE_H

#include <QObject>
#include <QProcess>
#include <QTimer>
#include <QString>

// Separate from the playback process wrapper. Status does not require any
// shell script or access to the contents of the user's personal key.
class SoloistMaintenance : public QObject
{
    Q_OBJECT
    Q_PROPERTY(bool busy READ busy NOTIFY changed)
    Q_PROPERTY(bool checking READ checking NOTIFY changed)
    Q_PROPERTY(bool keyConfigured READ keyConfigured NOTIFY changed)
    Q_PROPERTY(bool unitConfigured READ unitConfigured NOTIFY changed)
    Q_PROPERTY(bool localControlConfigured READ localControlConfigured NOTIFY changed)
    Q_PROPERTY(bool binaryPresent READ binaryPresent NOTIFY changed)
    Q_PROPERTY(bool backupAvailable READ backupAvailable NOTIFY changed)
    Q_PROPERTY(bool helperAvailable READ helperAvailable NOTIFY changed)
    Q_PROPERTY(QString buildVersion READ buildVersion NOTIFY changed)
    Q_PROPERTY(int daysRemaining READ daysRemaining NOTIFY changed)
    Q_PROPERTY(QString message READ message NOTIFY changed)
public:
    explicit SoloistMaintenance(const QString &helperPath, QObject *parent = nullptr);
    bool busy() const { return !m_action.isEmpty(); }
    bool checking() const { return m_action == QStringLiteral("status"); }
    bool keyConfigured() const { return m_keyConfigured; }
    bool unitConfigured() const { return m_unitConfigured; }
    bool localControlConfigured() const { return m_localControlConfigured; }
    bool binaryPresent() const { return m_binaryPresent; }
    bool backupAvailable() const { return m_backupAvailable; }
    bool helperAvailable() const { return m_helperAvailable; }
    QString buildVersion() const { return m_version; }
    int daysRemaining() const { return m_daysRemaining; }
    QString message() const { return m_message; }

    Q_INVOKABLE void check();
    Q_INVOKABLE void run(const QString &action, const QString &key, bool localControl);

signals:
    void changed();
    void operationFinished();

private:
    void refreshFiles();
    void start(const QString &action, const QString &program, const QStringList &args);
    void complete(int code, bool normalExit);
    QString m_helperPath;
    QString m_binary;
    QProcess m_process;
    QTimer m_timeout;
    QByteArray m_pendingKey;
    QString m_action;
    QString m_version;
    QString m_message;
    int m_daysRemaining = -999;
    bool m_keyConfigured = false;
    bool m_unitConfigured = false;
    bool m_localControlConfigured = false;
    bool m_binaryPresent = false;
    bool m_backupAvailable = false;
    bool m_helperAvailable = false;
    bool m_timedOut = false;
};

#endif
