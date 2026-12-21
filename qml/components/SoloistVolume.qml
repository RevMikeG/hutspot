import QtQuick 2.2
import Sailfish.Silica 1.0

Column {
    id: root
    width: parent ? parent.width : 0
    visible: app.controller.phoneVolumeTarget
    height: visible ? implicitHeight : 0
    Label {
        x: Theme.horizontalPageMargin
        width: parent.width - 2*x
        wrapMode: Text.WordWrap
        text: qsTr("Jolla playback volume")
        color: Theme.secondaryColor
        font.pixelSize: Theme.fontSizeSmall
    }
    Slider {
        id: volume
        width: parent.width
        minimumValue: 0
        maximumValue: 100
        stepSize: 1
        enabled: app.controller.volumeAvailable
        property bool changing: false
        value: app.controller.playbackVolume
        valueText: Math.round(value) + "%"
        onPressed: changing = true
        onReleased: {
            changing = false
            app.controller.setVolume(Math.round(value))
            value = app.controller.playbackVolume
        }
        Connections {
            target: app.controller
            onPlaybackVolumeChanged: if (!volume.changing) volume.value = app.controller.playbackVolume
        }
    }
}
