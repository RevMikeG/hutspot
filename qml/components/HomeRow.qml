/** Small artwork and title row for Home. License: MIT */
import QtQuick 2.2
import Sailfish.Silica 1.0

BackgroundItem {
    id: row
    property var rowData: ({})
    height: Theme.itemSizeLarge
    Image {
        id: image
        x: Theme.horizontalPageMargin
        anchors.verticalCenter: parent.verticalCenter
        width: Theme.itemSizeMedium; height: width
        source: rowData.artwork || "image://theme/icon-l-music"
        asynchronous: true; fillMode: Image.PreserveAspectFit
    }
    Column {
        anchors.left: image.right; anchors.leftMargin: Theme.paddingMedium
        anchors.right: parent.right; anchors.rightMargin: Theme.horizontalPageMargin
        anchors.verticalCenter: parent.verticalCenter
        Label {
            width: parent.width; text: rowData.name || qsTr("Untitled")
            color: row.highlighted ? Theme.highlightColor : Theme.primaryColor
            truncationMode: TruncationMode.Fade; textFormat: Text.PlainText
        }
        Label {
            width: parent.width; text: rowData.subtitle || ""; visible: text.length > 0
            font.pixelSize: Theme.fontSizeSmall; color: Theme.secondaryColor
            truncationMode: TruncationMode.Fade; textFormat: Text.PlainText
        }
    }
}
