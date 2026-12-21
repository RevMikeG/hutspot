QT += core dbus testlib
QT -= gui
CONFIG += console c++11 testcase
TEMPLATE = app
TARGET = phonevolumetest
SOURCES += phonevolumetest.cpp ../src/phonevolume.cpp
HEADERS += ../src/phonevolume.h
