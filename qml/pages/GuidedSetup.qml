// Guided first-time setup. License: MIT
import QtQuick 2.2
import Sailfish.Silica 1.0
import "../Spotify.js" as Spotify

Page {
    allowedOrientations: Orientation.All
    SilicaFlickable {
        anchors.fill: parent
        contentHeight: content.height + Theme.paddingLarge
        PullDownMenu {
            MenuItem { text: qsTr("Main menu"); onClicked: app.openMainMenu() }
            MenuItem { text: qsTr("Settings"); onClicked: pageStack.push(Qt.resolvedUrl("Settings.qml")) }
        }
        Column {
            id: content
            width: parent.width
            spacing: Theme.paddingMedium
            PageHeader { title: qsTr("Set up Hutspot Solo") }
            SectionHeader { text: qsTr("Spotify account") }
            DetailItem {
                label: qsTr("Sign-in")
                value: app.hasValidToken && !app.accountDisconnected ? qsTr("Connected") : qsTr("Not connected")
            }
            Label {
                x: Theme.horizontalPageMargin; width: parent.width - 2*x
                wrapMode: Text.WordWrap
                text: qsTr("Create or use your personal Spotify developer application. Register http://127.0.0.1:8888/ as its redirect URI and enter the client ID below. A client secret is not required.")
            }
            Button {
                anchors.horizontalCenter: parent.horizontalCenter
                text: qsTr("Spotify developer dashboard")
                onClicked: Qt.openUrlExternally("https://developer.spotify.com/dashboard")
            }
            TextField {
                id: client
                width: parent.width
                label: qsTr("Spotify client ID")
                placeholderText: label
                text: spotify.clientId()
                inputMethodHints: Qt.ImhNoPredictiveText | Qt.ImhNoAutoUppercase
            }
            Button {
                anchors.horizontalCenter: parent.horizontalCenter
                text: qsTr("Save and sign in")
                onClicked: if (spotify.setClientId(client.text)) {
                    client.text = spotify.clientId()
                    spotify.doO2Auth(Spotify._scope)
                }
            }
            SectionHeader { text: qsTr("Listen on this phone (optional)") }
            Label {
                x: Theme.horizontalPageMargin; width: parent.width - 2*x
                wrapMode: Text.WordWrap
                text: qsTr("Install Spotify Soloist using your personal Soloist API key. Enable local controls if you want direct music, podcast and audiobook playback. You can also use Hutspot Solo without installing a local receiver.")
            }
            DetailItem {
                label: qsTr("Soloist")
                value: app.soloist.serviceRunning ? qsTr("Running") :
                    app.soloist.installationComplete ? qsTr("Installed") : qsTr("Not installed")
            }
            Button {
                anchors.horizontalCenter: parent.horizontalCenter
                text: qsTr("Soloist setup and updates")
                onClicked: {
                    app.selectPlaybackBackend("soloist")
                    pageStack.push(Qt.resolvedUrl("SoloistMaintenance.qml"))
                }
            }
            SectionHeader { text: qsTr("Choose a listening device") }
            Label {
                x: Theme.horizontalPageMargin; width: parent.width - 2*x
                wrapMode: Text.WordWrap
                text: qsTr("For initial Soloist pairing, open the official Spotify app on another device with the same account and Wi-Fi network, choose Jolla (Soloist), then start a track. Return here and open Devices. If you prefer another Connect receiver, you can select it directly.")
            }
            Button {
                anchors.horizontalCenter: parent.horizontalCenter
                enabled: app.hasValidToken && !app.accountDisconnected
                text: qsTr("Open Devices")
                onClicked: pageStack.push(Qt.resolvedUrl("Devices.qml"))
            }
            Button {
                anchors.horizontalCenter: parent.horizontalCenter
                enabled: app.hasValidToken && !app.accountDisconnected
                text: qsTr("Finish setup")
                onClicked: app.showPage("HomePage")
            }
        }
        VerticalScrollDecorator {}
    }
}
