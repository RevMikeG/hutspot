#include "userterms.h"
#include <QCryptographicHash>
#include <QFile>
#include <QRegularExpression>

namespace {
const char acceptanceKey[] = "hutspot-legal/acceptedAgreement";

QByteArray readDocument(const QString &path)
{
    QFile file(path);
    if (!file.open(QIODevice::ReadOnly) || file.size() > 256 * 1024) return {};
    return file.readAll();
}

// The installed Markdown is the canonical text. Display it as plain text,
// without evaluating markup or retrieving any web resources before consent.
QString readableText(const QByteArray &data)
{
    QString text = QString::fromUtf8(data);
    text.replace(QStringLiteral("\r\n"), QStringLiteral("\n"));
    if (text.startsWith(QStringLiteral("---\n"))) {
        const int end = text.indexOf(QStringLiteral("\n---\n"), 4);
        if (end >= 0) text.remove(0, end + 5);
    }
    text.remove(QRegularExpression(QStringLiteral("(?m)^#{1,6} +")));
    text.replace(QRegularExpression(QStringLiteral("\\[([^\\]\\n]+)\\]\\(([^)\\n]+)\\)")),
                 QStringLiteral("\\1 (\\2)"));
    text.remove(QStringLiteral("**"));
    text.remove(QRegularExpression(QStringLiteral("(?m)^```[^\\n]*\\n?")));
    return text.trimmed();
}
}

UserTerms::UserTerms(const QString &termsPath, const QString &privacyPath, QObject *parent)
    : QObject(parent)
{
    const QByteArray terms = readDocument(termsPath);
    const QByteArray privacy = readDocument(privacyPath);
    m_termsText = readableText(terms);
    m_privacyText = readableText(privacy);
    if (m_termsText.isEmpty() || m_privacyText.isEmpty()) {
        m_errorMessage = tr("The terms or privacy notice are missing. Reinstall Hutspot Solo before continuing.");
        return;
    }
    // Length framing makes the two-document identity unambiguous. A change
    // to either notice requires explicit renewed acceptance, not an upgrade alone.
    const QByteArray framed = QByteArray::number(terms.size()) + ':' + terms + privacy;
    m_fingerprint = QString::fromLatin1(QCryptographicHash::hash(framed, QCryptographicHash::Sha256).toHex());
    m_settings.sync();
    m_accepted = m_settings.status() == QSettings::NoError &&
        m_settings.value(QLatin1String(acceptanceKey)).toString() == m_fingerprint;
}

bool UserTerms::accept()
{
    if (!available()) return false;
    if (m_accepted) return true;
    m_settings.setValue(QLatin1String(acceptanceKey), m_fingerprint);
    m_settings.sync();
    // The application settings can also contain saved login information.
    // Preserve their owner-only permissions, even after updating the marker.
    if (m_settings.status() != QSettings::NoError ||
            !QFile::setPermissions(m_settings.fileName(), QFileDevice::ReadOwner | QFileDevice::WriteOwner)) {
        m_settings.remove(QLatin1String(acceptanceKey));
        m_settings.sync();
        m_errorMessage = tr("Could not save your acceptance. Check application storage and try again.");
        emit errorChanged();
        return false;
    }
    m_accepted = true;
    m_errorMessage.clear();
    emit errorChanged();
    emit acceptedChanged();
    return true;
}

void UserTerms::decline()
{
    // Declining does not sign the user out, delete a library or touch a service.
    // The startup gate closes without constructing any playback components.
    if (!m_accepted) emit declined();
}
