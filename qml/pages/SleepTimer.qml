/** Sleep timer for the selected receiver. License: MIT */
import QtQuick 2.0
import Sailfish.Silica 1.0
import "../SpokenAudio.js" as Spoken

Page {
    allowedOrientations: Orientation.All
    onStatusChanged: {
        if (status === PageStatus.Activating) app.dockedPanel.setHidden()
        else if (status === PageStatus.Deactivating) app.dockedPanel.resetHidden()
    }
    SilicaFlickable {
        anchors.fill: parent
        contentHeight: column.height + Theme.paddingLarge
        PullDownMenu {
            MenuItem { text: qsTr("Main menu"); onClicked: app.openMainMenu() }
        }
        Column {
            id: column
            width: parent.width
            spacing: Theme.paddingMedium
            PageHeader { title: qsTr("Sleep timer") }
            Label {
                anchors.horizontalCenter: parent.horizontalCenter
                color: Theme.highlightColor
                font.pixelSize: Theme.fontSizeLarge
                text: app.listening.sleepEndUri ? qsTr("End of current item") : app.listening.sleepSeconds > 0 ? Spoken.durationText(app.listening.sleepSeconds * 1000) : qsTr("Off")
            }
            Label {
                x: Theme.horizontalPageMargin; width: parent.width - 2*x
                color: Theme.secondaryColor
                wrapMode: Text.WordWrap
                text: qsTr("Playback will pause when the timer finishes, provided Hutspot Solo is still running and the same device is selected.")
            }
            Repeater {
                model: [15, 30, 45, 60, 90]
                Button {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: qsTr("%1 minutes").arg(modelData)
                    enabled: app.controller.localSelected || !!app.controller.getDeviceId()
                    onClicked: app.listening.startSleep(modelData)
                }
            }
            Button {
                anchors.horizontalCenter: parent.horizontalCenter
                text: qsTr("End of chapter or episode")
                enabled: app.listening.canSleepAtEnd
                onClicked: app.listening.startSleepAtEnd()
            }
            Button {
                anchors.horizontalCenter: parent.horizontalCenter
                enabled: app.listening.sleepActive
                text: qsTr("Cancel timer")
                onClicked: app.listening.cancelSleep()
            }
        }
        VerticalScrollDecorator {}
    }
}
