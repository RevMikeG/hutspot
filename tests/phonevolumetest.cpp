#include <QtTest>
#include "../src/phonevolume.h"

class PhoneVolumeTest : public QObject {
    Q_OBJECT
private slots:
    void stepMapping() {
        QCOMPARE(PhoneVolume::stepPercent(11, 0), 0);
        QCOMPARE(PhoneVolume::stepPercent(11, 4), 40);
        QCOMPARE(PhoneVolume::stepPercent(11, 10), 100);
        QCOMPARE(PhoneVolume::stepPercent(1, 0), -1);
        QCOMPARE(PhoneVolume::stepPercent(11, 11), -1);
        QCOMPARE(PhoneVolume::percentStep(11, 46), uint(5));
        QCOMPARE(PhoneVolume::percentStep(11, -8), uint(0));
        QCOMPARE(PhoneVolume::percentStep(11, 108), uint(10));
    }
    void disabledDoesNotWrite() {
        PhoneVolume volume;
        QVERIFY(!volume.enabled());
        QVERIFY(!volume.available());
        volume.setPercent(100);
        QCOMPARE(volume.percent(), 0);
    }
};

QTEST_GUILESS_MAIN(PhoneVolumeTest)
#include "phonevolumetest.moc"
