#include <QtTest>
#include <QSignalSpy>
#include <QUrlQuery>
#include <QTemporaryDir>
#include <QDateTime>
#include <QStandardPaths>
#include "spotify.h"
#include "userterms.h"
#include <QFile>

class AuthenticationTest : public QObject {
    Q_OBJECT
    QTemporaryDir settingsDir;
private slots:
    void initTestCase() {
        QCoreApplication::setOrganizationName("HutspotTests");
        QCoreApplication::setApplicationName("Auth");
        QStandardPaths::setTestModeEnabled(true);
        QVERIFY(settingsDir.isValid());
        QSettings::setPath(QSettings::NativeFormat, QSettings::UserScope, settingsDir.path());
    }

    void legacyClientIdMigration() {
        const QString legacy = QString::fromLatin1(
            qgetenv("HUTSPOT_LEGACY_CLIENT_ID"));
        if (legacy.isEmpty())
            QSKIP("Legacy Client ID not supplied");

        QSettings settings;
        settings.remove("spotify-pkce");
        settings.setValue("spotify-pkce/clientId", legacy);
        settings.setValue("spotify-pkce/refreshToken", "test-token");
        settings.sync();

        Spotify spotify;
        QVERIFY(spotify.clientId().isEmpty());
        QVERIFY(!settings.contains("spotify-pkce/clientId"));
        QVERIFY(!settings.contains("spotify-pkce/refreshToken"));
        QVERIFY(!spotify.setClientId(legacy));

        const QString personal(32, QLatin1Char('a'));
        QVERIFY(spotify.setClientId(personal));

        Spotify reopened;
        QCOMPARE(reopened.clientId(), personal);

        settings.remove("spotify-pkce");
        settings.sync();
    }

    void missingClientId() {
        QSettings settings;
        settings.remove("spotify-pkce");
        settings.sync();
        Spotify spotify;
        QVERIFY(spotify.clientId().isEmpty());
        QSignalSpy browser(&spotify, SIGNAL(openBrowser(QUrl)));
        QSignalSpy errors(&spotify, SIGNAL(authenticationError(QString)));
        spotify.doO2Auth("user-read-private");
        QCOMPARE(browser.count(), 0);
        QCOMPARE(errors.count(), 1);
        QVERIFY(spotify.setClientId(QString(32, QLatin1Char('a'))));
        QVERIFY(spotify.setClientId(QString()));
        QVERIFY(spotify.clientId().isEmpty());
        Spotify reopened;
        QVERIFY(reopened.clientId().isEmpty());
    }
    void callbackAndState() {
        Spotify spotify;
        QVERIFY(spotify.setClientId(QString(32, QLatin1Char('a'))));
        QSignalSpy browser(&spotify, SIGNAL(openBrowser(QUrl)));
        QSignalSpy failures(&spotify, SIGNAL(authenticationError(QString)));
        spotify.doO2Auth("user-read-private user-read-playback-state");
        QCOMPARE(browser.count(), 1);
        QUrl url = browser.takeFirst().at(0).toUrl();
        QCOMPARE(url.scheme(), QString("https"));
        QCOMPARE(url.host(), QString("accounts.spotify.com"));
        QUrlQuery query(url);
        QCOMPARE(query.queryItemValue("redirect_uri", QUrl::FullyDecoded),
                 QString("http://127.0.0.1:8888/"));
        QCOMPARE(query.queryItemValue("response_type"), QString("code"));
        QCOMPARE(query.queryItemValue("code_challenge_method"), QString("S256"));
        QCOMPARE(query.queryItemValue("code_challenge").size(), 43);
        QCOMPARE(query.queryItemValue("state").size(), 43);
        QCOMPARE(query.queryItemValue("scope", QUrl::FullyDecoded),
                 QString("user-read-private user-read-playback-state"));
        QVERIFY(!query.hasQueryItem("client_secret"));
        // A fragmented, untrusted callback must not cancel the real login.
        QTcpSocket socket;
        socket.connectToHost("127.0.0.1", 8888);
        QVERIFY(socket.waitForConnected(3000));
        socket.write("GET /?state=wrong&code=invalid HTTP/1.1\r\n");
        socket.flush();
        QTest::qWait(50);
        QCOMPARE(socket.bytesAvailable(), qint64(0));
        socket.write("Host: 127.0.0.1:8888\r\n\r\n");
        socket.flush();
        QTRY_VERIFY(socket.bytesAvailable() > 0);
        QVERIFY(socket.readAll().startsWith("HTTP/1.1 400"));
        QCOMPARE(failures.count(), 0);
        // A real state with a denial ends the attempt without a remote request.
        QTcpSocket denied;
        denied.connectToHost("127.0.0.1", 8888);
        QVERIFY(denied.waitForConnected(3000));
        denied.write("GET /?error=access_denied&state=" + query.queryItemValue("state").toLatin1()
            + " HTTP/1.1\r\nHost: 127.0.0.1:8888\r\n\r\n");
        denied.flush();
        QTRY_COMPARE(failures.count(), 1);
        QVERIFY(!spotify.isLinked());
        spotify.doO2Auth("user-read-private");
        QCOMPARE(browser.count(), 1);
        QUrlQuery second(browser.takeFirst().at(0).toUrl());
        QVERIFY(second.queryItemValue("state") != query.queryItemValue("state"));
        spotify.cancelLogin();
    }
    void persistentDisconnection() {
        // Isolate credentials and ensure no real Spotify request is needed.
        QSettings settings;
        settings.setValue("spotify-pkce/refreshToken", "test-only-refresh");
        settings.remove("spotify-pkce/signedOut");
        settings.sync();
        {
            Spotify spotify;
            QVERIFY(spotify.isLinked());
            QVERIFY(!spotify.signedOut());
            QSignalSpy browser(&spotify, SIGNAL(openBrowser(QUrl)));
            spotify.disconnectAccount();
            QVERIFY(spotify.signedOut());
            QVERIFY(!spotify.isLinked());
            QVERIFY(spotify.getToken().isEmpty());
            spotify.refreshToken();
            QCOMPARE(browser.count(), 0);
        }
        {
            Spotify reopened;
            QVERIFY(reopened.signedOut());
            QVERIFY(!reopened.isLinked());
            QSignalSpy browser(&reopened, SIGNAL(openBrowser(QUrl)));
            reopened.refreshToken();
            QCOMPARE(browser.count(), 0);
            reopened.doO2Auth("user-read-private");
            QVERIFY(!reopened.signedOut());
            QCOMPARE(browser.count(), 1);
            reopened.cancelLogin();
        }
        settings.sync();
        QVERIFY(!settings.contains("spotify-pkce/refreshToken"));
    }
    void transientRefreshRecovery() {
        QSettings settings;
        settings.remove("spotify-pkce/signedOut");
        settings.setValue("spotify-pkce/refreshToken", "test-only-refresh");
        settings.sync();
        Spotify spotify;
        QSignalSpy refresh(&spotify, SIGNAL(refreshFinished(int,QString)));
        QSignalSpy failures(&spotify, SIGNAL(authenticationError(QString)));
        const qint64 now = QDateTime::currentMSecsSinceEpoch() / 1000;
        spotify.accessToken_ = "fake-access";
        spotify.expires_ = now + 120;
        spotify.applyTokenResponse(0, false, QJsonObject(), QByteArray(), true);
        QCOMPARE(refresh.count(), 1);
        QCOMPARE(failures.count(), 0);
        QVERIFY(spotify.isLinked());
        QCOMPARE(spotify.getToken(), QString("fake-access"));
        QVERIFY(spotify.refreshNotBefore_ >= now + 60);
        spotify.applyTokenResponse(429, false, QJsonObject(), "120", true);
        QVERIFY(spotify.refreshNotBefore_ >= now + 120);
        spotify.refreshToken(); // waiting, does not create a network request
        QVERIFY(!spotify.pending_);
        spotify.expires_ = now - 1;
        spotify.applyTokenResponse(503, false, QJsonObject(), QByteArray(), true);
        QVERIFY(spotify.getToken().isEmpty());
        QVERIFY(spotify.isLinked());
        spotify.applyTokenResponse(200, true, QJsonObject{{"access_token", "new-fake-access"}, {"expires_in", 3600}}, QByteArray(), true);
        QCOMPARE(spotify.getToken(), QString("new-fake-access"));
        QCOMPARE(spotify.refreshNotBefore_, qint64(0));
        spotify.applyTokenResponse(400, false, QJsonObject{{"error", "invalid_grant"}}, QByteArray(), true);
        QVERIFY(!spotify.isLinked());
        QCOMPARE(failures.count(), 1);
        QSettings persisted;
        persisted.sync();
        QVERIFY(!persisted.contains("spotify-pkce/refreshToken"));
    }
    void legalAcceptance() {
        QTemporaryDir documents;
        QVERIFY(documents.isValid());
        const QString termsPath = documents.filePath("terms.md");
        const QString privacyPath = documents.filePath("privacy.md");
        auto write = [](const QString &path, const QByteArray &contents) {
            QFile file(path);
            return file.open(QIODevice::WriteOnly | QIODevice::Truncate) && file.write(contents) == contents.size();
        };
        QVERIFY(write(termsPath, "---\ntitle: Terms\n---\n# Terms\nRead before\naccepting.\n\n## Use\n\nOne paragraph spans\nseveral source lines.\n\nAnother paragraph.\n"));
        QVERIFY(write(privacyPath, "# Privacy\nDevice-local data.\n\n- First item\n  continues here.\n- Second item.\n\n**A warning wraps\nonto another line.**\n\n```sh\ncommand one\ncommand two\n```\n\nRead the [notice](terms.md)\nfor details.\n"));
        const QString key = "hutspot-legal/acceptedAgreement";
        QSettings settings;
        settings.remove(key);
        settings.setValue("test-existing-listening-state", "keep");
        settings.sync();
        {
            UserTerms terms(termsPath, privacyPath);
            QVERIFY(terms.available());
            QVERIFY(!terms.accepted());
            QCOMPARE(terms.termsText(), QString("Terms\nRead before accepting.\n\nUse\n\nOne paragraph spans several source lines.\n\nAnother paragraph."));
            QCOMPARE(terms.privacyText(), QString("Privacy\nDevice-local data.\n\n- First item continues here.\n- Second item.\n\nA warning wraps onto another line.\n\ncommand one\ncommand two\n\nRead the notice (terms.md) for details."));
            QVERIFY(!terms.termsText().contains("title:"));
            QSignalSpy declined(&terms, SIGNAL(declined()));
            QSignalSpy accepted(&terms, SIGNAL(acceptedChanged()));
            terms.decline();
            QCOMPARE(declined.count(), 1);
            QCOMPARE(accepted.count(), 0);
            settings.sync();
            QVERIFY(!settings.contains(key));
            QCOMPARE(settings.value("test-existing-listening-state").toString(), QString("keep"));
            QVERIFY(terms.accept());
            QCOMPARE(accepted.count(), 1);
            QVERIFY(terms.accepted());
            QVERIFY(terms.accept()); // idempotent
            QCOMPARE(accepted.count(), 1);
        }
        {
            UserTerms reopened(termsPath, privacyPath);
            QVERIFY(reopened.accepted());
        }
        settings.sync();
        const QString previousAcceptance = settings.value(key).toString();
        QVERIFY(!previousAcceptance.isEmpty());
        QVERIFY(write(privacyPath, "# Updated privacy\nChanged notice.\n"));
        {
            UserTerms updated(termsPath, privacyPath);
            QVERIFY(updated.available());
            QVERIFY(!updated.accepted());
            updated.decline();
            settings.sync();
            QCOMPARE(settings.value(key).toString(), previousAcceptance);
            QVERIFY(updated.accept());
        }
        {
            UserTerms reopened(termsPath, privacyPath);
            QVERIFY(reopened.accepted());
        }
        QVERIFY(write(termsPath, "# Changed terms\nReview again.\n"));
        {
            UserTerms updated(termsPath, privacyPath);
            QVERIFY(!updated.accepted());
        }
        QVERIFY(QFile::remove(termsPath));
        {
            UserTerms missing(termsPath, privacyPath);
            QVERIFY(!missing.available());
            QVERIFY(!missing.accepted());
            QVERIFY(!missing.accept());
            QVERIFY(!missing.errorMessage().isEmpty());
        }
        settings.sync();
        QCOMPARE(settings.value("test-existing-listening-state").toString(), QString("keep"));
        settings.remove(key);
        settings.remove("test-existing-listening-state");
        settings.sync();
    }
    void invalidClientId() {
        Spotify spotify;
        QSignalSpy errors(&spotify, SIGNAL(authenticationError(QString)));
        QVERIFY(!spotify.setClientId("not-a-client-id"));
        QCOMPARE(errors.count(), 1);
    }
};

QTEST_GUILESS_MAIN(AuthenticationTest)
#include "authenticationtest.moc"
