/**
 * Hutspot.
 * Copyright (C) 2018 Maciej Janiszewski
 *
 * License: MIT
 */

import QtQuick 2.0

import Amber.Mpris 1.0
import "../NativePlayback.js" as Native
import "../Util.js" as Util

Item {
    id: root

    // Keep the original playback model for browsing and the full player; the
    // native session follows the controller's authoritative selected item.
    readonly property bool nativeAvailable: app.controller.nativeControlAvailable
    readonly property var nativeItem: nativeAvailable ? app.controller.currentItem : null
    property var nativeInfo: Native.metadata(null)
    onNativeItemChanged: {
        var info = Native.metadata(nativeItem)
        if (JSON.stringify(info) !== JSON.stringify(nativeInfo)) {
            var changedTrack = info.trackId !== nativeInfo.trackId
            nativeInfo = info
            if (changedTrack && nativeSession.item) nativeSession.item.position = nativeAvailable ? app.controller.systemPosition() : 0
        }
    }

    // Export only while a controllable session exists. Amber requires
    // CanControl to remain constant during a player's lifetime.
    Loader {
        id: nativeSession
        active: root.nativeAvailable
        sourceComponent: Component {
            MprisPlayer {
                id: mprisPlayer
                serviceName: "hutspot"
                desktopEntry: "hutspot"
                identity: qsTr("Hutspot Solo")
                playbackStatus: !root.nativeAvailable ? Mpris.Stopped :
                    app.controller.currentPlaying ? Mpris.Playing : Mpris.Paused

                canControl: true
                canPause: root.nativeAvailable
                canPlay: root.nativeAvailable
                canGoNext: root.nativeAvailable
                canGoPrevious: root.nativeAvailable
                canSeek: root.nativeAvailable && app.controller.canSeekCurrentItem
                canRaise: true
                canQuit: false

                // Amber's native QML interface uses milliseconds; it converts to the
                // MPRIS protocol's microseconds internally.
                metaData.trackId: root.nativeInfo.trackId
                metaData.title: root.nativeInfo.title
                metaData.contributingArtist: root.nativeInfo.artists
                metaData.albumTitle: root.nativeInfo.album
                metaData.artUrl: root.nativeInfo.art
                metaData.duration: root.nativeInfo.duration

                volume: root.nativeAvailable && root.device ?
                    app.controller.playbackVolume / 100 : 1.0
                // These capabilities are immutable for an exported MPRIS session.
                // Shuffle and repeat remain available in the full music player.
                hasLoopStatus: false
                hasShuffle: false

                onPauseRequested: app.nativeTransport("pause","mpris")
                onPlayRequested: app.nativeTransport("play","mpris")
                onPlayPauseRequested: app.nativeTransport("toggle","mpris")
                onStopRequested: app.nativeTransport("stop","mpris")
                onNextRequested: app.nativeTransport("next","mpris")
                onPreviousRequested: app.nativeTransport("previous","mpris")
                onRaiseRequested: app.activate()
                onPositionRequested: mprisPlayer.position = root.nativeAvailable ? app.controller.systemPosition() : 0
                onSeekRequested: if (canSeek && isFinite(offset)) app.controller.seekRelative(offset)
                onSetPositionRequested: {
                    if (canSeek && Native.absoluteSeekAllowed(root.nativeItem, trackId, position))
                        app.controller.seek(position,root.nativeItem.uri)
                }
                onVolumeRequested: {
                    var percent = Native.percentVolume(volume)
                    if (root.nativeAvailable && percent >= 0) app.controller.setVolume(percent)
                }
                Component.onCompleted: position = app.controller.systemPosition()
            }
        }
    }
    Connections {
        target: app.controller
        onSeekConfirmed: if (root.nativeAvailable && nativeSession.item) {
            nativeSession.item.position = position
            nativeSession.item.seeked(position)
        }
    }
    onItemChanged: {
        var current = item || {}
        var parent = current.show || current.audiobook || current.album || {}
        var images = current.images && current.images.length ? current.images : parent.images || []
        coverArtUrl = Native.bestArtwork(images) || Native.bestArtwork(parent.images)


    }
    readonly property bool spoken: !!item && (item.type === "episode" || item.type === "chapter" || item.type === "audiobook")
    readonly property string artistsString: {
        var current = app.controller.currentItem || item || {}
        var parent = current.show || current.audiobook || current.album || {}
        if (current.type === "episode" || current.type === "chapter" || current.type === "audiobook")
            return parent.name || parent.publisher || qsTr("Spoken audio")
        var names = (Array.isArray(current.artists) ? current.artists : []).map(function(a) {
            return a && typeof a.name === "string" ? a.name.trim() : ""
        }).filter(Boolean)
        return names.length ? names.join(", ") : qsTr("no artist known")
    }
    property string coverArtUrl: ""

    property var device: {
        "id": "-1",
        "is_active": true,
        "is_private_session": false,
        "is_restricted": false,
        "type": "Nothing",
        "name": "No device",
        "volume_percent": 100
    }
    property string repeat_state: "off"
    property bool shuffle_state: false
    property var context: undefined
    property var contextDetails: undefined
    property double timestamp: 0
    property int progress_ms: 0
    property bool is_playing: false
    property var item: {
        "id": -1,
        "duration_ms": 0,
        "artists": [],
        "name": "",
        "album": {"name": "", "id": -1, "images": []}
    }

    function nextRepeatState() {
        if (repeat_state === "off")
            return "context"
        else if (repeat_state === "context")
            return "track";
        return "off";
    }

    function clearState(knownDevice) {
        device = knownDevice || {id:"-1",is_active:false,is_restricted:false,type:"Nothing",name:qsTr("No device"),volume_percent:0}
        repeat_state = "off"
        shuffle_state = false
        context = null
        contextDetails = null
        timestamp = 0
        progress_ms = 0
        is_playing = false
        item = {id:-1,duration_ms:0,name:"",artists:[],album:{name:"",images:[]}}
    }
    function importState(state) {
        device = state.device || {id:"-1",is_active:false,is_restricted:false,name:qsTr("No device"),volume_percent:0};
        repeat_state = state.repeat_state;
        shuffle_state = state.shuffle_state;
        context = state.context;
        timestamp = state.timestamp;
        progress_ms = state.progress_ms;
        is_playing = state.is_playing;
        item = state.item || {id: -1, duration_ms: 0, name: "", artists: [], album: {name: "", images: []}};
    }
}

