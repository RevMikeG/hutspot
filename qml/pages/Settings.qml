/**
 * Hutspot. Copyright (C) 2018 Willem-Jan de Hoog
 *
 * License: MIT
 */


import QtQuick 2.0
import Sailfish.Silica 1.0

import "../components"
import "../Spotify.js" as Spotify
import "../SpokenAudio.js" as Spoken

Page {
    id: settingsPage

    allowedOrientations: Orientation.All

    SilicaFlickable {
        anchors.fill: parent
        contentHeight: column.height

        PullDownMenu {
            MenuItem {
                text: qsTr("Main menu")
                onClicked: app.openMainMenu()
            }
            MenuItem {
                text: qsTr("Register Librespot Credentials")
                visible: !app.useSoloist
                onClicked: app.librespot.registerCredentials()
            }
        }

        PushUpMenu {
            MenuItem {
                text: qsTr("Login")
                onClicked: spotify.doO2Auth(Spotify._scope)
            }
            MenuItem {
                text: qsTr("Refresh Token")
                onClicked: spotify.refreshToken()
            }
        }

        ListModel { id: items }

        Column {
            id: column
            width: parent.width

            PageHeader { title: qsTr("Settings") }

            Button {
                anchors.horizontalCenter: parent.horizontalCenter
                text: qsTr("About Hutspot Solo")
                onClicked: pageStack.push(Qt.resolvedUrl("About.qml"))
            }

            TextField {
                id: searchLimit
                label: qsTr("Number of results per request (limit)")
                inputMethodHints: Qt.ImhDigitsOnly
                width: parent.width
                onTextChanged: app.searchLimit.value = Math.floor(text)
                validator: IntValidator {bottom: 1; top: 50;}
            }

            TextField {
                id: searchHistoryLimit
                label: qsTr("Maximum size of Search History")
                inputMethodHints: Qt.ImhDigitsOnly
                width: parent.width
                onTextChanged: app.search_history_max_size.value = Math.floor(text)
                validator: IntValidator {bottom: 1; top: 50;}
            }

            TextSwitch {
                id: enable_connect_discovery
                text: qsTr("Enable Device Discovery")
                description: qsTr("Discover Spotify Connect Devices on your network.")
                checked: app.enable_connect_discovery.value
                onCheckedChanged: {
                    app.enable_connect_discovery.value = checked
                    app.enable_connect_discovery.sync()
                    if(checked)
                        spConnect.startMDNSService()
                    else
                        spConnect.stopMDNSService()
                }
            }

            Button {
                anchors.horizontalCenter: parent.horizontalCenter
                text: qsTr("Guided setup")
                onClicked: pageStack.push(Qt.resolvedUrl("GuidedSetup.qml"))
            }

            SectionHeader { text: qsTr("Local playback") }

            ComboBox {
                label: qsTr("Playback engine")
                currentIndex: app.useSoloist ? 1 : 0
                menu: ContextMenu {
                    MenuItem {
                        text: qsTr("Librespot (legacy)")
                        onClicked: app.selectPlaybackBackend("librespot")
                    }
                    MenuItem {
                        text: qsTr("Spotify Soloist")
                        onClicked: app.selectPlaybackBackend("soloist")
                    }
                }
            }

            TextSwitch {
                text: qsTr("Manage local playback")
                description: qsTr("Start the selected engine when Hutspot Solo launches and stop it on exit")
                checked: app.start_stop_librespot.value
                onCheckedChanged: {
                    if (checked === app.start_stop_librespot.value)
                        return
                    app.start_stop_librespot.value = checked
                    app.start_stop_librespot.sync()
                    if (checked && app.useSoloist && app.soloist.serviceAvailable && !app.soloist.serviceRunning)
                        app.soloist.start()
                }
            }

            Button {
                visible: !app.useSoloist
                anchors.horizontalCenter: parent.horizontalCenter
                enabled: app.librespot.serviceEnabled
                text: app.librespot.serviceRunning ? qsTr("Stop Librespot") : qsTr("Start Librespot")
                onClicked: {
                    if (app.librespot.serviceRunning)
                        app.librespot.stop()
                    else
                        app.librespot.start()
                }
            }

            Label {
                visible: app.useSoloist
                x: Theme.horizontalPageMargin
                width: parent.width - 2 * Theme.horizontalPageMargin
                wrapMode: Text.WordWrap
                color: Theme.secondaryColor
                text: app.soloist.statusText
            }

            Button {
                visible: app.useSoloist
                anchors.horizontalCenter: parent.horizontalCenter
                enabled: app.soloist.serviceAvailable && !app.soloist.busy
                text: app.soloist.serviceRunning ? qsTr("Stop Soloist") : qsTr("Start Soloist")
                onClicked: {
                    if (app.soloist.serviceRunning)
                        app.soloist.stop()
                    else
                        app.soloist.start()
                }
            }

            Button {
                visible: app.useSoloist
                anchors.horizontalCenter: parent.horizontalCenter
                text: qsTr("Soloist setup and updates")
                onClicked: pageStack.push(Qt.resolvedUrl("SoloistMaintenance.qml"))
            }

            Label {
                visible: app.useSoloist && app.soloist.daysRemaining !== -999
                x: Theme.horizontalPageMargin
                width: parent.width - 2 * Theme.horizontalPageMargin
                wrapMode: Text.WordWrap
                color: app.soloist.daysRemaining <= 30 ? Theme.highlightColor : Theme.secondaryColor
                text: app.soloist.daysRemaining <= 0 ? qsTr("Soloist build expired") :
                    qsTr("Soloist expires in %1 days").arg(app.soloist.daysRemaining)
            }

            TextSwitch {
                id: show_devices_page_at_startup
                text: qsTr("Show Devices page at startup")
                description: qsTr("So you can watch the devices become available")
                checked: app.show_devices_page_at_startup.value
                onCheckedChanged: {
                    app.show_devices_page_at_startup.value = checked
                    app.show_devices_page_at_startup.sync()
                }
            }

            TextField {
                id: hutspotQueueName
                label: qsTr("Queue playlist name")
                width: parent.width
                onTextChanged: {
                    if(text.length > 0) // ToDo: can we cancel an edit?
                        app.hutspot_queue_playlist_name.value = text
                }
            }

            TextField {
                id: country
                placeholderText: label
                label: qsTr("Country Code (2 characters)")
                width: parent.width
                maximumLength: 2
                inputMethodHints: Qt.ImhUppercaseOnly
                onTextChanged: {
                    if(text.length > 0)
                        app.locale_config.country = text
                }
            }

            TextSwitch {
                id: queryForMarket
                text: qsTr("Query for Market")
                description: qsTr("Show only content playable in the country associated with the user account")
                checked: app.query_for_market.value
                onCheckedChanged: {
                    app.query_for_market.value = checked
                    app.query_for_market.sync()
                }
            }

            Slider {
                id: delayPanelSlider
                width: parent.width
                minimumValue: 0
                maximumValue: 2000
                visible: app.navigation_menu_type.value === 2
                label: qsTr("Icon panel show delay")
                valueText: parseFloat(value/1000).toFixed(1) + "s"
                onReleased: app.controlpanel_show_delay.value = value
            }

            TextSwitch {
                id: confirm_un_follow_save
                text: qsTr("Confirm Un-Save/Follow")
                description: qsTr("Ask for confirmation for un-save and un-follow")
                checked: app.confirm_un_follow_save.value
                onCheckedChanged: {
                    app.confirm_un_follow_save.value = checked
                    app.confirm_un_follow_save.sync()
                }
            }

            ComboBox {
                id: navigation_menu_type
                label: qsTr("Navigation Menu Type")

                menu: ContextMenu {
                    MenuItem { text: qsTr("Page with List of Menu Items") }
                    MenuItem { text: qsTr("Menu Page attached to Playing Page") }
                    MenuItem { text: qsTr("Docked Panel with all Icons") }
                    MenuItem { text: qsTr("Docked Panel with Player Controls and Hamburger button") }
                }

                onCurrentIndexChanged: {
                    app.navigation_menu_type.value = currentIndex
                    app.navigation_menu_type.sync()
                }
            }

            TextSwitch {
                id: playing_as_attached_page
                text: qsTr("Playing as Attached Page")
                description: qsTr("Have the Playing page as an Attached Page (available on the Right)")
                checked: app.playing_as_attached_page.value
                onCheckedChanged: {
                    app.playing_as_attached_page.value = checked
                    app.playing_as_attached_page.sync()
                }
            }

            TextSwitch {
                id: handle_network_connection
                text: qsTr("Handle Network Connection")
                description: qsTr("Detect network connect/disconnect and act on it.")
                checked: app.handle_network_connection.value
                onCheckedChanged: {
                    app.handle_network_connection.value = checked
                    app.handle_network_connection.sync()
                }
            }

            SectionHeader { text: qsTr("Native media controls") }

            TextSwitch {
                text: qsTr("System media controls")
                description: qsTr("Allow lock screen, headset and system media controls for this phone.")
                checked: app.nativeMediaControls.value
                onCheckedChanged: {
                    app.nativeMediaControls.value = checked
                    app.nativeMediaControls.sync()
                }
            }
            TextSwitch {
                text: qsTr("Control remote Spotify devices")
                description: qsTr("Also expose the selected Spotify Connect device to system media controls.")
                enabled: app.nativeMediaControls.value
                checked: app.nativeRemoteControls.value
                onCheckedChanged: {
                    app.nativeRemoteControls.value = checked
                    app.nativeRemoteControls.sync()
                }
            }
            TextSwitch {
                text: qsTr("Pause when headphones disconnect")
                description: qsTr("Pause local playback when wired or Bluetooth headphones switch to the phone speaker. Reconnecting never starts playback automatically.")
                checked: app.pauseOnDisconnect.value
                onCheckedChanged: {
                    app.pauseOnDisconnect.value = checked
                    app.pauseOnDisconnect.sync()
                }
            }
            Label {
                x: Theme.horizontalPageMargin
                width: parent.width - 2 * x
                font.pixelSize: Theme.fontSizeSmall
                color: Theme.secondaryColor
                wrapMode: Text.WordWrap
                text: qsTr("Audio output: %1").arg(app.audioOutputLabel)
            }

            SectionHeader { text: qsTr("Audiobooks & podcasts") }
            ComboBox {
                width: parent.width
                label: qsTr("Skip backwards")
                currentIndex: [5,10,15,30,45,60].indexOf(Spoken.skipSeconds(app.spokenBack.value,15))
                menu: ContextMenu {
                    MenuItem { text: qsTr("%1 seconds").arg(5); onClicked: { app.spokenBack.value = 5; app.spokenBack.sync() } }
                    MenuItem { text: qsTr("%1 seconds").arg(10); onClicked: { app.spokenBack.value = 10; app.spokenBack.sync() } }
                    MenuItem { text: qsTr("%1 seconds").arg(15); onClicked: { app.spokenBack.value = 15; app.spokenBack.sync() } }
                    MenuItem { text: qsTr("%1 seconds").arg(30); onClicked: { app.spokenBack.value = 30; app.spokenBack.sync() } }
                    MenuItem { text: qsTr("%1 seconds").arg(45); onClicked: { app.spokenBack.value = 45; app.spokenBack.sync() } }
                    MenuItem { text: qsTr("%1 seconds").arg(60); onClicked: { app.spokenBack.value = 60; app.spokenBack.sync() } }
                }
            }
            ComboBox {
                width: parent.width
                label: qsTr("Skip forwards")
                currentIndex: [5,10,15,30,45,60].indexOf(Spoken.skipSeconds(app.spokenForward.value,30))
                menu: ContextMenu {
                    MenuItem { text: qsTr("%1 seconds").arg(5); onClicked: { app.spokenForward.value = 5; app.spokenForward.sync() } }
                    MenuItem { text: qsTr("%1 seconds").arg(10); onClicked: { app.spokenForward.value = 10; app.spokenForward.sync() } }
                    MenuItem { text: qsTr("%1 seconds").arg(15); onClicked: { app.spokenForward.value = 15; app.spokenForward.sync() } }
                    MenuItem { text: qsTr("%1 seconds").arg(30); onClicked: { app.spokenForward.value = 30; app.spokenForward.sync() } }
                    MenuItem { text: qsTr("%1 seconds").arg(45); onClicked: { app.spokenForward.value = 45; app.spokenForward.sync() } }
                    MenuItem { text: qsTr("%1 seconds").arg(60); onClicked: { app.spokenForward.value = 60; app.spokenForward.sync() } }
                }
            }
            TextSwitch {
                text: qsTr("Automatically continue podcasts")
                description: qsTr("Play the next unfinished episode when a podcast ends naturally on Jolla. Sleep timers and the playback queue take priority.")
                checked: app.podcastAutoNext.value
                onCheckedChanged: { app.podcastAutoNext.value = checked; app.podcastAutoNext.sync() }
            }
            ComboBox {
                width: parent.width
                visible: app.podcastAutoNext.value
                label: qsTr("Automatic episode order")
                currentIndex: Number(app.podcastNextOrder.value) === 1 ? 1 : 0
                menu: ContextMenu {
                    MenuItem { text: qsTr("Oldest to newest"); onClicked: { app.podcastNextOrder.value = 0; app.podcastNextOrder.sync() } }
                    MenuItem { text: qsTr("Newest to oldest"); onClicked: { app.podcastNextOrder.value = 1; app.podcastNextOrder.sync() } }
                }
            }

            SectionHeader { text: qsTr("Spotify authentication") }

            Label {
                visible: app.hasValidToken
                width: parent.width - 2 * Theme.horizontalPageMargin
                x: Theme.horizontalPageMargin
                wrapMode: Text.WordWrap
                color: Theme.secondaryColor
                text: spotify.playbackPositionPermission === "granted" ?
                    qsTr("Playback position permission: granted") :
                    spotify.playbackPositionPermission === "missing" ?
                    qsTr("Playback position permission: not granted. Sign in again.") :
                    qsTr("Playback position permission: unknown. Sign in again to check.")
            }

            TextField {
                id: spotifyClientId
                width: parent.width
                label: qsTr("Spotify client ID")
                placeholderText: label
                text: spotify.clientId()
                inputMethodHints: Qt.ImhNoPredictiveText | Qt.ImhNoAutoUppercase
            }

            Label {
                width: parent.width - 2 * Theme.horizontalPageMargin
                x: Theme.horizontalPageMargin
                wrapMode: Text.WordWrap
                color: Theme.secondaryColor
                text: qsTr("For personal use, enter your own Spotify developer client ID. Register http://127.0.0.1:8888/ as the redirect URI. The original registration may be restricted to approved accounts. No client secret is needed.")
            }

            Button {
                anchors.horizontalCenter: parent.horizontalCenter
                text: qsTr("Save and sign in")
                onClicked: {
                    if (spotify.setClientId(spotifyClientId.text)) {
                        spotifyClientId.text = spotify.clientId()
                        spotify.doO2Auth(Spotify._scope)
                    }
                }
            }
            Button {
                anchors.horizontalCenter: parent.horizontalCenter
                text: qsTr("Disconnect Spotify account")
                onClicked: app.showConfirmDialog(
                    qsTr("Disconnect and delete all app-local listening progress, queues, browsing and search history? Spotify playlists and the separately installed receiver are not changed. Hutspot Solo will close."),
                    function() { app.disconnectSpotifyAccount() })
            }
            Button {
                anchors.horizontalCenter: parent.horizontalCenter
                text: qsTr("Terms of use")
                onClicked: pageStack.push(Qt.resolvedUrl("Terms.qml"), {inMainApp: true})
            }
            Button {
                anchors.horizontalCenter: parent.horizontalCenter
                text: qsTr("Privacy information")
                onClicked: pageStack.push(Qt.resolvedUrl("Terms.qml"), {privacyOnly: true, inMainApp: true})
            }


        }

    }

    // The shared DockedPanel needs mouse events
    // and some ListView events
    propagateComposedEvents: true

    onStatusChanged: {
        if(status === PageStatus.Activating)
            app.dockedPanel.setHidden()
        else if(status === PageStatus.Deactivating)
            app.dockedPanel.resetHidden()

        if (status === PageStatus.Activating) {
            app.soloist.refresh()
            searchLimit.text = app.searchLimit.value
            searchHistoryLimit.text = app.search_history_max_size.value
            navigation_menu_type.currentIndex = app.navigation_menu_type.value
            hutspotQueueName.text = app.hutspot_queue_playlist_name.value
            delayPanelSlider.value = app.controlpanel_show_delay.value
            country.text = app.locale_config.country
        }
    }
}


