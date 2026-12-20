import QtQuick 2.0
import Sailfish.Silica 1.0
import "pages"

// This is the only application window loaded before acceptance. No Spotify,
// discovery, receiver, controller, player or listening state objects exist here.
ApplicationWindow {
    id: gate
    initialPage: Component { Terms { mandatory: true } }
    cover: CoverBackground {
        Label {
            anchors.centerIn: parent
            width: parent.width - 2 * Theme.paddingMedium
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.WordWrap
            text: qsTr("Hutspot Solo")
        }
    }
}
