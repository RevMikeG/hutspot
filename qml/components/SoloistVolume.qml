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
        text: app.controller.volumeBlocked ? qsTr("Media volume unavailable during a call") :
            app.controller.systemVolumeAvailable ? qsTr("Phone media volume") : qsTr("Receiver volume (phone media volume unavailable)")
        color: Theme.secondaryColor
        font.pixelSize: Theme.fontSizeSmall
    }
    Slider {
        id: volume
        width: parent.width
        minimumValue: 0
        maximumValue: 100
        stepSize: 1
        enabled: !app.controller.volumeBlocked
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
    // Keep the independent Spotify gain available without changing it on
    // startup or when the phone's hardware keys are pressed.
    Label {
        visible: app.controller.systemVolumeAvailable
        x: Theme.horizontalPageMargin
        text: qsTr("Spotify receiver level")
        color: Theme.secondaryColor
        font.pixelSize: Theme.fontSizeSmall
    }
    Slider {
        id: gain
        visible: app.controller.systemVolumeAvailable
        width: parent.width
        minimumValue: 0
        maximumValue: 100
        stepSize: 1
        property bool changing: false
        value: app.controller.playbackState.device.volume_percent
        valueText: Math.round(value) + "%"
        onPressed: changing = true
        onReleased: {
            changing = false
            app.controller.setReceiverVolume(Math.round(value))
        }
        Connections {
            target: app.controller.playbackState
            onDeviceChanged: if (!gain.changing) gain.value = app.controller.playbackState.device.volume_percent
        }
    }
}
