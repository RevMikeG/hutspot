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

#include "IconProvider.h"
#include "spotify.h"
#include "spmdns.h"
#include "connect/spconnect.h"
#include "qdeclarativeprocess.h"
#include "systemutil.h"
#include "soloistaudioresource.h"
#include "soloistmaintenance.h"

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

    Spotify spotify;
    view->rootContext()->setContextProperty("spotify", &spotify);

    qmlRegisterUncreatableType<QDeclarativeProcessEnums>("org.hildon.components", 1, 0, "Processes", "");
    qmlRegisterType<QDeclarativeProcess>("org.hildon.components", 1, 0, "Process");

    // custom icon loader
    QQmlEngine *engine = view->engine();
    engine->addImageProvider(QLatin1String("hutspot-icons"), new IconProvider);

    SPMDNS spMdns;
    view->rootContext()->setContextProperty("spMdns", &spMdns);

    SPConnect spConnect;
    view->rootContext()->setContextProperty("spConnect", &spConnect);

    qmlRegisterUncreatableType<SystemUtilEnums>("SystemUtils", 1, 0, "SystemUtils", "");
    SystemUtil systemUtil;
    view->rootContext()->setContextProperty("sysUtil", &systemUtil);

    SoloistAudioResource soloistAudioResource;
    view->rootContext()->setContextProperty("soloistAudioResource", &soloistAudioResource);

    const QUrl maintenanceUrl = SailfishApp::pathTo("tools/maintain-soloist.sh");
    SoloistMaintenance soloistMaintenance(maintenanceUrl.isLocalFile() ? maintenanceUrl.toLocalFile() : maintenanceUrl.toString());
    view->rootContext()->setContextProperty("soloistMaintenance", &soloistMaintenance);

    view->setSource(SailfishApp::pathTo("qml/hutspot.qml"));
    view->show();

    return app->exec();
}

