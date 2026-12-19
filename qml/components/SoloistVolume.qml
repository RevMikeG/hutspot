import QtQuick 2.2
import Sailfish.Silica 1.0

Column {
    id: root
    width: parent ? parent.width : 0
    visible: app.useSoloist && app.soloist.serviceRunning
    height: visible ? implicitHeight : 0
    property bool changing: false
    Label {
        x: Theme.horizontalPageMargin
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
        value: app.soloist.snapshot && typeof app.soloist.snapshot.volume === "number" ?
                   app.soloist.snapshot.volume : 0
        valueText: root.changing || app.soloist.snapshot ? Math.round(value) + "%" : qsTr("Set volume")
        onPressed: root.changing = true
        onReleased: {
            root.changing = false
            app.soloist.control(["volume", String(Math.round(value))], function(error) {
                if (error) app.showErrorMessage(null, error)
            })
        }
        Connections {
            target: app.soloist
            onSnapshotChanged: {
                if (!root.changing && app.soloist.snapshot &&
                        typeof app.soloist.snapshot.volume === "number")
                    volume.value = app.soloist.snapshot.volume
            }
        }
    }
}
