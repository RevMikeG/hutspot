import QtQuick 2.2
import Sailfish.Silica 1.0

// A real page-local control bar, rather than an application-wide gesture panel.
PanelBackground {
    id: panel
    implicitHeight: Theme.itemSizeLarge
    property string defaultImageSource: "image://theme/icon-l-music"
    readonly property real duration: app.controller.currentItem ? Number(app.controller.currentItem.duration_ms) || 0 : 0
    readonly property real fraction: duration > 0 ?
        Math.max(0, Math.min(1, (Number(app.controller.currentPosition) || 0) / duration)) : 0
    readonly property bool canControl: app.controller.localTransport || app.hasValidToken

    Rectangle {
        id: progress
        anchors.top: parent.top
        anchors.left: parent.left
        width: parent.width * panel.fraction
        height: Theme.paddingSmall
        color: Theme.secondaryColor
    }

    Row {
        id: row
        anchors.top: progress.bottom
        anchors.bottom: parent.bottom
        anchors.left: parent.left
        anchors.right: parent.right
        readonly property real itemWidth: width / 5

        Item {
            width: row.itemWidth
            height: row.height
            Image {
                anchors.centerIn: parent
                width: Math.min(parent.width, parent.height) * 0.9
                height: width
                fillMode: Image.PreserveAspectFit
                source: app.controller.getCoverArt(panel.defaultImageSource, true)
            }
        }

        IconButton {
            width: row.itemWidth
            height: row.height
            enabled: panel.canControl
            icon.source: "image://theme/icon-m-previous"
            onClicked: app.controller.previous()
        }

        IconButton {
            width: row.itemWidth
            height: row.height
            enabled: panel.canControl
            icon.source: app.controller.currentPlaying ?
                         "image://theme/icon-l-pause" : "image://theme/icon-l-play"
            onClicked: app.controller.playPause()
        }

        IconButton {
            width: row.itemWidth
            height: row.height
            enabled: panel.canControl
            icon.source: "image://theme/icon-m-next"
            onClicked: app.controller.next()
        }

        IconButton {
            width: row.itemWidth
            height: row.height
            icon.source: "image://theme/icon-m-menu"
            onClicked: app.openMainMenu()
        }
    }
}
