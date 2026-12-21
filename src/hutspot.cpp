/**
 * Copyright (C) 2018 Willem-Jan de Hoog
 *
 * License: MIT
 */

#ifdef QT_QML_DEBUG
#include <QtQuick>
#else
#include <QQuickView>
#include <QQmlContext>
#include <QGuiApplication>
#include <QTranslator>
#include <QDebug>
#endif

#include <sailfishapp.h>
#include <QUrl>
#include <QTimer>
#include "userterms.h"

#include "IconProvider.h"
#include "spotify.h"
#include "spmdns.h"
#include "connect/spconnect.h"
#include "qdeclarativeprocess.h"
#include "systemutil.h"
#include "soloistaudioresource.h"
#include "soloistmaintenance.h"
#include "phonevolume.h"
#include "volumekeys.h"

// Only construct network/discovery and playback objects after explicit consent.
// In particular the SPMDNS constructor starts network discovery itself.
static void loadClient(QQuickView *view, const UserTerms &userTerms)
{
    if (!userTerms.accepted()) return;
    Spotify &spotify = *new Spotify(view);
    view->rootContext()->setContextProperty("spotify", &spotify);

    QQmlEngine *engine = view->engine();
    engine->addImageProvider(QLatin1String("hutspot-icons"), new IconProvider);

    SPMDNS &spMdns = *new SPMDNS(view);
    view->rootContext()->setContextProperty("spMdns", &spMdns);
    SPConnect &spConnect = *new SPConnect(view);
    view->rootContext()->setContextProperty("spConnect", &spConnect);

    SystemUtil &systemUtil = *new SystemUtil(view);
    view->rootContext()->setContextProperty("sysUtil", &systemUtil);

    view->rootContext()->setContextProperty("phoneVolume", new PhoneVolume(view));
    view->rootContext()->setContextProperty("volumeKeys", new VolumeKeys(view));

    SoloistAudioResource &soloistAudioResource = *new SoloistAudioResource(view);
    view->rootContext()->setContextProperty("soloistAudioResource", &soloistAudioResource);

    const QUrl maintenanceUrl = SailfishApp::pathTo("tools/maintain-soloist.sh");
    SoloistMaintenance &soloistMaintenance = *new SoloistMaintenance(maintenanceUrl.isLocalFile() ? maintenanceUrl.toLocalFile() : maintenanceUrl.toString(), view);
    view->rootContext()->setContextProperty("soloistMaintenance", &soloistMaintenance);
    view->setSource(SailfishApp::pathTo("qml/hutspot.qml"));
}

int main(int argc, char *argv[])
{
    QGuiApplication * app = SailfishApp::application(argc,argv);
    QQuickView * view = SailfishApp::createView();

    QCoreApplication::setOrganizationName("wdehoog");
    QCoreApplication::setOrganizationDomain("wdehoog");
    QCoreApplication::setApplicationName("hutspot");

    QString buildDateTime;
    buildDateTime.append(__DATE__);
    buildDateTime.append(" ");
    buildDateTime.append(__TIME__);
    view->rootContext()->setContextProperty("BUILD_DATE_TIME", buildDateTime);

    qmlRegisterUncreatableType<QDeclarativeProcessEnums>("org.hildon.components", 1, 0, "Processes", "");
    qmlRegisterType<QDeclarativeProcess>("org.hildon.components", 1, 0, "Process");
    qmlRegisterUncreatableType<SystemUtilEnums>("SystemUtils", 1, 0, "SystemUtils", "");

    UserTerms userTerms(SailfishApp::pathTo("legal/terms.md").toLocalFile(),
                        SailfishApp::pathTo("legal/privacy.md").toLocalFile());
    view->rootContext()->setContextProperty("userTerms", &userTerms);
    QObject::connect(&userTerms, &UserTerms::declined, app, &QCoreApplication::quit);
    if (userTerms.accepted()) {
        loadClient(view, userTerms);
    } else {
        QObject::connect(&userTerms, &UserTerms::acceptedChanged, view, [view, &userTerms]() {
            // Finish the accept button event before replacing its QML window.
            QTimer::singleShot(0, view, [view, &userTerms]() { loadClient(view, userTerms); });
        });
        view->setSource(SailfishApp::pathTo("qml/TermsGate.qml"));
    }
    view->show();
    const int result = app->exec();
    delete view;
    return result;
}
