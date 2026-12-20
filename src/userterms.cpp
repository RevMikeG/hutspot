#include "userterms.h"
#include <QCryptographicHash>
#include <QFile>
#include <QRegularExpression>
#include <QStringList>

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
    // Source Markdown uses soft line breaks to keep the repository readable.
    // PlainText labels treat those as hard breaks, so join ordinary paragraph
    // lines before displaying them. Headings, lists and fenced shell commands
    // retain their own lines and blank lines still separate paragraphs.
    const QRegularExpression heading(QStringLiteral("^#{1,6} +"));
    const QRegularExpression listItem(QStringLiteral("^(?:[-+*] |\\d+[.)] )"));
    const QRegularExpression link(QStringLiteral("\\[([^\\]\\n]+)\\]\\(([^)\\n]+)\\)"));
    QStringList output;
    QString paragraph;
    bool inCode = false;
    auto inlineText = [&link](QString value) {
        value.replace(link, QStringLiteral("\\1 (\\2)"));
        value.remove(QStringLiteral("**"));
        return value;
    };
    auto flush = [&]() {
        if (!paragraph.isEmpty()) {
            output.append(inlineText(paragraph));
            paragraph.clear();
        }
    };
    for (const QString &line : text.split(QLatin1Char('\n'))) {
        const QString trimmed = line.trimmed();
        if (trimmed.startsWith(QStringLiteral("```"))) {
            flush();
            inCode = !inCode;
        } else if (inCode) {
            // Do not join commands, strip indentation or interpret markup.
            output.append(line);
        } else if (trimmed.isEmpty()) {
            flush();
            if (!output.isEmpty() && !output.last().isEmpty()) output.append(QString());
        } else if (heading.match(trimmed).hasMatch()) {
            flush();
            QString title = trimmed;
            title.remove(heading);
            output.append(inlineText(title));
        } else {
            if (listItem.match(trimmed).hasMatch()) flush();
            if (!paragraph.isEmpty()) paragraph += QLatin1Char(' ');
            paragraph += trimmed;
        }
    }
    flush();
    return output.join(QLatin1Char('\n')).trimmed();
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
