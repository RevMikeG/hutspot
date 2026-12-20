#ifndef SPOTIFY_H
#define SPOTIFY_H

#include <QObject>
#include <QNetworkAccessManager>
#include <QNetworkReply>
#include <QJsonObject>
#include <QPointer>
#include <QSettings>
#include <QTcpServer>
#include <QTcpSocket>
#include <QTimer>
#include <QUrl>
#include <QVariantMap>

class Spotify : public QObject
{
    Q_OBJECT
    Q_PROPERTY(bool signedOut READ signedOut NOTIFY signedOutChanged)
    Q_PROPERTY(QString playbackPositionPermission READ playbackPositionPermission NOTIFY playbackPositionPermissionChanged)
public:
    explicit Spotify(QObject *parent = 0);

signals:
    void playbackPositionPermissionChanged();
    void signedOutChanged();
    void extraTokensReady(const QVariantMap &extraTokens);
    void linkingFailed();
    void linkingSucceeded();
    void linkedChanged();
    void refreshFinished(int errorCode, QString errorString);
    void openBrowser(const QUrl &url);
    void closeBrowser();
    void authenticationError(const QString &message);

public slots:
    void doO2Auth(const QString &scope);
    void cancelLogin();
    bool signedOut() const;
    void disconnectAccount();
    QString getUserName();
    QString getToken();
    void refreshToken();
    int getExpires();
    bool isLinked();
    QString clientId() const;
    QString playbackPositionPermission() const;
    bool setClientId(const QString &value);

private:
    void acceptConnections();
    void readCallback(QTcpSocket *socket);
    void respond(QTcpSocket *socket, int status, const QByteArray &message);
    void postToken(const QByteArray &body, bool refreshing);
    void finishToken(QNetworkReply *reply, bool refreshing);
    void applyTokenResponse(int status, bool transportOk, const QJsonObject &json,
                            const QByteArray &retryAfter, bool refreshing);
    friend class AuthenticationTest;
    void stopCallback();
    void fail(const QString &message, bool refreshing = false);
    void saveRefreshToken();
    void clearSession();
    void setGrantedScope(const QString &scope, bool known);
    QSettings settings_;
    QNetworkAccessManager network_;
    QTcpServer server_;
    QTimer loginTimeout_;
    QPointer<QNetworkReply> pending_;
    QString clientId_, accessToken_, refreshToken_, state_, verifier_;
    QString grantedScope_;
    bool grantedScopeKnown_ = false;
    bool signedOut_ = false;
    int expires_ = 0;
    qint64 refreshNotBefore_ = 0;
};
#endif

