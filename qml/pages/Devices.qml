/**
 * Copyright (C) 2018 Willem-Jan de Hoog
 * Copyright (C) 2018 Maciej Janiszewski
 *
 * License: MIT
 */

import QtQuick 2.0
import Sailfish.Silica 1.0

import "../components"
import "../Spotify.js" as Spotify
import "../Util.js" as Util
import "../SoloistState.js" as Local

PlayerDockPage {
    id: devicesPage

    allowedOrientations: Orientation.All
    property bool isBusy: waitForInSpotifyList.running || app.soloist.activationBusy
    property bool soloistRegistered: false

    function activateLocal() {
        // Only an explicit user action may switch the receiver.
        app.soloist.activateReceiver(function(error, state) {
            if (error) {
                app.showErrorMessage(null, error)
                return
            }
            if (!app.useSoloist || app.accountDisconnected || !app.soloist.serviceRunning || !state || !state.is_active)
                return
            app.listening.userSelection()
            app.controller.pendingLocalSeek = null
            app.controller.selectLocalPlayback(null)
            app.controller.updateLocalState(state)
            app.controller.reloadDevices()
        })
    }

    SilicaListView {
        id: listView

        width: parent.width
        anchors {
            top: parent.top
            bottom: controlPanel.top
        }

        clip: dockExpanded

        //model: app.controller.devices
        model: itemsModel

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
            MenuItem {
                text: qsTr("Reload Devices")
                onClicked: {
                    if (app.useSoloist)
                        app.soloist.refresh()
                    app.controller.reloadDevices()
                }
            }
            MenuItem {
                enabled: app.useSoloist ? app.soloist.serviceAvailable && !app.soloist.busy : app.librespot.serviceEnabled
                visible: enabled
                text: app.useSoloist
                      ? (app.soloist.serviceRunning ? qsTr("Stop Soloist") : qsTr("Start Soloist"))
                      : (app.librespot.serviceRunning ? qsTr("Stop Librespot") : qsTr("Start Librespot"))
                onClicked: {
                    if (app.useSoloist) {
                        if (app.soloist.serviceRunning)
                            app.soloist.stop()
                        else
                            app.soloist.start()
                    } else if (app.librespot.serviceRunning) {
                        app.librespot.stop()
                    } else {
                        app.librespot.start()
                    }
                }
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

        header: Column {
            width: listView.width
            spacing: Theme.paddingSmall
            PageHeader {
                id: pHeader
                width: parent.width
                title: qsTr("Devices")
                BusyIndicator {
                    parent: pHeader.extraContent
                    running: isBusy
                    visible: running
                }
            }
            Label {
                x: Theme.horizontalPageMargin
                width: parent.width - 2 * Theme.horizontalPageMargin
                visible: app.useSoloist && app.soloist.serviceRunning
                wrapMode: Text.WordWrap
                color: Theme.secondaryColor
                font.pixelSize: Theme.fontSizeSmall
                text: app.soloist.snapshot && app.soloist.snapshot.is_active ?
                    qsTr("Local Soloist is active.") :
                    devicesPage.soloistRegistered ?
                    qsTr("Soloist is registered with Spotify. Long-press its device to select it, or activate it locally.") :
                    qsTr("First-time pairing: on another device on the same Wi-Fi network, open the official Spotify app using the same account, select Jolla (Soloist), start a track, then reload Devices here.")
            }
            Button {
                anchors.horizontalCenter: parent.horizontalCenter
                visible: app.useSoloist && app.soloist.serviceRunning && app.soloist.localControlConfigured
                enabled: !app.soloist.busy && !app.soloist.activationBusy && !app.soloist.spokenCallback
                text: app.soloist.activationBusy ? qsTr("Activating Soloist…") : qsTr("Activate local Soloist")
                onClicked: devicesPage.activateLocal()
            }
            Label {
                x: Theme.horizontalPageMargin
                width: parent.width - 2 * Theme.horizontalPageMargin
                visible: app.useSoloist && app.soloist.serviceRunning && !app.soloist.localControlConfigured
                wrapMode: Text.WordWrap
                color: Theme.secondaryColor
                font.pixelSize: Theme.fontSizeSmall
                text: qsTr("For direct activation and local playback controls, enable local controls in Soloist setup and updates.")
            }
        }

        delegate: ListItem {
            id: delegate
            width: parent.width
            opacity: sp == 1 ? 1.0 : 0.4

            Column {
                id: column
                x: Theme.horizontalPageMargin
                width: parent.width - 2 * Theme.horizontalPageMargin
                Label {
                    id: nameLabel
                    //color: is_active ? Theme.highlightColor : Theme.primaryColor
                    color: Theme.primaryColor
                    textFormat: Text.StyledText
                    truncationMode: TruncationMode.Fade
                    //width: parent.width - countLabel.width
                    text: getNameLabelText(sp, deviceIndex, name)
                }
                Label {
                    id: meta1Label
                    width: parent.width
                    //color: is_active ? Theme.secondaryHighlightColor : Theme.secondaryColor
                    color: Theme.secondaryColor
                    font.pixelSize: Theme.fontSizeSmall
                    truncationMode: TruncationMode.Fade
                    text: getMetaLabelText(sp, deviceIndex)
                }
            }

            menu: contextMenu

            Component {
                id: contextMenu
                ContextMenu {
                    MenuItem {
                        enabled: sp == 1 && !app.soloist.activationBusy
                        text: qsTr("Set as Current")
                        onClicked: {
                            var page = devicesPage
                            if(spotify)
                                app.setDevice(model.deviceId, model.name, function(error, data){
                                    if(!error)
                                        page.refreshDevices()
                                })
                        }
                    }
                    MenuItem {
                        visible: !app.useSoloist
                        enabled: !app.useSoloist && sp === 0 && app.librespot.hasLibrespotCredentials()
                        text: qsTr("Connect using Authorization Blob")
                        onClicked: {                            
                            var name = app.foundDevices[deviceIndex].remoteName
                            _toBeAddedName = name
                            app.librespot.addUser(app.foundDevices[deviceIndex], function(error, data) {
                                if(data) {
                                    waitForInSpotifyList.count = 5
                                } else {
                                    app.showErrorMessage(error, qsTr("Failed to connect to " + name))
                                }
                            })
                        }
                    }
                }
            }

        }

        ViewPlaceholder {
            enabled: listView.count === 0
            text: qsTr("Nothing Devices found")
        }

        VerticalScrollDecorator {}
    }

    function isDeviceInList(deviceName) {
        var i
        for(i=0;i<app.controller.devices.count;i++) {
            var device = app.controller.devices.get(i)
            if(device.name === deviceName)
                return true
        }
        return false
    }

    property string _toBeAddedName: ""
    Timer {
        id: waitForInSpotifyList
        interval: 2000
        running: count > 0
        repeat: true
        property int count: -1
        onTriggered: {
            if(isDeviceInList(_toBeAddedName))
                count = 0
            else
                app.controller.reloadDevices()
            count--
        }
    }

    function getNameLabelText(sp, deviceIndex, name) {
        var str = name ? name : qsTr("Unknown Name")
        if(sp) {
            str += ", " + app.controller.devices.get(deviceIndex).type
            if (app.useSoloist && name === Local.deviceName) str += " · " + qsTr("this device")
            //str += " [Spotify]"
        } else { //if(discovery) {
            str += ", " + app.foundDevices[deviceIndex].deviceType
            //str += " [Discovery]"
        }
        return str
    }

    function getMetaLabelText(sp, deviceIndex) {
        var str = ""
        if(sp) {
            var device = app.controller.devices.get(deviceIndex)
            var local = app.useSoloist && device.name === Local.deviceName && app.soloist.snapshot && app.soloist.snapshot.is_active
            str = (local && typeof app.soloist.snapshot.volume === "number" ? Local.boundedVolume(app.soloist.snapshot.volume) : device.volume_percent) + "%"
            str += ", "
            str += (local || device.is_active)
                    ? qsTr("active") : qsTr("inactive")
            str += ", "
            str += device.is_restricted
                    ? qsTr("restricted") : qsTr("unrestricted")
            return str
        } else {
            var discovered = app.foundDevices[deviceIndex]
            str = app.useSoloist && discovered.remoteName === "Jolla (Soloist)" ?
                    qsTr("Discovered — pair or reload") : qsTr("inactive")
        }
        return str
    }

    Connections {
        target: app.controller
        onDevicesReloaded: refreshDevices()
    }

    Connections {
        target: app
        onDevicesChanged: refreshDevices()
        onHasValidTokenChanged: refreshDevices()
    }

    ListModel {
        id: itemsModel
    }

    Timer { // reload devices list so we see new ones
        id: reloadDevicesTimer
        running: !waitForInSpotifyList.running
        repeat: true
        interval: 3000
        onTriggered: app.controller.checkForNewDevices()
    }

    function refreshDevices() {
        var i
        var j

        itemsModel.clear()
        soloistRegistered = false

        var devArr = []
        for(i=0;i<app.controller.devices.count;i++)
            devArr[i] = {device: app.controller.devices.get(i), deviceIndex: i}
        devArr.sort(function(a,b) {return a.device.name.localeCompare(b.device.name)})
        for(i=0;i<devArr.length;i++) {
            var item = devArr[i]
            if (item.device.name === "Jolla (Soloist)") soloistRegistered = true
            itemsModel.append({deviceId: item.device.id,
                               name: item.device.name,
                               deviceIndex: item.deviceIndex,
                               is_active: item.device.is_active,
                               sp: 1,
                               discovery: 0})
        }

        devArr.length = 0
        for(i=0;i<app.foundDevices.length;i++)
            devArr[i] = {device: app.foundDevices[i], deviceIndex: i}
        devArr.sort(function(a,b) {return a.device.remoteName.localeCompare(b.device.remoteName)})
        for(i=0;i<devArr.length;i++) {
            var found = 0
            for(j=0;j<itemsModel.count;j++) {
                if(itemsModel.get(j).name === devArr[i].device.remoteName) {
                    itemsModel.get(j).discovery = 1
                    found = 1
                    break
                }
            }
            if(!found) {
                itemsModel.append({deviceId: devArr[i].device.deviceID,
                                   name: devArr[i].device.remoteName,
                                   deviceIndex: devArr[i].deviceIndex,
                                   is_active: (devArr[i].device.activeUser || "").length > 0,
                                   sp: 0,
                                   discovery: 1})
            }
        }


    }

    PanelBackground {
        id: controlPanel
        x: 0
        y: parent.height - height - dockSpace
        width: parent.width
        height: volumeSlider.height

        Image {
            id: speakerIcon
            x: Theme.horizontalPageMargin
            source: volumeSlider.value <= 0 ? "image://theme/icon-m-speaker-mute" : "image://theme/icon-m-speaker"
            anchors.verticalCenter: parent.verticalCenter
            sourceSize {
                width: Theme.iconSizeSmall
                height: Theme.iconSizeSmall
            }
            height: Theme.iconSizeSmall
        }

        Slider {
            id: volumeSlider
            anchors {
                left: speakerIcon.right
                right: parent.right
            }
            minimumValue: 0
            maximumValue: 100
            enabled: app.controller.volumeAvailable
            handleVisible: false
            property bool adjusting: false
            value: app.controller.playbackVolume
            onPressed: adjusting = true
            Connections {
                target: app.controller
                onPlaybackVolumeChanged: {
                    if (!volumeSlider.adjusting)
                        volumeSlider.value = app.controller.playbackVolume
                }
            }
            onReleased: {
                adjusting = false
                app.controller.setVolume(Math.round(value))
                volumeSlider.value = app.controller.playbackVolume
            }
        }
    }

    Component.onCompleted: {
        if(app.hasValidToken)
            refreshDevices()
    }

    onStatusChanged: {
        if(status === PageStatus.Activating)
            app.dockedPanel.registerListView(listView)
        else if(status === PageStatus.Deactivating)
            app.dockedPanel.unregisterListView(listView)
    }

}


