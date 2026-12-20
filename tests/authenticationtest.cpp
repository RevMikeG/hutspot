#include <QtTest>
#include <QSignalSpy>
#include <QUrlQuery>
#include <QTemporaryDir>
#include <QStandardPaths>
#include "spotify.h"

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
    void callbackAndState() {
        Spotify spotify;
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
    void invalidClientId() {
        Spotify spotify;
        QSignalSpy errors(&spotify, SIGNAL(authenticationError(QString)));
        QVERIFY(!spotify.setClientId("not-a-client-id"));
        QCOMPARE(errors.count(), 1);
    }
};

QTEST_GUILESS_MAIN(AuthenticationTest)
#include "authenticationtest.moc"
