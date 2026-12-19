QT += core network testlib
QT -= gui
CONFIG += console testcase c++11 link_pkgconfig
PKGCONFIG += openssl
INCLUDEPATH += ../src
SOURCES += authenticationtest.cpp ../src/spotify.cpp
HEADERS += ../src/spotify.h
TARGET = authenticationtest
