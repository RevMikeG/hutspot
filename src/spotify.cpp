#include "spotify.h"
#include <QCryptographicHash>
#include <QDateTime>
#include <QDebug>
#include <QFile>
#include <QJsonDocument>
#include <QHostAddress>
#include <QJsonObject>
#include <QRegExp>
#include <QStringList>
#include <QUrlQuery>
#include <openssl/rand.h>

namespace {

bool isLegacyClientId(const QString &id)
{
    return QCryptographicHash::hash(
        id.trimmed().toLower().toLatin1(),
        QCryptographicHash::Sha256
    ).toHex() == "5156521b2b51e5ea3a576be7da69c97a8fe1e350c939d1bbb7097b82688a6160";
}

const char redirectUri[] = "http://127.0.0.1:8888/";
const char tokenEndpoint[] = "https://accounts.spotify.com/api/token";

QString randomUrlString()
{
    unsigned char bytes[32];
    if (RAND_bytes(bytes, sizeof bytes) != 1)
        return QString();
    return QString::fromLatin1(QByteArray(reinterpret_cast<const char *>(bytes), sizeof bytes)
        .toBase64(QByteArray::Base64UrlEncoding | QByteArray::OmitTrailingEquals));
}

QByteArray encode(const QList<QPair<QString, QString> > &fields)
{
    QByteArray data;
    for (const auto &field : fields) {
        if (!data.isEmpty()) data += '&';
        data += QUrl::toPercentEncoding(field.first) + '=' + QUrl::toPercentEncoding(field.second);
    }
    return data;
}
}

Spotify::Spotify(QObject *parent) : QObject(parent)
{
    clientId_ = settings_.value("spotify-pkce/clientId").toString();

    // Retire the old shared registration without affecting
    // independently configured Spotify or Soloist credentials.
    if (isLegacyClientId(clientId_)) {
        clientId_.clear();
        settings_.remove("spotify-pkce/clientId");
    }
    if (clientId_.isEmpty()) {
        settings_.remove("spotify-pkce/refreshToken");
        settings_.remove("spotify-pkce/grantedScope");
        settings_.sync();
    }
    signedOut_ = settings_.value("spotify-pkce/signedOut", false).toBool();
    if (!signedOut_) refreshToken_ = settings_.value("spotify-pkce/refreshToken").toString();
    grantedScopeKnown_ = !refreshToken_.isEmpty() && settings_.contains("spotify-pkce/grantedScope");
    if (grantedScopeKnown_) grantedScope_ = settings_.value("spotify-pkce/grantedScope").toString();
    loginTimeout_.setSingleShot(true);
    connect(&server_, &QTcpServer::newConnection, this, &Spotify::acceptConnections);
    connect(&loginTimeout_, &QTimer::timeout, this, [this]() {
        stopCallback();
        fail(tr("Spotify did not return authorisation to Hutspot Solo. Start Login again."));
    });
}

QString Spotify::clientId() const { return clientId_; }
QString Spotify::getUserName() { return QString(); }
QString Spotify::getToken() { return accessToken_; }
int Spotify::getExpires() { return expires_; }
bool Spotify::isLinked() { return !refreshToken_.isEmpty() || !accessToken_.isEmpty(); }
bool Spotify::signedOut() const { return signedOut_; }

void Spotify::disconnectAccount()
{
    // Persist an explicit disconnection before removing saved credentials.
    signedOut_ = true;
    settings_.setValue("spotify-pkce/signedOut", true);
    clearSession();
    emit signedOutChanged();
}

QString Spotify::playbackPositionPermission() const
{
    if (!grantedScopeKnown_) return QStringLiteral("unknown");
    const QStringList scopes = grantedScope_.simplified().split(' ');
    return scopes.contains(QStringLiteral("user-read-playback-position"))
        ? QStringLiteral("granted") : QStringLiteral("missing");
}

void Spotify::setGrantedScope(const QString &scope, bool known)
{
    if (grantedScope_ == scope && grantedScopeKnown_ == known) return;
    grantedScope_ = scope;
    grantedScopeKnown_ = known;
    emit playbackPositionPermissionChanged();
}

bool Spotify::setClientId(const QString &value)
{
    const QString candidate = value.trimmed();
    if (!candidate.isEmpty() && !QRegExp("[0-9a-fA-F]{32}").exactMatch(candidate)) {
        emit authenticationError(tr("Enter a valid 32-character Spotify client ID."));
        return false;
    }

    if (isLegacyClientId(candidate)) {
        emit authenticationError(
            tr("The old shared Spotify Client ID is no longer supported. Enter your own Client ID."));
        return false;
    }
    if (candidate == clientId_) return true;
    clearSession();
    clientId_ = candidate;
    settings_.setValue("spotify-pkce/clientId", clientId_);
    settings_.sync();
    return true;
}

void Spotify::saveRefreshToken()
{
    // User-local storage only; no token is logged. Protect the settings file with owner-only permissions.
    if (refreshToken_.isEmpty()) settings_.remove("spotify-pkce/refreshToken");
    else settings_.setValue("spotify-pkce/refreshToken", refreshToken_);
    if (!refreshToken_.isEmpty() && grantedScopeKnown_)
        settings_.setValue("spotify-pkce/grantedScope", grantedScope_);
    else settings_.remove("spotify-pkce/grantedScope");
    settings_.sync();
    const bool protectedFile = !QFile::exists(settings_.fileName())
        || QFile::setPermissions(settings_.fileName(), QFileDevice::ReadOwner | QFileDevice::WriteOwner);
    if (!protectedFile || settings_.status() != QSettings::NoError)
        emit authenticationError(tr("Could not save Spotify login; it may be lost on restart."));
}

void Spotify::stopCallback()
{
    loginTimeout_.stop();
    server_.close();
    const auto sockets = server_.findChildren<QTcpSocket *>();
    for (auto socket : sockets) socket->disconnectFromHost();
    state_.clear();
    verifier_.clear();
}

void Spotify::clearSession()
{
    stopCallback();
    if (pending_) {
        QNetworkReply *old = pending_.data();
        pending_.clear();
        old->abort();
    }
    accessToken_.clear();
    refreshToken_.clear();
    setGrantedScope(QString(), false);
    expires_ = 0;
    refreshNotBefore_ = 0;
    saveRefreshToken();
    emit linkedChanged();
}

void Spotify::doO2Auth(const QString &scope)
{
    // A repeated network-connected signal must not invalidate an in-progress login.
    if (server_.isListening() || pending_) return;
    if (clientId_.isEmpty()) {
        fail(tr("Enter your own Spotify Client ID in Settings before signing in."));
        return;
    }
    if (signedOut_) {
        signedOut_ = false;
        settings_.remove("spotify-pkce/signedOut");
        emit signedOutChanged();
    }
    clearSession();
    state_ = randomUrlString();
    verifier_ = randomUrlString();
    if (state_.isEmpty() || verifier_.isEmpty()) {
        stopCallback();
        fail(tr("Could not generate secure authentication data."));
        return;
    }
    if (!server_.listen(QHostAddress::LocalHost, 8888)) {
        stopCallback();
        fail(tr("Cannot open the local Spotify callback on port 8888."));
        return;
    }
    const QString challenge = QString::fromLatin1(QCryptographicHash::hash(verifier_.toLatin1(),
        QCryptographicHash::Sha256).toBase64(QByteArray::Base64UrlEncoding | QByteArray::OmitTrailingEquals));
    QUrl url("https://accounts.spotify.com/authorize");
    url.setQuery(QString::fromLatin1(encode({
        {"response_type", "code"}, {"client_id", clientId_}, {"redirect_uri", redirectUri},
        {"scope", scope}, {"state", state_}, {"code_challenge_method", "S256"},
        {"code_challenge", challenge}, {"show_dialog", "true"}
    })), QUrl::StrictMode);
    loginTimeout_.start(5 * 60 * 1000);
    qInfo("Spotify: waiting for browser callback on loopback port 8888");
    emit openBrowser(url);
}

void Spotify::cancelLogin()
{
    stopCallback();
    fail(tr("Could not open the external browser. Select Login again."));
}

void Spotify::acceptConnections()
{
    while (server_.hasPendingConnections()) {
        QTcpSocket *socket = server_.nextPendingConnection();
        connect(socket, &QTcpSocket::readyRead, this, [this, socket]() { readCallback(socket); });
        connect(socket, &QTcpSocket::disconnected, socket, &QObject::deleteLater);
        QTimer::singleShot(10000, socket, [socket]() { socket->disconnectFromHost(); });
        if (socket->bytesAvailable()) readCallback(socket);
    }
}

void Spotify::respond(QTcpSocket *socket, int status, const QByteArray &message)
{
    const QByteArray body = "<!DOCTYPE html><html><head><meta charset=\"utf-8\"></head><body><h1>Hutspot Solo</h1><p>"
        + message + "</p></body></html>";
    const QByteArray reason = status == 200 ? " OK" : status == 404 ? " Not Found" : " Bad Request";
    socket->write("HTTP/1.1 " + QByteArray::number(status) + reason
        + "\r\nContent-Type: text/html; charset=utf-8\r\nCache-Control: no-store\r\nReferrer-Policy: no-referrer\r\nConnection: close\r\nContent-Length: "
        + QByteArray::number(body.size()) + "\r\n\r\n" + body);
    socket->disconnectFromHost();
}

void Spotify::readCallback(QTcpSocket *socket)
{
    if (!server_.isListening()) { socket->disconnectFromHost(); return; }
    QByteArray request = socket->property("request").toByteArray();
    request += socket->readAll();
    if (request.size() > 16384) { respond(socket, 400, "Invalid request."); return; }
    if (!request.contains("\r\n\r\n")) {
        socket->setProperty("request", request);
        return;
    }
    socket->setProperty("request", QVariant());
    const QList<QByteArray> parts = request.left(request.indexOf("\r\n")).split(' ');
    if (parts.size() != 3 || parts[0] != "GET" || !parts[1].startsWith('/')) {
        respond(socket, 400, "Invalid request."); return;
    }
    const QUrl url = QUrl::fromEncoded("http://127.0.0.1:8888" + parts[1], QUrl::StrictMode);
    if (!url.isValid() || url.path() != "/") {
        respond(socket, 404, "Not found."); return;
    }
    const QUrlQuery query(url);
    const auto states = query.allQueryItemValues("state", QUrl::FullyDecoded);
    const auto codes = query.allQueryItemValues("code", QUrl::FullyDecoded);
    const auto errors = query.allQueryItemValues("error", QUrl::FullyDecoded);
    if (states.size() != 1 || state_.isEmpty() || states.first() != state_) {
        respond(socket, 400, "This is not the current Hutspot Solo login request.");
        return; // Ignore stray or stale callbacks; the real login can still arrive.
    }
    if (!errors.isEmpty()) {
        respond(socket, 400, "Spotify authorisation was declined or failed.");
        stopCallback();
        emit closeBrowser();
        fail(tr("Spotify authorisation was declined or failed."));
        return;
    }
    if (codes.size() != 1 || codes.first().isEmpty()) {
        respond(socket, 400, "Missing authorisation code."); return;
    }
    const QByteArray body = encode({{"grant_type", "authorization_code"}, {"client_id", clientId_},
        {"code", codes.first()}, {"redirect_uri", redirectUri}, {"code_verifier", verifier_}});
    respond(socket, 200, "Authorisation received. Return to Hutspot Solo to check the result.");
    stopCallback();
    qInfo("Spotify: valid browser callback received; exchanging code");
    emit closeBrowser();
    postToken(body, false);
}

void Spotify::refreshToken()
{
    if (signedOut_ || pending_ || server_.isListening()) return;
    if (clientId_.isEmpty()) {
        fail(tr("Enter your own Spotify Client ID in Settings."), true);
        return;
    }
    if (QDateTime::currentMSecsSinceEpoch() / 1000 < refreshNotBefore_) return;
    if (refreshToken_.isEmpty()) {
        fail(tr("No saved Spotify login. Select Login in Settings."), true);
        return;
    }
    postToken(encode({{"grant_type", "refresh_token"}, {"refresh_token", refreshToken_},
        {"client_id", clientId_}}), true);
}

void Spotify::postToken(const QByteArray &body, bool refreshing)
{
    QNetworkRequest request{QUrl(tokenEndpoint)};
    request.setHeader(QNetworkRequest::ContentTypeHeader, "application/x-www-form-urlencoded");
    request.setRawHeader("Accept", "application/json");
    QNetworkReply *reply = network_.post(request, body);
    pending_ = reply;
    connect(reply, &QNetworkReply::finished, this, [this, reply, refreshing]() { finishToken(reply, refreshing); });
    QTimer::singleShot(30000, reply, [reply]() { if (reply->isRunning()) reply->abort(); });
}

void Spotify::finishToken(QNetworkReply *reply, bool refreshing)
{
    if (pending_ != reply) { reply->deleteLater(); return; }
    pending_.clear();
    const int status = reply->attribute(QNetworkRequest::HttpStatusCodeAttribute).toInt();
    const QJsonObject json = QJsonDocument::fromJson(reply->readAll()).object();
    const bool transportOk = reply->error() == QNetworkReply::NoError;
    const QByteArray retryAfter = reply->rawHeader("Retry-After");
    reply->deleteLater();
    applyTokenResponse(status, transportOk, json, retryAfter, refreshing);
}

void Spotify::applyTokenResponse(int status, bool transportOk, const QJsonObject &json,
                                 const QByteArray &retryAfter, bool refreshing)
{
    const bool success = transportOk && status == 200
        && !json.value("access_token").toString().isEmpty() && json.value("expires_in").toInt() > 0;
    if (!success) {
        const QString error = json.value("error").toString();
        const qint64 now = QDateTime::currentMSecsSinceEpoch() / 1000;
        if (refreshing && error != "invalid_grant" && error != "invalid_client" &&
                !refreshToken_.isEmpty()) {
            // A network failure or rate limit is not a revoked grant. Keep
            // saved credentials and still-valid access, then retry later.
            bool numeric = false;
            qint64 seconds = retryAfter.trimmed().toLongLong(&numeric);
            if (!numeric) {
                const QDateTime retryDate = QDateTime::fromString(QString::fromLatin1(retryAfter), Qt::RFC2822Date);
                seconds = retryDate.isValid() ? retryDate.toMSecsSinceEpoch() / 1000 - now : 0;
            }
            // Guard integer overflow; an unusually long delay should still
            // prevent rapid retries during the current app session.
            seconds = qBound(qint64(60), seconds, qint64(365)*86400);
            refreshNotBefore_ = now + seconds;
            if (expires_ <= now) { accessToken_.clear(); expires_ = 0; }
            const QString message = status == 429 ? tr("Spotify is temporarily limiting sign-in requests. Retrying later.") :
                status == 0 ? tr("Could not reach Spotify. Retrying when connected.") :
                tr("Spotify token request failed (HTTP %1). Retrying later.").arg(status);
            emit refreshFinished(int(QNetworkReply::TemporaryNetworkFailureError), message);
            return;
        }
        if (refreshing && (error == "invalid_grant" || error == "invalid_client")) {
            refreshToken_.clear();
            setGrantedScope(QString(), false);
            saveRefreshToken();
        }
        const QString hint = error == "invalid_client" ? tr(" Check the Spotify client ID and sign in again.")
            : error == "invalid_grant" ? tr(" Select Login again.")
            : QString();
        const QString message = status == 0 ? tr("Could not reach Spotify. Check your network and sign in again.") :
            tr("Spotify token request failed (HTTP %1).").arg(status) + hint;
        fail(message, refreshing);
        return;
    }
    refreshNotBefore_ = 0;
    accessToken_ = json.value("access_token").toString();
    expires_ = int(QDateTime::currentMSecsSinceEpoch() / 1000) + json.value("expires_in").toInt();
    const QString newRefresh = json.value("refresh_token").toString();
    if (!newRefresh.isEmpty()) refreshToken_ = newRefresh;
    // The token response is authoritative, not the scopes we requested.
    // A refresh response can omit scope; retain the last confirmed grant.
    if (json.value("scope").isString())
        setGrantedScope(json.value("scope").toString(), true);
    else if (!refreshing)
        setGrantedScope(QString(), false);
    saveRefreshToken();
    qInfo() << "Spotify: playback-position permission" << playbackPositionPermission();
    qInfo("Spotify: access token received");
    emit linkedChanged();
    emit linkingSucceeded();
    if (refreshing) emit refreshFinished(0, QString());
}

void Spotify::fail(const QString &message, bool refreshing)
{
    accessToken_.clear();
    expires_ = 0;
    qWarning("Spotify: authentication failed");
    emit linkedChanged();
    emit linkingFailed();
    emit authenticationError(message);
    if (refreshing) emit refreshFinished(int(QNetworkReply::AuthenticationRequiredError), message);
}

