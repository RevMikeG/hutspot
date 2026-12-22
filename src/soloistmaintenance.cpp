#include "soloistmaintenance.h"
#include <QDateTime>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QRegularExpression>
#include <cmath>

SoloistMaintenance::SoloistMaintenance(const QString &helperPath, QObject *parent)
    : QObject(parent), m_helperPath(helperPath),
      m_binary(QDir::homePath() + QStringLiteral("/.local/bin/soloist"))
{
    m_process.setWorkingDirectory(QDir::homePath());
    m_timeout.setSingleShot(true);
    connect(&m_timeout, &QTimer::timeout, this, [this]() {
        if (!busy())
            return;
        if (m_process.state() == QProcess::NotRunning) {
            m_timedOut = true;
            complete(-1, false);
        } else if (!m_timedOut) {
            // Let the maintenance shell run its cleanup/rollback traps.
            // Kill only if graceful termination fails.
            m_timedOut = true;
            m_process.terminate();
            m_timeout.start(5000);
        } else {
            m_process.kill();
        }
    });
    connect(&m_process, &QProcess::started, this, [this]() {
        if (!m_pendingKey.isEmpty())
            m_process.write(m_pendingKey);
        m_pendingKey.fill('\0');
        m_pendingKey.clear();
        m_process.closeWriteChannel();
    });
    connect(&m_process,
            static_cast<void (QProcess::*)(int, QProcess::ExitStatus)>(&QProcess::finished),
            this, [this](int code, QProcess::ExitStatus status) {
        complete(code, status == QProcess::NormalExit);
    });
    // Qt 5.6 exposes the error signal (errorOccurred was added later).
    connect(&m_process,
            static_cast<void (QProcess::*)(QProcess::ProcessError)>(&QProcess::error),
            this, [this](QProcess::ProcessError error) {
        if (error == QProcess::FailedToStart)
            complete(-1, false);
    });
    refreshFiles();
}

void SoloistMaintenance::refreshFiles()
{
    const QString home = QDir::homePath();
    const QFileInfo key(home + QStringLiteral("/.config/hutspot-soloist/soloist.env"));
    // Do not read the secret. Only report whether its private file exists.
    m_keyConfigured = key.isFile() && key.size() > 0;
    QFile unit(home + QStringLiteral("/.config/systemd/user/hutspot-soloist.service"));
    m_unitConfigured = QFileInfo(unit.fileName()).isFile();
    // Only read the managed service unit, never the separate API key file.
    m_localControlConfigured = false;
    if (m_unitConfigured && unit.open(QIODevice::ReadOnly))
        m_localControlConfigured = unit.read(65536).contains(" --ws 127.0.0.1:0");
    m_binaryPresent = QFileInfo(m_binary).isFile() && QFileInfo(m_binary).isExecutable();
    m_backupAvailable = QFileInfo(m_binary + QStringLiteral(".previous")).isExecutable();
    const QFileInfo helper(m_helperPath);
    m_helperAvailable = helper.isFile() && helper.isReadable() &&
        QFileInfo(helper.absolutePath() + QStringLiteral("/setup-soloist.sh")).isReadable();
}

void SoloistMaintenance::start(const QString &action, const QString &program, const QStringList &args)
{
    m_action = action;
    m_timedOut = false;
    emit changed();
    // Status reads are short; the downloader has its own 300-second limit.
    m_timeout.start(action == QStringLiteral("status") ? 12000 : 360000);
    m_process.start(program, args);
}

void SoloistMaintenance::check()
{
    if (busy() || m_process.state() != QProcess::NotRunning)
        return;
    refreshFiles();
    m_version.clear();
    m_daysRemaining = -999;
    if (!m_binaryPresent) {
        m_version = tr("Soloist executable not found");
        emit changed();
        return;
    }
    start(QStringLiteral("status"), m_binary, QStringList() << QStringLiteral("--version"));
}

void SoloistMaintenance::run(const QString &action, const QString &key, bool localControl)
{
    if (busy() || m_process.state() != QProcess::NotRunning)
        return;
    refreshFiles();
    if (action != QStringLiteral("install") && action != QStringLiteral("update") &&
        action != QStringLiteral("rollback") && action != QStringLiteral("key") &&
        action != QStringLiteral("control"))
        return;
    if (!m_helperAvailable) {
        m_message = tr("Soloist maintenance scripts missing from the installed package.");
        emit changed();
        return;
    }
    // The script additionally checks systemd for a stopped/failed receiver
    // immediately before any modifications, independent of the UI state.
    m_pendingKey = key.isEmpty() ? QByteArray() : key.toUtf8() + '\n';
    QStringList args;
    args << m_helperPath << action;
    if (action == QStringLiteral("install") || action == QStringLiteral("control"))
        args << (localControl ? QStringLiteral("--local-control") : QStringLiteral("--no-local-control"));
    m_message = tr("Working…");
    start(action, QStringLiteral("/bin/sh"), args);
}

void SoloistMaintenance::complete(int code, bool normalExit)
{
    if (!busy())
        return;
    m_timeout.stop();
    const bool status = checking();
    const QString out = QString::fromUtf8(m_process.readAllStandardOutput()).trimmed();
    const QString err = QString::fromUtf8(m_process.readAllStandardError()).trimmed();
    const bool ok = code == 0 && normalExit && !m_timedOut;
    m_pendingKey.fill('\0');
    m_pendingKey.clear();
    m_action.clear();
    refreshFiles();

    if (status) {
        if (ok || (normalExit && !m_timedOut && code == 10)) {
            // Public version info can be printed on either stream; exit 10
            // is Spotify's documented expired-build status.
            const QString versionText = out + QLatin1Char('\n') + err;
            const QRegularExpression pattern(QStringLiteral("\\bbuild\\s+(\\d{9,12})\\b"));
            const auto match = pattern.match(versionText);
            m_version = out.isEmpty() ? err : out;
            if (match.hasMatch()) {
                const qint64 build = match.captured(1).toLongLong();
                const qint64 now = QDateTime::currentMSecsSinceEpoch() / 1000;
                if (build <= now) {
                    const qint64 expiry = build + 90 * 86400;
                    m_daysRemaining = qMax(0, int(std::ceil(double(expiry - now) / 86400.0)));
                }
                // Show the line containing the build timestamp, not additional output.
                for (const QString &line : versionText.split(QLatin1Char('\n'))) {
                    if (pattern.match(line).hasMatch()) { m_version = line.trimmed(); break; }
                }
            }
            if (code == 10) {
                m_daysRemaining = 0;
                if (!match.hasMatch()) m_version = tr("Installed Soloist build has expired");
            } else if (m_version.isEmpty()) m_version = tr("Version output was empty");
        } else {
            if (!m_timedOut && (err.contains(QStringLiteral("libatomic.so.1")) ||
                                err.contains(QStringLiteral("libatomic.1.so"))))
                m_version = tr("Soloist requires libatomic. Install it from the Sailfish OS repositories, then retry.");
            else
                m_version = m_timedOut ? tr("Version check timed out") : tr("Could not read installed version");
        }
    } else {
        m_message = m_timedOut ? tr("Soloist maintenance timed out") :
            ok ? (out.isEmpty() ? tr("Maintenance completed") : out) :
            (err.isEmpty() ? tr("Soloist maintenance failed") : err);
    }

    emit changed();
    if (!status)
        emit operationFinished();
}
