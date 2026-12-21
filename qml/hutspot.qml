/**
 * Copyright (C) 2018 Willem-Jan de Hoog
 * Copyright (C) 2018 Maciej Janiszewski
 *
 * License: MIT
 */

import QtQuick 2.0
import Sailfish.Silica 1.0
import QtQml 2.2

import org.nemomobile.configuration 1.0
import org.nemomobile.dbus 2.0
import Sailfish.Media 1.0
import org.hildon.components 1.0

import "Spotify.js" as Spotify
import "Util.js" as Util
import "NativePlayback.js" as Native

import "cover"
import "pages"
import "components"

ApplicationWindow {
    id: app

    property bool lightTheme: {
	try {
            if (Theme.colorScheme !== Theme.LightOnDark)
                return true
        } catch (e) {}
        return false
    }

    property alias listening: listening
    ListeningController { id: listening }
    property alias controller: spotifyController
    SpotifyController {
        id: spotifyController
    }

    property alias spotifyDataCache: spotifyDataCache
    SpotifyDataCache {
        id: spotifyDataCache
    }

    GlassyBackground {
        z: -1
        id: glassyBackground
        property bool showTrackInfo: true
        anchors.fill: parent
        sourceSize.height: parent.height
        source: app.controller.getCoverArt("", showTrackInfo)
        visible: source !== ""
        // TODO: make some cool transitions
        state: "Hidden"
        opacity: 0
        states: [
            State {
                name: "Hidden"
                PropertyChanges { target: glassyBackground; opacity: 0}
            },
            State {
                name: "Visible"
                PropertyChanges { target: glassyBackground; opacity: 1}
            }
        ]

        transitions: [
            Transition {
                from: "Hidden"
                to: "Visible"
                NumberAnimation {
                    target: glassyBackground
                    duration: 500
                    from: 0
                    to: 1
                    properties: "opacity"
                }
            },
            Transition {
                from: "Visible"
                to: "Hidden"
                NumberAnimation {
                    target: glassyBackground
                    duration: 500
                    from: 1
                    to: 0
                    properties: "opacity"
                }
            }
        ]
    }
    property alias glassyBackground: glassyBackground

    property string connectionText: qsTr("connecting")
    property alias searchLimit: searchLimit

    property alias selected_search_targets: selected_search_targets
    property alias start_stop_librespot: start_stop_librespot
    property alias confirm_un_follow_save: confirm_un_follow_save
    property alias navigation_menu_type: navigation_menu_type
    property alias playing_as_attached_page: playing_as_attached_page
    property alias history_store: history_store
    property alias genre_seeds: genre_seeds
    property alias recommended_attributes: recommended_attributes
    property alias current_item_classes: current_item_classes
    property alias search_history: search_history
    property alias search_history_max_size: search_history_max_size
    property alias query_for_market: query_for_market
    property alias hutspot_queue_playlist_name: hutspot_queue_playlist_name
    property alias enable_connect_discovery: enable_connect_discovery
    property alias show_devices_page_at_startup: show_devices_page_at_startup
    property alias handle_network_connection: handle_network_connection
    property alias nativeMediaControls: nativeMediaControls
    property alias nativeRemoteControls: nativeRemoteControls
    property alias pauseOnDisconnect: pauseOnDisconnect
    property alias spokenBack: spokenBack
    property alias spokenForward: spokenForward
    property alias podcastAutoNext: podcastAutoNext
    property alias podcastNextOrder: podcastNextOrder
    readonly property bool spotifyNetworkAvailable: !handle_network_connection.value ||
        networkConnection.networkConnected !== Util.NetworkState.Disconnected
    readonly property bool webPlaybackAllowed: hasValidToken && spotifyNetworkAvailable
    onSpotifyNetworkAvailableChanged: Spotify._networkAvailable = spotifyNetworkAvailable
    property alias controlpanel_show_delay: controlpanel_show_delay
    property alias logging_flags: logging_flags
    property alias locale_config: locale_config

    property alias deviceId: deviceId
    property alias deviceName: deviceName

    property alias queue: queue
    property alias playingPage: playingPage
    property alias librespot: librespot
    property alias soloist: soloist
    readonly property bool useSoloist: playback_backend.value === "soloist"

    function selectPlaybackBackend(backend) {
        if (backend !== "soloist" && backend !== "librespot")
            return
        if (playback_backend.value === backend)
            return
        listening.userSelection()
        var wasSoloist = useSoloist
        playback_backend.value = backend
        playback_backend.sync()
        if (start_stop_librespot.value) {
            if (wasSoloist && soloist.serviceAvailable)
                soloist.stop()
            else if (!wasSoloist && librespot.serviceRunning)
                librespot.stop()
            if (backend === "soloist") {
                if (soloist.serviceAvailable && !soloist.serviceRunning)
                    soloist.start()
                else
                    soloist.refresh()
            } else if (librespot.serviceEnabled && hasValidToken) {
                librespot.start()
            }
        }
    }

    function stopManagedPlayback() {
        if (accountDisconnected) return
        listening.saveCurrent()
        if (!start_stop_librespot.value)
            return
        if (useSoloist) {
            if (soloist.serviceAvailable)
                soloist.stop()
        } else {
            librespot.stop()
        }
    }
    property string playerName: "Hutspot Solo"

    property var doBeforeStart: doBeforeStart

    allowedOrientations: Orientation.All

    // seeds for recommendations
    property alias seedsModel: seedsModel
    ListModel {
        id: seedsModel
    }

    function useAsSeeds(playlist) {
        getPlaylistTracks(playlist.id, {offset: 0, limit: 5}, function(error, data) {
            if(data) {
                seedsModel.clear()
                try {
                    //console.log("useAsSeeds: number of PlaylistTracks: " + data.items.length)
                    for(var i=0;i<data.items.length;i++) {
                        seedsModel.append({type: Spotify.ItemType.Track,
                                           stype: Spotify.ItemType.Playlist,
                                           name: data.items[i].track.name,
                                           saved: false,
                                           item: data.items[i].track})
                    }
                } catch (err) {
                    console.log("useAsSeeds: "+ err)
                }
            } else {
                console.log("useAsSeeds: No Data for getPlaylistTracks")
            }
        })
    }

    cover: CoverPage {
        id: cover
    }

    Messagebox {
        id: msgBox
    }

    Playing {
        id: playingPage
    }

    /*NavigationMenu {
        id: navigationMenuPage
    }*/

    property int _attachedPage: 0 // 0 for playingPage, 1 for navigationMenuPage

    function openMainMenu() {
        if (!pageStack.currentPage || pageStack.busy ||
                pageStack.currentPage.objectName === "NavigationMenuDialog") return
        var dialog = pageStack.push(Qt.resolvedUrl("components/NavigationMenuDialog.qml"))
        if (!dialog) return
        dialog.done.connect(function() {
            if (dialog.selectedMenuItem > -1)
                app.doSelectedMenuItem(dialog.selectedMenuItem)
        })
    }

    function showPage(pageName) {
        var page
        switch(pageName) {
        case 'PlayingPage':
            // when not having the Playing page as attached page
            // pop all pages above playing page or add it
            var pPage = pageStack.find(function(page) {
                return page.objectName === "PlayingPage"
            })
            if(pPage !== null)
                pageStack.pop(pPage)
            else
                pageStack.push(playingPage)
            break;
        case 'HomePage':
            pageStack.clear()
            page = pageStack.push(Qt.resolvedUrl("pages/Home.qml"))
            break;
        case 'NewReleasePage':
            pageStack.clear()
            page = pageStack.push(Qt.resolvedUrl("pages/NewAndFeatured.qml"))
            break;
        case 'PlaylistsPage':
            pageStack.clear()
            page = pageStack.push(Qt.resolvedUrl("pages/Playlists.qml"))
            break;
        case 'MyStuffPage':
            pageStack.clear()
            page = pageStack.push(Qt.resolvedUrl("pages/MyStuff.qml"))
            break;
        case 'TopStuffPage':
            pageStack.clear()
            page = pageStack.push(Qt.resolvedUrl("pages/TopStuff.qml"))
            break;
        case 'SearchPage':
            pageStack.clear()
            page = pageStack.push(Qt.resolvedUrl("pages/Search.qml"))
            break;
        case 'SpokenAudioPage':
            // Spoken audio is a child of the current browsing page, not an app root.
            if (pageStack.currentPage && pageStack.currentPage.objectName === "SpokenAudioPage" &&
                    !pageStack.currentPage.detail)
                return
            pushPage(Util.HutspotPage.SpokenAudio, {})
            return;
        case 'GenreMoodPage':
            pageStack.clear()
            page = pageStack.push(Qt.resolvedUrl("pages/GenreMood.qml"))
            break;
        case 'HistoryPage':
            pageStack.clear()
            page = pageStack.push(Qt.resolvedUrl("pages/History.qml"))
            break;
        case 'RecommendedPage':
            pageStack.clear()
            page = pageStack.push(Qt.resolvedUrl("pages/Recommended.qml"))
            break;
        default:
            return
        }
        if(playing_as_attached_page.value)
            pageStack.pushAttached(playingPage)
        firstPage.value = pageName
    }

    function loadFirstPage() {
        // A new or explicitly disconnected installation lets the user supply
        // their own client ID before starting browser authorisation.
        if (!spotify.isLinked() || accountDisconnected) {
            pageStack.replace(Qt.resolvedUrl("pages/GuidedSetup.qml"), {}, PageStackAction.Immediate)
            return
        }
        var pageUrl = undefined
        switch(firstPage.value) {
        case "":
        case "HomePage":
            pageUrl = Qt.resolvedUrl("pages/Home.qml")
            break;
        default:
        case "PlayingPage":
            // when not having the Playing page as attached page
            if(!playing_as_attached_page.value)
                pageUrl = Qt.resolvedUrl("pages/Playing.qml")
            else
                pageUrl = Qt.resolvedUrl("pages/MyStuff.qml")
            break;
        case "NewReleasePage":
            pageUrl = Qt.resolvedUrl("pages/NewAndFeatured.qml")
            break;
        case "PlaylistsPage":
            pageUrl = Qt.resolvedUrl("pages/Playlists.qml")
            break;
        case "MyStuffPage":
            pageUrl = Qt.resolvedUrl("pages/MyStuff.qml")
            break;
        case "TopStuffPage":
            pageUrl = Qt.resolvedUrl("pages/TopStuff.qml")
            break;
        case "SearchPage":
            pageUrl = Qt.resolvedUrl("pages/Search.qml")
            break;
        case 'SpokenAudioPage':
            // Migrate the saved root from older releases to a navigable page.
            firstPage.value = "SearchPage"
            firstPage.sync()
            pageUrl = Qt.resolvedUrl("pages/Search.qml")
            break;
        case 'GenreMoodPage':
            pageUrl = Qt.resolvedUrl("pages/GenreMood.qml")
            break;
        case 'HistoryPage':
            pageUrl = Qt.resolvedUrl("pages/History.qml")
            break;
        case 'RecommendedPage':
            pageUrl = Qt.resolvedUrl("pages/Recommended.qml")
            break;
        }
        if(pageUrl !== undefined ) {
            // load first page
            pageStack.replace(Qt.resolvedUrl(pageUrl), {}, PageStackAction.Immediate)
            // attach playing page if needed
            if(playing_as_attached_page.value)
                pageStack.pushAttached(playingPage)
            // show the Devices page if needed
            if(show_devices_page_at_startup.value)
                doSelectedMenuItem(Util.HutspotMenuItem.ShowDevicesPage)
        }
    }

    // when using menu dialog
    function doSelectedMenuItem(selectedIndex) {
        switch(selectedIndex) {
        case Util.HutspotMenuItem.ShowPlayingPage:
            app.showPage('PlayingPage')
            break
        case Util.HutspotMenuItem.ShowHomePage:
            app.showPage('HomePage')
            break
        case Util.HutspotMenuItem.ShowNewReleasePage:
            app.showPage('NewReleasePage')
            break
        case Util.HutspotMenuItem.ShowContinueListeningPage:
            pageStack.push(Qt.resolvedUrl("pages/ContinueListening.qml"))
            break
        case Util.HutspotMenuItem.ShowQueuePage:
            pageStack.push(Qt.resolvedUrl("pages/PlaybackQueue.qml"))
            break
        case Util.HutspotMenuItem.ShowSleepTimerPage:
            pageStack.push(Qt.resolvedUrl("pages/SleepTimer.qml"))
            break
        case Util.HutspotMenuItem.ShowPlaylistsPage:
            app.showPage('PlaylistsPage')
            break
        case Util.HutspotMenuItem.ShowMyStuffPage:
            app.showPage('MyStuffPage')
            break
        case Util.HutspotMenuItem.ShowTopStuffPage:
            app.showPage('TopStuffPage')
            break
        case Util.HutspotMenuItem.ShowGenreMoodPage:
            app.showPage('GenreMoodPage')
            break
        case Util.HutspotMenuItem.ShowHistoryPage:
            app.showPage('HistoryPage')
            break
        case Util.HutspotMenuItem.ShowRecommendedPage:
            app.showPage('RecommendedPage')
            break
        case Util.HutspotMenuItem.ShowSearchPage:
            app.showPage('SearchPage')
            break
        case Util.HutspotMenuItem.ShowSpokenAudioPage:
            app.showPage('SpokenAudioPage')
            break
        case Util.HutspotMenuItem.ShowDevicesPage:
            pageStack.push(Qt.resolvedUrl("pages/Devices.qml"))
            break
        case Util.HutspotMenuItem.ShowSettingsPage:
            pageStack.push(Qt.resolvedUrl("pages/Settings.qml"))
            break
        case Util.HutspotMenuItem.ShowAboutPage:
            pageStack.push(Qt.resolvedUrl("pages/About.qml"))
            break;
        }
    }

    //
    // 0: Album, 1: Artist, 2: Playlist
    function pushPage(type, options, fromPlaying) {
        var pageUrl = undefined
        switch(type) {
        case Util.HutspotPage.Album:
            pageUrl = "pages/Album.qml"
            break
        case Util.HutspotPage.Artist:
            pageUrl = "pages/Artist.qml"
            break
        case Util.HutspotPage.Playlist:
            pageUrl = "pages/Playlist.qml"
            break
        case Util.HutspotPage.SpokenAudio:
            pageUrl = "pages/SpokenAudio.qml"
            break
        case Util.HutspotPage.GenreMoodPlaylist:
            pageUrl = "pages/GenreMoodPlaylist.qml"
            break
        }

        // if the pushPage is called from the Playing page and the Playing page
        // is an attached page we need to go to the parent first
        if(fromPlaying) {
            if(playing_as_attached_page.value)
                pageStack.navigateBack(PageStackAction.Immediate)
        }

        if(pageUrl !== undefined ) {
            pageStack.push(Qt.resolvedUrl(pageUrl), options, PageStackAction.Immediate)
            if(playing_as_attached_page.value)
                pageStack.pushAttached(playingPage)
        }
    }

    function setPlayingAsAttachedPage() {
        pageStack.pushAttached(playingPage)
        _attachedPage = 0
    }

    function setMenuAsAttachedPage() {
        //navigationMenuPage.selectedMenuItem = -1
        //navigationMenuPage._currentIndex = -1
        //pageStack.pushAttached(navigationMenuPage)
        pageStack.pushAttached(Qt.resolvedUrl("pages/NavigationMenu.qml"))
        _attachedPage = 1
    }

    function showErrorMessage(error, text) {
        text = text || qsTr("Spotify request")
        var msg
        if(error) {
            if(error.hasOwnProperty('status') && error.hasOwnProperty('message'))
                msg = text + ":" + error.status + ":" + error.message
            else
                msg = text + ": " + error
        } else
            msg = text
        msgBox.showMessage(msg, 3000)
    }

    function setDevice(id, name, callback) {
        listening.userSelection()
        if (useSoloist && name === "Jolla (Soloist)" && soloist.localControlConfigured && soloist.serviceRunning) {
            soloist.activateReceiver(function(error, state) {
                if (error || !state || !state.is_active) {
                    showErrorMessage(null, error || qsTr("Soloist did not confirm activation."))
                    return
                }
                if (accountDisconnected || !useSoloist || !soloist.serviceRunning) return
                controller.pendingLocalSeek = null
                controller.selectLocalPlayback(null)
                controller.updateLocalState(state)
                if (callback) callback(null, state)
                controller.reloadDevices()
            })
            return
        }
        var newId = id
        var newName = name
        controller.remoteTransferPending = true
        controller.remoteTransferAt = Date.now()
        Spotify.transferMyPlayback([id],{}, function(error, data) {
            controller.remoteTransferPending = false
            controller.remoteTransferAt = Date.now()
            if(!error) {
                deviceId.value = newId
                deviceName.value = newName
                // A deliberate transfer to another Connect device must end
                // the local override; selecting Soloist keeps it active.
                controller.explicitlyLocal = (newName === "Jolla (Soloist)")
                controller.pendingLocalSeek = null
                deviceId.sync()
                deviceName.sync()
                controller.refreshPlaybackState()
                if (callback) callback(null, data)
            } else
                showErrorMessage(error, qsTr("Failed to transfer to") + " " + deviceName.value)
        })
    }

    readonly property bool accountDisconnected: spotify.signedOut

    // Disconnecting is explicit and destructive only to app-local personal
    // data, not to Spotify library items or the separately managed receiver.
    function disconnectSpotifyAccount() {
        spotify.disconnectAccount()
        Spotify.setAccessToken(null)
        Spotify._username = null
        id = ""
        uri = ""
        display_name = ""
        product = ""
        followers = ""
        listening.clearStoredListeningData()
        clearHistory()
        history_store.sync()
        spConnect.stopMDNSService()
        search_history.value = []
        search_history.sync()
        genre_seeds.value = []
        genre_seeds.sync()
        deviceId.value = ""
        deviceName.value = ""
        deviceId.sync()
        deviceName.sync()
        controller.explicitlyLocal = false
        controller.localConnectAliasId = ""
        controller.verifiedLocalDeviceId = ""
        controller.selectedSpokenEntry = null
        controller.pendingLocalSeek = null
        controller.playbackState.clearState(null)
        // End the process to discard all in-memory page models and in-flight
        // API replies. A separate receiver remains configured.
        Qt.quit()
    }

    function startSpotify() {
        if (accountDisconnected || !spotify.isLinked()) return
        if (spotifyNetworkAvailable) spotify.refreshToken()

        history = history_store.value

        // start discovery
        if(enable_connect_discovery.value)
            spConnect.startMDNSService()
    }

    onHasValidTokenChanged: {
        if(!useSoloist && start_stop_librespot.value) {
            if(librespot.serviceEnabled) {
                if(hasValidToken) {
                    librespotAtStart.notifyHappend(librespotAtStart.validTokenMask)
                }
                // ToDo: stop Librespot if the token becomes invalid?
            }
        }
    }

    Item {
        id: librespotAtStart

        readonly property int validTokenMask: 0x01
        readonly property int deviceListReadyMask: 0x02

        readonly property int triggerMask: 0x03
        property int happendMask: 0

        function notifyHappend(event) {
            happendMask |= event
            if((happendMask & triggerMask) === triggerMask) {
                // only do something when wished for
                if(useSoloist || !start_stop_librespot.value)
                    return
                if(!librespot.serviceRunning) {
                    console.log("Librespot is not running so start it")
                    librespot.start()
                } else {
                    if(!isLibrespotInDevicesList()) {
                        console.log("Librespot is not in the devices list so try to re-register it")
                        if(librespot.hasLibrespotCredentials()) {
                            var ls = isLibrespotInDiscoveredList()
                            if(ls !== null)
                                librespot.addUser(ls)
                            else
                                console.log("Librespot not present in discovered list")
                        } else {
                            console.log("no credentials available so restart and hope for the best...")
                            librespot.start()
                        }
                    } else
                        // it is in the devices list now check if it is the current one
                        handleCurrentDevice()
                }
            }
        }
    }

    // thanks to harbour-storeman.qml
    Connections {
        target: __quickWindow
        onClosing: stopManagedPlayback()
    }

    property int tokenExpireTime: 0 // seconds from epoch
    property bool refreshWarningShown: false
    property bool webRequestsPending: false
    Timer {
        interval: 5000
        repeat: true
        running: webRequestsPending
        onTriggered: Spotify.expireRequests(Date.now())
    }
    function handleRejectedToken() {
        hasValidToken = false
        tokenExpireTime = 0
        connectionText = qsTr("Reconnecting…")
        if (!accountDisconnected && spotifyNetworkAvailable && spotify.isLinked()) spotify.refreshToken()
    }
    Timer {
        id: refreshTokenTimer
        interval: 60*1000
        running: !accountDisconnected
        repeat: true
        onTriggered: {
            if (accountDisconnected || !spotify.isLinked()) return
            var diff = tokenExpireTime - (Date.now() / 1000)
            if (diff <= 0) {
                hasValidToken = false
                Spotify.setAccessToken(null)
            }
            if (spotifyNetworkAvailable && (!hasValidToken || diff < 10*60)) spotify.refreshToken()
        }
    }

    property bool hasValidToken: false

    Connections {
        target: spotify

        onExtraTokensReady: { // (const QVariantMap &extraTokens);
            // extraTokens
            //   scope: ""
            //   token_type: "Bearer"
        }

        onLinkingFailed: {
            console.log("Connections.onLinkingFailed")
            app.connectionText = qsTr("Disconnected")
            Spotify.setAccessToken(null)
            app.hasValidToken = false
            app.tokenExpireTime = 0
        }

        onAuthenticationError: {
            app.showErrorMessage(message, qsTr("Spotify authentication"))
        }

        onLinkingSucceeded: {
            console.log("Connections.onLinkingSucceeded")
            Spotify.setAccessToken(spotify.getToken())
            refreshWarningShown = false
            Spotify._username = spotify.getUserName()
            tokenExpireTime = spotify.getExpires()
            var date = new Date(tokenExpireTime*1000)
            console.log("expires on: " + date.toDateString() + " " + date.toTimeString())
            app.connectionText = qsTr("Connected")
            app.hasValidToken = tokenExpireTime > Date.now() / 1000
            if (enable_connect_discovery.value) spConnect.startMDNSService()
            history = history_store.value
            loadUser()
        }

        onLinkedChanged: {
            if (!spotify.isLinked()) {
                Spotify.setAccessToken(null)
                app.hasValidToken = false
                app.tokenExpireTime = 0
                app.connectionText = qsTr("Disconnected")
            }
        }

        onRefreshFinished: {
            if (errorCode !== 0) {
                if (!spotify.isLinked()) return // permanent failure already reported by authenticationError
                hasValidToken = !Spotify.isTokenRejected() && !!Spotify._accessToken &&
                    spotify.getExpires() > Date.now() / 1000
                tokenExpireTime = hasValidToken ? spotify.getExpires() : 0
                if (!hasValidToken) connectionText = qsTr("Reconnecting…")
                if (!refreshWarningShown && Qt.application.active) {
                    refreshWarningShown = true
                    showErrorMessage(errorString, qsTr("Spotify connection interrupted"))
                }
            } else refreshWarningShown = false
        }

        onOpenBrowser: {
            if (!Qt.openUrlExternally(url))
                spotify.cancelLogin()
        }

        onCloseBrowser: {
            //loadFirstPage()
        }
    }

    signal devicesChanged()

    onDevicesChanged: {
        if (useSoloist)
            return
        // for logging Librespot discovery
        var ls = isLibrespotInDiscoveredList()
        if(ls !== null) {
            if(logging_flags.discovery)console.log("onDevicesChanged: " + (ls!==null)?"Librespot is discovered":"not yet")
            if(!isLibrespotInDevicesList()) {
                if(logging_flags.discovery)console.log("Librespot is not in the devices list")
                // maybe the list needs to be updated
                if(hasValidToken)
                    spotifyController.checkForNewDevices()
            } else {
                if(logging_flags.discovery)console.log("Librespot is already in the devices list")
            }
        }
        //handleCurrentDevice()
    }

    function handleCurrentDevice() {
        // check if our current device is in the list and if it is active
        var i
        for(i=0;i<spotifyController.devices.count;i++) {
            var device = spotifyController.devices.get(i)
            if(device.name === deviceName.value) {
                if(logging_flags.discovery)console.log("onDevicesChanged found current: " + JSON.stringify(device))
                // Now we want to make sure it is our 'current' Spotify device.
                // How do we know what Spotify thinks our current device is?
                // According to the documentation it should be device.is_active
                // For now we check if the device name of the playback state matches
                // and if it is 'active'.
                // If it does not it means we have to transfer.
                // (first I used 'id' instead of 'name' but that can change due to Spotify)
                if(device.name !== spotifyController.playbackState.device.name
                   && !spotifyController.playbackState.device.is_active) {
                    console.log("Will try to set device to [" + device.name + "] is_active=" + device.is_active + ", pbs.device.name=" + spotifyController.playbackState.device.name)
                    // device still needs to be selected
                    setDevice(device.id, device.name, function(error, data){
                        // no refresh since it might keep on recursing
                        if(error)
                            console.log("Failed to set device [" + deviceName.value + "] as current: " + error)
                        else
                            console.log("Set device [" + deviceName.value + "] as current")
                    })
                } else {
                    if(logging_flags.discovery) {
                        console.log("Device [" + deviceName.value + "] already in playbackState.")
                        console.log("  id: " + deviceId.value + ", pbs id: " + spotifyController.playbackState.device.id)
                    }
                }
                break
            }
        }
    }

    property var foundDevices: []     // the device info queried by getInfo
    property var connectDevices: ({}) // the device info discovered by mdns

    Connections {
        target: spMdns
        onServiceAdded: {
            if(logging_flags.discovery)console.log("onServiceAdded: " + JSON.stringify(serviceJSON,null,2))
            var mdns = JSON.parse(serviceJSON)
            connectDevices[mdns.name] = mdns
        }
        onServiceUpdated: {
            if(logging_flags.discovery)console.log("onServiceUpdated: " + JSON.stringify(serviceJSON,null,2))
            for(var deviceName in connectDevices) {
                var device = connectDevices[deviceName]
                var mdns = JSON.parse(serviceJSON)
                if(device.name === mdns.name) {
                    connectDevices[mdns.name] = mdns
                    devicesChanged()
                    break
                }
            }
        }
        onServiceRemoved: {
            if(logging_flags.discovery)console.log("onServiceRemoved: " + name)
            for(var deviceName in connectDevices) {
                var device = connectDevices[deviceName]
                if(device.name === name) {
                    delete connectDevices[deviceName]
                    // ToDo also delete from foundDevices
                    devicesChanged()
                    break
                }
            }
        }
        onServiceResolved: {
            if(logging_flags.discovery)console.log("onServiceResolved: " + name + " -> " + address)
            for(var deviceName in connectDevices) {
                var device = connectDevices[deviceName]
                if(device.host === name) {
                    device.ip = address
                    Util.deviceInfoRequestMDNS(device, function(error, data) {
                        if(data) {
                            //console.log(JSON.stringify(data,null,2))
                            data.deviceInfo = device
                            var replaced = 0
                            for(var i=0;i<foundDevices.length;i++) {
                              if(foundDevices[i].remoteName === data.remoteName) {
                                  foundDevices[i] = data
                                  replaced = 1
                              }
                            }
                            if(!replaced)
                                foundDevices.push(data)
                            devicesChanged()
                        }
                    })
                    break
                }
            }
        }
    }

    property string id: "" // spotify user id
    property string uri: ""
    property string display_name: ""
    property string product: ""
    property string followers: ""

    function loadUser() {
        var requestedToken = Spotify._accessToken
        Spotify.getMe({}, function(error, data) {
            if (accountDisconnected || !app.hasValidToken || requestedToken !== Spotify._accessToken) return
            if(data) {
                try {
                    id = data.id
                    uri = data.uri
                    display_name = data.display_name
                    product = data.product
                    followers = data.followers.total
                } catch (err) {
                    console.log(err)
                }
            } else {
                console.log("No Data for getMe")
            }
        })
        controller.refreshPlaybackState();
    }

    function getPlaylist(playlistId, callback) {
        Spotify.getPlaylist(playlistId, {}, function(error, data) {
            if(callback)
                callback(error, data)
        })
    }

    signal playlistEvent(var event)

    function editPlaylistDetails(playlist, callback) {
        var ms = pageStack.push(Qt.resolvedUrl("components/CreatePlaylist.qml"),
                                {titleText: qsTr("Edit Playlist Details"),
                                 name: playlist.name, description: playlist.description,
                                 publicPL: !!playlist['public'], collaborativePL: !!playlist.collaborative} );
        ms.accepted.connect(function() {
            if(ms.name && ms.name.length > 0) {
                var options = {name: ms.name,
                               'public': ms.publicPL,
                               collaborative: ms.collaborativePL}
                options.description = ms.description || ""
                Spotify.changePlaylistDetails(playlist.id, options, function(error, data) {
                    if(callback)
                        callback(error, data)
                    if(!error) {
                        var ev = new Util.PlayListEvent(Util.PlaylistEventType.ChangedDetails,
                                                        playlist.id, playlist.snapshot_id)
                        ev.newDetails = options
                        playlistEvent(ev)
                    } else showErrorMessage(error, qsTr("Could not edit playlist"))
                })
            }
        })
    }

    function addToPlaylist(track) {

        var ms = pageStack.push(Qt.resolvedUrl("components/PlaylistPicker.qml"),
                                { label: qsTr("Select a Playlist") } );
        ms.accepted.connect(function() {
            if(ms.selectedItem && ms.selectedItem.item) {
                Spotify.addTracksToPlaylist(ms.selectedItem.item.id,
                                            [track.uri], {}, function(error, data) {
                    if(!error && data) {
                        var ev = new Util.PlayListEvent(Util.PlaylistEventType.AddedTrack,
                                                        ms.selectedItem.item.id, data.snapshot_id)
                        ev.trackId = track.id || track.itemId
                        ev.trackUri = track.uri
                        playlistEvent(ev)
                        showErrorMessage(null, qsTr("Added to playlist"))
                    } else
                        showErrorMessage(error, qsTr("Could not add to playlist"))
                    console.log(track.name + "\" to \"" + ms.selectedItem.item.name + "\"")
                })
            }
        })
    }

    function removeFromPlaylist(playlist, track, position, callback) {
        // Spotify's current API removes by URI, not by row position.
        app.showConfirmDialog(qsTr("Remove all occurrences of %1 from this playlist?").arg(track.name),
            function() {
                var uri = track.linked_from ? track.linked_from.uri : track.uri
                removeTracksFromPlaylistUsingCurl(playlist.id, playlist.snapshot_id, [uri], [], function(error, data) {
                    if (callback) callback(error, data)
                    if (error) {
                        showErrorMessage(error, qsTr("Could not remove playlist item"))
                        return
                    }
                    var ev = new Util.PlayListEvent(Util.PlaylistEventType.RemovedTrack, playlist.id, data.snapshot_id)
                    ev.trackId = track.id
                    playlistEvent(ev)
                })
            })
    }

    function createPlaylist(callback) {
        var ms = pageStack.push(Qt.resolvedUrl("components/CreatePlaylist.qml"),
                                {} );
        ms.accepted.connect(function() {
            if(ms.name && ms.name.length > 0) {
                var options = {name: ms.name,
                               'public': ms.publicPL,
                               collaborative: ms.collaborativePL}
                options.description = ms.description || ""
                Spotify.createPlaylist(id, options, function(error, data) {
                    if (callback) callback(error, data)
                    if(data) {
                        var ev = new Util.PlayListEvent(Util.PlaylistEventType.CreatedPlaylist,
                                                        data.id, data.snapshot_id)
                        ev.playlist = data
                        playlistEvent(ev)
                    } else showErrorMessage(error, qsTr("Could not create playlist"))
                })
            }
        })
    }

    function getPlaylistTracks(playlistId, options, callback) {
        if(query_for_market.value) {
            if(!options)
                options = {}
            options.market = "from_token"
        }
        Spotify.getPlaylistTracks(playlistId, options, callback)
    }

    function replaceTracksInPlaylist(playlistId, tracks, callback) {
        Spotify.replaceTracksInPlaylist(playlistId, tracks, function(error, data) {
            if(callback)
                callback(error, data)
            if(data && data.snapshot_id) {
                var ev = new Util.PlayListEvent(Util.PlaylistEventType.ReplacedAllTracks,
                                                playlistId, data.snapshot_id)
                playlistEvent(ev)
                console.log("replaceTracksInPlaylist: snapshot: " + data.snapshot_id)
            } else
                console.log("No Data while replacing tracks in Playlist " + playlistId)
        })
    }

    function loadTracksInModel(data, count, model, getTrack, getExtraProperties) {
        var trackIds = []
        for(var i=0;i<count;i++) {
            var track = getTrack(data, i)
            if (!track || !track.id) continue
            //console.log(track.id)
            var item = {type: Spotify.ItemType.Track,
                          name: track.name,
                          item: track,
                          following: false,
                          saved: false}
            if(getExtraProperties) {
                var extra = getExtraProperties(data, i)
                for(var attrname in extra)
                    item[attrname] = extra[attrname]
            }
            model.append(item)
            if (!track.type || track.type === "track") trackIds.push(track.id)
        }
        Spotify.containsMySavedTracks(trackIds, function(error, data) {
            if(data) {
                Util.setSavedInfo(Spotify.ItemType.Track, trackIds, data, model)
            }
        })
    }

    signal favoriteEvent(var event)
    signal libraryChanged()

    function isFollowingPlaylist(pid, callback) {
        Spotify.areFollowingPlaylist(pid, [id], function(error, data) {
            callback(error, data)
        })
    }

    function followPlaylist(playlist, callback) {
        Spotify.followPlaylist(playlist.id, function(error, data) {
            if (callback) callback(error, data)
            if (error) { showErrorMessage(error, qsTr("Could not change saved playlist")); return }
            var event = new Util.FavoriteEvent(Util.SpotifyItemType.Playlist, playlist.id, playlist.uri, true)
            favoriteEvent(event)
        })
    }

    function _unfollowPlaylist(playlist, callback) {
        Spotify.unfollowPlaylist(playlist.id, function(error, data) {
            if (callback) callback(error, data)
            if (error) { showErrorMessage(error, qsTr("Could not change saved playlist")); return }
            var event = new Util.FavoriteEvent(Util.SpotifyItemType.Playlist, playlist.id, playlist.uri, false)
            favoriteEvent(event)
        })
    }

    function unfollowPlaylist(playlist, callback) {
        if(confirm_un_follow_save.value)
            app.showConfirmDialog(qsTr("Please confirm to unfollow playlist:<br><br><b>" + playlist.name + "</b>"),
                                  function() {
                _unfollowPlaylist(playlist, callback)
            })
        else
            _unfollowPlaylist(playlist, callback)
    }

    function followArtist(artist, callback) {
        var account = app.id
        Spotify.followArtists([artist.id], function(error, data) {
            if (account !== app.id) return
            if (callback) callback(error, data)
            if (error) { showErrorMessage(error, qsTr("Could not follow artist")); return }
            var event = new Util.FavoriteEvent(Util.SpotifyItemType.Artist, artist.id, artist.uri, true)
            favoriteEvent(event)
        })
    }

    function _unfollowArtist(artist, callback) {
        var account = app.id
        Spotify.unfollowArtists([artist.id], function(error, data) {
            if (account !== app.id) return
            if (callback) callback(error, data)
            if (error) { showErrorMessage(error, qsTr("Could not unfollow artist")); return }
            var event = new Util.FavoriteEvent(Util.SpotifyItemType.Artist, artist.id, artist.uri, false)
            favoriteEvent(event)
        })
    }

    function unfollowArtist(artist, callback) {
        if(confirm_un_follow_save.value)
            app.showConfirmDialog(qsTr("Please confirm to unfollow artist:<br><br><b>" + artist.name + "</b>"),
                                  function() {
                _unfollowArtist(artist, callback)
            })
        else
            _unfollowArtist(artist, callback)
    }

    function saveAlbum(album, callback) {
        var account = app.id
        var id
        if(album.hasOwnProperty("id"))
            id = album.id
        else
            id = Util.parseSpotifyUri(album.uri).id
        Spotify.addToMySavedAlbums([id], function(error, data) {
            if (account !== app.id) return
            if (callback) callback(error, data)
            if (error) { showErrorMessage(error, qsTr("Could not save album")); return }
            var event = new Util.FavoriteEvent(Util.SpotifyItemType.Album, album.id, album.uri, true)
            favoriteEvent(event)
        })
    }

    function _unSaveAlbum(album, callback) {
        var account = app.id
        Spotify.removeFromMySavedAlbums([album.id], function(error, data) {
            if (account !== app.id) return
            if (callback) callback(error, data)
            if (error) { showErrorMessage(error, qsTr("Could not remove saved album")); return }
            var event = new Util.FavoriteEvent(Util.SpotifyItemType.Album, album.id, album.uri, false)
            favoriteEvent(event)
        })
    }

    function unSaveAlbum(album, callback) {
        if(confirm_un_follow_save.value)
            app.showConfirmDialog(qsTr("Please confirm to un-save album:<br><br><b>" + album.name + "</b>"),
                                  function() {
                _unSaveAlbum(album, callback)
            })
        else
            _unSaveAlbum(album, callback)
    }

    function saveTrack(track, callback) {
        var account = app.id
        Spotify.addToMySavedTracks([track.id], function(error, data) {
            if (account !== app.id) return
            if (callback) callback(error, data)
            if (error) { showErrorMessage(error, qsTr("Could not save track")); return }
            var event = new Util.FavoriteEvent(Util.SpotifyItemType.Track, track.id, track.uri, true)
            favoriteEvent(event)
        })
    }

    function _unSaveTrack(track, callback) {
        var account = app.id
        Spotify.removeFromMySavedTracks([track.id], function(error, data) {
            if (account !== app.id) return
            if (callback) callback(error, data)
            if (error) { showErrorMessage(error, qsTr("Could not remove saved track")); return }
            var event = new Util.FavoriteEvent(Util.SpotifyItemType.Track, track.id, track.uri, false)
            favoriteEvent(event)
        })
    }

    function unSaveTrack(track, callback) {
        if(confirm_un_follow_save.value)
            app.showConfirmDialog(qsTr("Please confirm to un-save track:<br><br><b>" + track.name + "</b>"),
                                  function() {
                _unSaveTrack(track, callback)
            })
        else
            _unSaveTrack(track, callback)
    }

    function toggleSavedTrack(model) {
        if(model.saved)
            unSaveTrack(model.item, function(error,data) {
                if(!error)
                    model.saved = false
            })
        else
            saveTrack(model.item, function(error,data) {
                if(!error)
                    model.saved = true
            })
    }

    function toggleSavedAlbum(album, isAlbumSaved, callback) {
        if(isAlbumSaved)
            unSaveAlbum(album, function(error,data) {
                if(!error)
                    callback(false)
            })
        else
            saveAlbum(album, function(error,data) {
                if(!error)
                    callback(true)
            })
    }

    function toggleFollowArtist(artist, isFollowed, callback) {
        if(isFollowed)
            unfollowArtist(artist, function(error,data) {
                if(!error)
                    callback(false)
            })
        else
            followArtist(artist, function(error,data) {
                if(!error)
                    callback(true)
            })
    }

    function toggleFollowPlaylist(playlist, isFollowed, callback) {
        if(isFollowed)
             unfollowPlaylist(playlist, function(error, data) {
                 if(!error)
                     callback(false)
             })
         else
             followPlaylist(playlist, function(error, data) {
                 if(!error)
                     callback(true)
             })
    }

    function loadArtist(artists, fromPlaying) {
        if(artists.length > 1) {
            // choose
            var ms = pageStack.push(Qt.resolvedUrl("components/ArtistPicker.qml"),
                                    { label: qsTr("View an Artist"), artists: artists } );
            ms.done.connect(function() {
                if(ms.selectedItem) {
                    app.pushPage(Util.HutspotPage.Artist, {currentArtist: ms.selectedItem.item}, fromPlaying)
                }
            })
        } else if(artists.length === 1) {
            app.pushPage(Util.HutspotPage.Artist, {currentArtist:artists[0]}, fromPlaying)
        }
    }

    QueueController {
        id: queue
    }

    Librespot {
        id: librespot
    }

    Soloist {
        id: soloist
        onServiceAvailableChanged: {
            if (!app.accountDisconnected && serviceAvailable && app.useSoloist && start_stop_librespot.value && !serviceRunning && !busy)
                start()
        }
        onServiceRunningChanged: {
            if (!app.accountDisconnected && serviceRunning && app.useSoloist)
                soloistDeviceRefresh.restart()
        }
    }

    Timer {
        id: soloistDeviceRefresh
        interval: 2000
        onTriggered: {
            if (app.useSoloist && app.hasValidToken)
                spotifyController.reloadDevices()
        }
    }

    // check if the Librespot service is known to Spotify
    function isLibrespotInDevicesList() {
        var i
        // we cannot determine the name if it is not running
        if(!librespot.serviceRunning)
            return false
        var devName = librespot.getName()
        if(devName.length === 0) // failed to determine the name
            return null
        for(i=0;i<spotifyController.devices.count;i++) {
            var device = spotifyController.devices.get(i)
            if(device.name === devName)
                return device
        }
        return null
    }

    // check if the Librespot service is discovered on the network
    function isLibrespotInDiscoveredList() {
        var i
        // we cannot determine the name if it is not running
        if(!librespot.serviceRunning)
            return false
        var devName = librespot.getName()
        if(devName.length === 0) // failed to determine the name
            return null
        for(i=0;i<foundDevices.length;i++) {
            var device = foundDevices[i]
            if(device.remoteName === devName)
                return device
        }
        return null
    }

    Connections {
        target: spotifyController
        onDevicesReloaded: {
            librespotAtStart.notifyHappend(librespotAtStart.deviceListReadyMask)
        }
    }

    function getAppIconSource() {
        return getAppIconSource2(Theme.iconSizeExtraLarge)
    }

    function getAppIconSource2(iconSize) {
        if (iconSize < 108)
            iconSize = 86
        else if (iconSize < 128)
            iconSize = 108
        else if (iconSize < 256)
            iconSize = 128
        else
            iconSize = 256
        return "/usr/share/icons/hicolor/" + iconSize + "x" + iconSize + "/apps/hutspot.png"
    }

    /**
     * can have a 3rd param: rejectCallback
     */
    function showConfirmDialog(text, acceptCallback) {
        var dialog = pageStack.push(Qt.resolvedUrl("components/ConfirmDialog.qml"),
                                                   {confirmMessageText: text})
        if(acceptCallback !== null)
            dialog.accepted.connect(acceptCallback)
        if(arguments.length >= 3 && arguments[2] !== null)
            dialog.rejected.connect(arguments[2])
    }

    /**
     * List of last visited albums/artists/playlists
     */
    readonly property int historySize: 50
    property var history: []
    signal historyModified(int added, int removed)
    function notifyHistoryUri(uri) {
        var removedIndex = -1
        if(history.length === 0) {
            history.unshift(uri)
        } else if(history[0] === uri) {
            // already at the top
            return
        } else {
            // add to the top
            history.unshift(uri)
            // remove if already present
            for(var i=1;i<history.length;i++)
                if(history[i] === uri) {
                    history.splice(i, 1)
                    removedIndex = i - 1 // -1 since the model does not have the new one yet
                    break
                }
        }
        historyModified(0, removedIndex)
        if(history.length > historySize) { // make configurable
            history.pop()
            historyModified(-1, historySize-1)
        }
        history_store.value = history
    }

    function clearHistory() {
        history = []
        history_store.value = history
        historyModified(-1, -1)
    }

    // Global Sailfish media keys and MPRIS share one guarded dispatch path.
    // Do not filter headset keys while idle or when another player owns audio.
    property var lastNativeCommand: null
    readonly property bool nativeKeysActive: controller.nativeControlAvailable

    function nativeTransport(action, source) {
        var target = controller.nativeTarget
        var item = controller.currentItem
        if (!target || !Native.validItem(item)) return false
        var now = Date.now()
        if (Native.duplicateCommand(lastNativeCommand,action,source,target,item.uri,now)) return false
        lastNativeCommand = {group:Native.commandGroup(action),source:source,target:target,uri:item.uri,time:now}
        if (action === "toggle") controller.playPause()
        else if (action === "play") { if (!controller.currentPlaying) controller.play() }
        else if (action === "pause" || action === "stop") { if (controller.currentPlaying) controller.pause() }
        else if (action === "next") controller.next()
        else if (action === "previous") controller.previous()
        else return false
        return true
    }

    MediaKey {
        enabled: app.nativeKeysActive
        key: Qt.Key_MediaTogglePlayPause
        onReleased: app.nativeTransport("toggle","media-key")
    }
    MediaKey {
        enabled: app.nativeKeysActive
        key: Qt.Key_MediaPlay
        onReleased: app.nativeTransport("play","media-key")
    }
    MediaKey {
        enabled: app.nativeKeysActive
        key: Qt.Key_MediaPause
        onReleased: app.nativeTransport("pause","media-key")
    }
    MediaKey {
        enabled: app.nativeKeysActive
        key: Qt.Key_MediaStop
        onReleased: app.nativeTransport("stop","media-key")
    }
    MediaKey {
        enabled: app.nativeKeysActive
        key: Qt.Key_MediaNext
        onReleased: app.nativeTransport("next","media-key")
    }
    MediaKey {
        enabled: app.nativeKeysActive
        key: Qt.Key_MediaPrevious
        onReleased: app.nativeTransport("previous","media-key")
    }

    //
    // Configuration
    //

    ConfigurationValue {
        id: nativeMediaControls
        key: "/hutspot/native_media_controls"
        defaultValue: true
    }
    ConfigurationValue {
        id: nativeRemoteControls
        key: "/hutspot/native_remote_controls"
        defaultValue: false
    }
    ConfigurationValue {
        id: pauseOnDisconnect
        key: "/hutspot/pause_on_disconnect"
        defaultValue: true
    }

    ConfigurationValue {
        id: spokenBack
        key: "/hutspot/spoken_skip_back_seconds"
        defaultValue: 15
    }
    ConfigurationValue {
        id: spokenForward
        key: "/hutspot/spoken_skip_forward_seconds"
        defaultValue: 30
    }
    ConfigurationValue {
        id: podcastAutoNext
        key: "/hutspot/podcast_auto_next"
        defaultValue: false
    }
    ConfigurationValue {
        id: podcastNextOrder
        key: "/hutspot/podcast_next_order"
        defaultValue: 0
    }

    ConfigurationValue {
            id: deviceId
            key: "/hutspot/device_id"
            defaultValue: ""
    }

    ConfigurationValue {
            id: deviceName
            key: "/hutspot/device_name"
            defaultValue: ""
    }

    ConfigurationValue {
        id: searchLimit
        key: "/hutspot/search_limit"
        defaultValue: 50
    }

    ConfigurationValue {
            id: selected_search_targets
            key: "/hutspot/selected_search_targets"
            defaultValue: 0xFFF
    }

    ConfigurationValue {
            id: firstPage
            key: "/hutspot/first_page"
            defaultValue: ""
    }

    ConfigurationValue {
            id: playback_backend
            key: "/hutspot/playback_backend"
            defaultValue: "librespot"
    }

    ConfigurationValue {
            id: start_stop_librespot
            key: "/hutspot/start_stop_librespot"
            defaultValue: true
    }

    ConfigurationValue {
            id: enable_connect_discovery
            key: "/hutspot/enable_connect_discovery"
            defaultValue: true
    }

    ConfigurationValue {
            id: confirm_un_follow_save
            key: "/hutspot/confirm_un_follow_save"
            defaultValue: true
    }

    // 0 for NavigationMenuDialog
    // 1 for NavigationMenu as attached page
    // 2 for NavigationPanel
    // 3 for panel with controls and hamburger button
    ConfigurationValue {
            id: navigation_menu_type
            key: "/hutspot/navigation_menu_type"
            defaultValue: 3
    }

    ConfigurationValue {
            id: playing_as_attached_page
            key: "/hutspot/playing_as_attached_page"
            defaultValue: true
    }

    ConfigurationValue {
            id: history_store
            key: "/hutspot/history"
            defaultValue: []
    }

    ConfigurationValue {
            id: genre_seeds
            key: "/hutspot/genre_seeds"
            defaultValue: []
    }

    ConfigurationGroup {
        id: recommended_attributes
        path: "/hutspot/recommended_attributes"

        property real energy: 0.5
        property real danceability: 0.5
        property real instrumentalness: 0.5
        property real speechiness: 0.5
        property real acousticness: 0.5
        property real liveness: 0.5
        property real valence: 0.5
        property int popularity: 50
    }

    ConfigurationGroup {
        id: current_item_classes
        path: "/hutspot/current_item_classes"

        property int topStuff: 0
        property int search: 0
        property int recommended: 0
        property int myStuff: 0
        property int artist: 0
        property int featuredStuff: 0
    }

    ConfigurationValue {
            id: hutspot_queue_playlist_name
            key: "/hutspot/hutspot_queue_playlist_name"
            defaultValue: "Hutspot Queue"
    }

    ConfigurationValue {
        id: search_history
        key: "/hutspot/search_history"
        defaultValue: []
    }

    ConfigurationValue {
        id: search_history_max_size
        key: "/hutspot/search_history_max_size"
        defaultValue: 50
    }

    ConfigurationValue {
            id: query_for_market
            key: "/hutspot/query_for_market"
            defaultValue: true
    }

    ConfigurationValue {
            id: show_devices_page_at_startup
            key: "/hutspot/show_devices_page_at_startup"
            defaultValue: false
    }

    ConfigurationValue {
            id: handle_network_connection
            key: "/hutspot/handle_network_connection"
            defaultValue: true
    }

    ConfigurationValue { // in ms
        id: controlpanel_show_delay
        key: "/hutspot/controlpanel_show_delay"
        defaultValue: 700
    }

    ConfigurationGroup {
        id: logging_flags
        path: "/hutspot/logging_flags"

        property bool discovery: false
    }

    ConfigurationGroup {
        id: locale_config
        path: "/hutspot/locale_config"

        property string country: ""
    }

    /*ConfigurationValue {
            id: auto_load_lists
            key: "/hutspot/auto_load_lists"
            defaultValue: true
    }*/

    /*function updateConfigurationData() {
        if(configuration_data_version.value === currentConfigurationDataVersion)
            return

        if(configuration_data_version.value === 0) {
            // menu type from 0..1 to 0..2
            if(navigation_menu_type.value === 1)
                navigation_menu_type.value = 2
        }

        configuration_data_version.value = currentConfigurationDataVersion
    }

    readonly property int currentConfigurationDataVersion: 2
    ConfigurationValue {
            id: configuration_data_version
            key: "/hutspot/configuration_data_version"
            defaultValue: 0
    }*/

    // Qt 5 QML XHR drops DELETE request bodies. Use curl with a private stdin
    // config rather than placing the OAuth token in the process arguments.
    function removeTracksFromPlaylistUsingCurl(playlistId, snapshotId, uris, positions, callback) {
        if (process.callback || process.state !== Processes.NotRunning) {
            callback(qsTr("Another playlist operation is in progress."))
            return
        }
        var body = {items: uris.map(function(uri) { return {uri: uri} })}
        if (snapshotId) body.snapshot_id = snapshotId
        process.callback = callback
        process.inputConfig = 'header = ' + JSON.stringify('Authorization: Bearer ' + Spotify.getAccessToken()) + '\n' +
            'header = "Content-Type: application/json"\n' +
            'data = ' + JSON.stringify(JSON.stringify(body)) + '\n'
        process.start("/usr/bin/curl", ["-q", "--silent", "--show-error", "--fail", "--max-time", "30",
            "--request", "DELETE", "--config", "-", Spotify._baseUri + "/playlists/" + playlistId + "/items"])
    }

    Process {
        id: process
        property var callback: null
        property string inputConfig: ""
        workingDirectory: StandardPaths.home

        function finish(error, data) {
            var cb = callback
            callback = null
            inputConfig = ""
            if (cb) cb(error, data)
        }
        onStateChanged: {
            if (state === Processes.Running) {
                write(inputConfig)
                inputConfig = ""
                closeWriteChannel()
            }
        }
        onErrorChanged: {
            if (process.error === Processes.FailedToStart)
                finish(qsTr("Could not start curl."))
        }
        onFinished: {
            var output = readAllStandardOutput()
            readAllStandardError()
            var result = null
            try { result = JSON.parse(output) } catch(e) {}
            if (exitCode === 0 && exitStatus === Processes.NormalExit && result && result.snapshot_id)
                finish(null, result)
            else
                finish(qsTr("Spotify did not confirm removal. Reload the playlist and try again."))
        }
    }

    property alias dockedPanel: dockedPanel
    DockedPanel {
        id: dockedPanel
        // Only the two legacy navigation-panel modes use the global overlay.
        // Mode 3 uses PlayerDockPage so there is no second touch surface.
        readonly property bool legacyPanel: navigation_menu_type.value === 1 || navigation_menu_type.value === 2
        open: false
        visible: legacyPanel
        enabled: legacyPanel
        modal: navigation_menu_type.value === 1

        width: parent.width
        height: cp.height
        dock: Dock.Bottom

        // allow to force the panel to stay hidden, for example for the menu page
        property bool _hidden: false
        property bool _savedOpen: false
        function setHidden() {
            if (_hidden) return
            _hidden = true
            _savedOpen = open
            noScrollDetect.stop()
            open = false
        }
        function resetHidden() {
            if (!_hidden) return
            _hidden = false
            open = legacyPanel && (_savedOpen || navigation_menu_type.value === 2)
        }

        function updateMode() {
            noScrollDetect.stop()
            _fixAtEnd = false
            open = navigation_menu_type.value === 2 && !_hidden
        }

        Connections {
            target: navigation_menu_type
            onValueChanged: dockedPanel.updateMode()
        }
        Component.onCompleted: updateMode()

        // we want to 'share' the dockedPanel so every page must
        // register/unregister it's listview when it becomes active
        property SilicaListView listView: null

        function registerListView(lv) {
            if (listView === lv) return
            if (listView) unregisterListView(listView)
            listView = lv
            _atEnd = lv.atYEnd
            lv.onContentYChanged.connect(notifyVScrolling)
            lv.onIsAtBoundaryChanged.connect(notifyIsAtYEndChanged)
        }

        function unregisterListView(lv) {
            if (listView !== lv) return
            lv.onContentYChanged.disconnect(notifyVScrolling)
            lv.onIsAtBoundaryChanged.disconnect(notifyIsAtYEndChanged)
            listView = null
            _atEnd = false
            _fixAtEnd = false
            noScrollDetect.stop()
            if (navigation_menu_type.value === 2 && !_hidden) open = true
        }

        Item {
            id: cp
            readonly property real itemHeight: loader.item ? loader.item.implicitHeight : 0
            width: parent.width
            height: itemHeight
            y: 0
            Loader {
                id: loader
                width: parent.width
                height: parent.height

                source: {
                    switch(app.navigation_menu_type.value) {
                    case 1:
                    case 2: return "components/NavigationPanel.qml"
                    default: return ""
                    }
                }
            }
        }

        //property real vSize: parent.height - dockedPanel.y + dockedPanel.contentY

        property bool _fixAtEnd: false
        property bool _atEnd: false

        function doAutoStuff() {
            return navigation_menu_type.value === 2
                   && controlpanel_show_delay.value > 0 && listView !== null
        }

        function notifyIsAtYEndChanged() {
            if(!doAutoStuff())
                return
            dockedPanel._atEnd = listView.atYEnd
            //console.log("notifyIsAtYEndChanged: " + dockedPanel._atEnd)
        }

        onMovingChanged: {
            if(!doAutoStuff())
                return
            //console.log("onMovingChanged: moving" + moving + ", _fixAtEnd: " + _fixAtEnd)
            if(!moving) {
                if(_fixAtEnd && listView)
                    listView.positionViewAtEnd()
            }
        }

        // hide the panel when scrolling
        function notifyVScrolling() {
            // when nothing should be done
            if(!doAutoStuff())
                return
            if(_hidden)
                return
            // do not hide when last element is just above panel
            if(_atEnd)
                return
            // do not hide when pull/push is active (copied from VerticalScrollDecorator)
            var inBounds = (!listView.pullDownMenu || !listView.pullDownMenu.active)
                           && (!listView.pushUpMenu || !listView.pushUpMenu.active)
            if(!inBounds)
                return
            dockedPanel._fixAtEnd = false
            dockedPanel.open = false
            noScrollDetect.restart()
        }

        Timer {
            id: noScrollDetect
            interval: controlpanel_show_delay.value
            repeat: false
            onTriggered: {
                // when nothing should be done
                if(dockedPanel._hidden || !dockedPanel.doAutoStuff())
                    return
                dockedPanel._fixAtEnd = dockedPanel._atEnd
                dockedPanel.open = true
            }
        }

    }

    // Only recognized output-route changes may influence local playback.
    // Input route changes (microphone, headset calls) and unknown routes are
    // ignored. A newly connected headset never starts music automatically.
    property int audioOutputRoute: -1
    property int audioRouteRevision: 0
    readonly property string audioOutputLabel: audioOutputRoute === 0 ? qsTr("Phone speaker") :
        audioOutputRoute === 1 ? qsTr("Wired headphones") :
        audioOutputRoute === 2 ? qsTr("Bluetooth audio") : qsTr("Audio output unknown")

    function changeAudioRoute(name, mask, initial) {
        var next = Native.route(name,mask,initial)
        if (next < 0) {
            // An active but unrecognised output is not the previous device.
            if (initial || ((Number(mask) & 1) && (Number(mask) & (1 << 27)))) {
                audioOutputRoute = -1
                ++audioRouteRevision
            }
            return
        }
        var previous = audioOutputRoute
        audioOutputRoute = next
        ++audioRouteRevision
        if (!initial && Native.shouldPauseOnRoute(previous,next,controller.mediaTarget,
                controller.currentPlaying,pauseOnDisconnect.value))
            controller.pause()
    }

    DBusInterface {
        id: routeManager
        bus: DBus.SystemBus
        service: "org.nemomobile.Route.Manager"
        path: "/org/nemomobile/Route/Manager"
        iface: "org.nemomobile.Route.Manager"
        signalsEnabled: true

        signal audioRouteChanged(string s, int i)
        onAudioRouteChanged: app.changeAudioRoute(s,i,false)

        function updateInfo() {
            var revision = app.audioRouteRevision
            // ActiveRoutes has output parameters; no placeholder input values
            // are needed. A late initial reply must not undo a newer signal.
            typedCall("ActiveRoutes", [], function(output,mask) {
                if (revision === app.audioRouteRevision) app.changeAudioRoute(output,mask,true)
            }, function() {
                // Live route signals still work if this interface/version
                // does not provide an initial route query.
            })
        }
        Component.onCompleted: updateInfo()
    }
    Connections {
        target: Qt.application
        onActiveChanged: if (Qt.application.active) routeManager.updateInfo()
    }

    signal spotifyDataCacheReady()

    Item {
        id: doBeforeStart

        readonly property int followedPlaylistsMask: 0x01
        readonly property int followedArtistsMask: 0x02
        readonly property int savedAlbumsMask: 0x04
        readonly property int savedTracksMask: 0x08

        readonly property int triggerMask: 0x0F
        property int happendMask: 0

        function notifyHappend(mask) {
            happendMask |= mask
            if((happendMask & triggerMask) === triggerMask) {
                spotifyDataCacheReady()
            }
        }
    }

    Component.onCompleted: {
        Spotify._networkAvailable = spotifyNetworkAvailable
        Spotify._authRequired = handleRejectedToken
        Spotify._pendingChanged = function(pending) { app.webRequestsPending = pending }
        loadFirstPage()
        startSpotify()
    }

    property var scheduledActions: []
    function scheduleDelayedAction(action) {
        scheduledActions.push(action)
        scheduleTimer.running = true
    }

    // When trying to show a page or dialog, especially at startup
    // we have problems due to those horrible animating stuff. For example
    //   doPush:137 - Warning: cannot push while transition is in progress
    // so we put it in a timer. If you know of a better way please tell us.
    Timer {
        id: scheduleTimer
        repeat: true
        running: false
        interval: 500
        onTriggered: {
            if(scheduledActions.length == 0)
                return
            if(pageStack.busy)
                return
            try {
                var action = scheduledActions.shift()
                action()
            } catch(err) {
                console.log("scheduleTimer: " + err)
            } finally {
                running = scheduledActions.length > 0
            }
        }
    }

    NetworkConnection {
        id: networkConnection
        property bool initialNetworkStateKnown: false
        onNetworkConnectedChanged: {
            console.log("onConnmanConnectedChanged: " + networkConnected +" - " + initialNetworkStateKnown)
            if(!handle_network_connection.value)
                return
            Spotify._networkAvailable = networkConnected !== Util.NetworkState.Disconnected
            switch(networkConnected) {
            case Util.NetworkState.Unknown:
                break
            case Util.NetworkState.Connected:
                initialNetworkStateKnown = true
                if (app.hasValidToken) {
                    connectionText = qsTr("Connected")
                    controller.refreshPlaybackState()
                    controller.reloadDevices()
                } else startSpotify()
                break
            case Util.NetworkState.Disconnected:
                // Never stop the receiver or quit during a Wi-Fi/mobile handover.
                // Web API traffic pauses; local control remains independent.
                if (!accountDisconnected && spotify.isLinked()) connectionText = qsTr("Offline")
                if (initialNetworkStateKnown && Qt.application.active)
                    showErrorMessage(null, qsTr("Network disconnected. Playback receiver will remain running."))
                break
            }
        }
    }

}


