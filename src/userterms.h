#ifndef USERTERMS_H
#define USERTERMS_H

#include <QObject>
#include <QSettings>
#include <QString>

// The legal gate is deliberately independent of Spotify and its receiver.
// Acceptance is bound to the exact installed terms AND privacy documents.
class UserTerms : public QObject
{
    Q_OBJECT
    Q_PROPERTY(bool available READ available CONSTANT)
    Q_PROPERTY(bool accepted READ accepted NOTIFY acceptedChanged)
    Q_PROPERTY(QString termsText READ termsText CONSTANT)
    Q_PROPERTY(QString privacyText READ privacyText CONSTANT)
    Q_PROPERTY(QString errorMessage READ errorMessage NOTIFY errorChanged)
public:
    explicit UserTerms(const QString &termsPath, const QString &privacyPath,
                       QObject *parent = nullptr);
    bool available() const { return !m_fingerprint.isEmpty(); }
    bool accepted() const { return m_accepted; }
    QString termsText() const { return m_termsText; }
    QString privacyText() const { return m_privacyText; }
    QString errorMessage() const { return m_errorMessage; }
    Q_INVOKABLE bool accept();
    Q_INVOKABLE void decline();
signals:
    void acceptedChanged();
    void errorChanged();
    void declined();
private:
    QSettings m_settings;
    QString m_fingerprint, m_termsText, m_privacyText, m_errorMessage;
    bool m_accepted = false;
};
#endif
