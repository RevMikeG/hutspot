/**
 * Hutspot. 
 * Copyright (C) 2018 Maciej Janiszewski
 *
 * License: MIT
 */

import QtQuick 2.0
import Sailfish.Silica 1.0
import "../Spotify.js" as Spotify
import "../Util.js" as Util
import "../SoloistState.js" as Local
import "../NativePlayback.js" as Native
import "../LibraryState.js" as Library


Item {
    PlaybackState {
        id: playbackState
    }

    function getCoverArt(defaultValue, ignoreContext) {
        if (localMetadata) return Native.metadata(currentItem).art || defaultValue
        if (ignoreContext || playbackState.spoken) {
            if (playbackState.coverArtUrl)
                return playbackState.coverArtUrl
            return defaultValue
        }

        if (playbackState.contextDetails)
            if (playbackState.contextDetails.images && playbackState.contextDetails.images.length)
                return Native.bestArtwork(playbackState.contextDetails.images) || defaultValue
        return defaultValue;
    }

    property alias playbackState: playbackState
    signal seekConfirmed(int position)
    readonly property bool legacyLocal: !app.useSoloist && app.librespot.serviceRunning &&
        playbackState.device && playbackState.device.name === app.librespot.getName()
    readonly property string mediaTarget: Native.target({
        item:currentItem, localSelected:localSelected, localTransport:localTransport,
        snapshot:localSnapshot, webReady:app.webPlaybackAllowed,
        device:playbackState.device, selectedId:app.deviceId.value,
        selectedName:app.deviceName.value, legacyLocal:legacyLocal
    })
    readonly property string nativeTarget: Native.nativeTarget(mediaTarget,
        app.nativeMediaControls.value, app.nativeRemoteControls.value)
    readonly property bool nativeControlAvailable: nativeTarget !== ""
    readonly property bool coverControlAvailable: mediaTarget !== ""
    readonly property bool localOutputPlaying: (mediaTarget === "local" || mediaTarget === "legacy") && currentPlaying
    function systemPosition() {
        if (localSnapshot && localMetadata && localMetadata.item)
            return Local.positionAt(localSnapshot,localMetadata.item.duration_ms,Date.now())
        return currentPosition
    }
    property alias devices: devicesModel
    property var selectedSpokenEntry: null
    property bool explicitlyLocal: false
    property string localConnectAliasId: ""
    property string verifiedLocalDeviceId: ""
    property bool remoteTransferPending: false
    property double remoteTransferAt: 0
    property var pendingLocalSeek: null
    property int localSeekSerial: 0
    readonly property bool localSelected: !app.accountDisconnected && Local.selectLocal(app.useSoloist, app.soloist.serviceRunning,
        app.deviceName.value, playbackState.device ? playbackState.device.name : "", explicitlyLocal)
    readonly property bool localTransport: localSelected && (app.soloist.localControlReady || explicitlyLocal)

    // The playhead and selected item must have the same source. In particular,
    // an active local chapter must never use stale Web API track progress.
    readonly property var localSnapshot: localSelected && app.soloist.snapshot &&
        app.soloist.snapshot.is_active ? app.soloist.snapshot : null
    readonly property var localMetadata: localSnapshot ?
        Local.convert(localSnapshot, playbackState.device, playbackState.item, selectedSpokenEntry) : null
    property string artRequestedUri: ""
    property string artResultUri: ""
    property var artResultImages: []
    property var trackDetails: null
    property var selectedMusicTrack: null
    property var likedTrackMetadata: ({})
    property string metadataAccount: app.id || ""
    property double metadataRetryAt: 0
    readonly property var rawCurrentItem: localMetadata ? localMetadata.item : playbackState.item
    readonly property var currentItem: {
        var item = Local.mergeTrackMetadata(rawCurrentItem,rawCurrentItem && likedTrackMetadata[rawCurrentItem.uri])
        item = Local.mergeTrackMetadata(item, selectedMusicTrack)
        item = Local.mergeTrackMetadata(item, trackDetails)
        if (!item || item.uri !== artResultUri || !artResultImages.length) return item
        var copy = {}
        for (var key in item) copy[key] = item[key]
        copy.images = artResultImages.concat(item.images || [])
        return copy
    }
    function requestArtwork() {
        var item = rawCurrentItem
        if (!Native.validItem(item)) return
        var enriched = Local.mergeTrackMetadata(item,likedTrackMetadata[item.uri])
        enriched = Local.mergeTrackMetadata(Local.mergeTrackMetadata(enriched,selectedMusicTrack),trackDetails)
        var needsArtist = /^spotify:track:/.test(item.uri) && !Local.namedArtists(enriched.artists).length
        // A missing artist also affects the lock-screen and headset session.
        // Fetch once per track while actively listening, even in the background.
        if (!app.webPlaybackAllowed || (!Qt.application.active && !(needsArtist && currentPlaying)) ||
                !metadataAccount || (!localMetadata && !needsArtist) ||
                (item.uri === artRequestedUri && Date.now() < metadataRetryAt)) return
        var uri = item.uri
        var account = metadataAccount, local = localSelected
        artRequestedUri = uri
        metadataRetryAt = Number.MAX_VALUE
        var type = uri.split(":")[1]
        var id = uri.split(":")[2]
        var response = function(error, result) {
            if (metadataAccount !== account || app.accountDisconnected || localSelected !== local ||
                    !rawCurrentItem || rawCurrentItem.uri !== uri || artRequestedUri !== uri) return
            if (error || !result) {
                // A transient error must not permanently hide metadata or
                // trigger a new request for every playback snapshot.
                metadataRetryAt = Date.now()+60000
                return
            }
            if (type === "track") {
                if (result.uri !== uri && (!result.linked_from || result.linked_from.uri !== uri)) return
                trackDetails = result
            }
            var parent = result.album || result.show || result.audiobook || {}
            var images = (Array.isArray(result.images) ? result.images : []).concat(Array.isArray(parent.images) ? parent.images : [])
            if (Native.bestArtwork(images)) {
                artResultUri = uri
                artResultImages = images
            }
        }
        if (type === "track") Spotify.getTrack(id, {}, response)
        else Spotify.getSpokenDetails(type, id, response)
    }
    onRawCurrentItemChanged: {
        if (!rawCurrentItem || rawCurrentItem.uri !== artRequestedUri) {
            artRequestedUri = ""
            metadataRetryAt = 0
        }
        requestArtwork()
    }
    onMetadataAccountChanged: {
        artRequestedUri = ""
        artResultUri = ""
        artResultImages = []
        trackDetails = null
        selectedMusicTrack = null
        likedTrackMetadata = ({})
        metadataRetryAt = 0
    }
    onLocalSelectedChanged: {
        if (!localSelected) {
            cancelLocalVolume()
            artRequestedUri = ""
            artResultUri = ""
            artResultImages = []
            trackDetails = null
            metadataRetryAt = 0
        }
    }
    readonly property bool currentPlaying: localSnapshot ?
        (localSnapshot.status === "playing" || localSnapshot.status === "buffering") : playbackState.is_playing
    property double playheadNow: Date.now()
    readonly property int currentPosition: {
        if (localSnapshot && currentItem) {
            var pending = pendingLocalSeek
            if (pending && pending.uri === currentItem.uri && playheadNow < pending.until)
                return Local.clampPosition(pending.position, currentItem.duration_ms)
            return Local.positionAt(localSnapshot, currentItem.duration_ms, playheadNow)
        }
        return Local.clampPosition(playbackState.progress_ms, currentItem ? currentItem.duration_ms : 0)
    }
    readonly property bool canSeekCurrentItem: !!currentItem && !!currentItem.uri &&
        Number(currentItem.duration_ms) > 0 &&
        (localSelected ? !!localSnapshot && localTransport && !app.soloist.spokenCallback :
                         app.hasValidToken)

    Timer {
        interval: 250
        repeat: true
        running: !!localSnapshot && (Qt.application.active || currentPlaying ||
                 !!pendingLocalSeek || cover.status === Cover.Active)
        onTriggered: {
            playheadNow = Date.now()
            if (pendingLocalSeek && playheadNow >= pendingLocalSeek.until) {
                pendingLocalSeek = null
                app.showErrorMessage(null, qsTr("Soloist did not confirm the requested playback position."))
            }
            // The legacy progress consumer (cover, MPRIS and mini-player)
            // receives the same anchor-based position, without double ticking.
            if (localSnapshot) playbackState.progress_ms = currentPosition
        }
    }

    function selectLocalPlayback(entry) {
        selectedSpokenEntry = entry
        explicitlyLocal = true
        app.deviceName.value = Local.deviceName
        var id = verifiedLocalDeviceId
        for (var i = 0; !id && i < devicesModel.count; ++i) {
            if (devicesModel.get(i).name === Local.deviceName) {
                id = devicesModel.get(i).id
                break
            }
        }
        app.deviceId.value = id
        app.deviceName.sync()
        app.deviceId.sync()
        if (app.soloist.snapshot) updateLocalState(app.soloist.snapshot)
    }

    // A freshly matched active local state is authoritative, even if the
    // Spotify Web API uses a different display name for the same session.
    function recognizeLocalReceiver(web) {
        if (!app.useSoloist || !app.soloist.serviceRunning || app.accountDisconnected ||
                remoteTransferPending || Date.now()-remoteTransferAt < 1500 ||
                !Local.matchingActiveReceiver(app.soloist.snapshot,web,
                    app.soloist.snapshotReceivedAt,Date.now())) return false
        var device = web.device
        if (!localSelected && app.deviceName.value &&
                app.deviceName.value !== device.name && app.deviceId.value !== device.id) return false
        verifiedLocalDeviceId = device.id
        if (device.name !== Local.deviceName) localConnectAliasId = device.id
        if (!localSelected) selectLocalPlayback(selectedSpokenEntry)
        else if (app.deviceId.value !== device.id) {
            app.deviceId.value = device.id
            app.deviceId.sync()
        }
        return true
    }

    function updateLocalState(state) {
        if (!localSelected) return
        var known = playbackState.device
        for (var i = 0; i < devicesModel.count; ++i)
            if (devicesModel.get(i).name === Local.deviceName) { known = devicesModel.get(i); break }
        playheadNow = Date.now()
        var adapted = Local.convert(state, known, playbackState.item, selectedSpokenEntry, playheadNow)
        if (!adapted) return
        var priorSeek = pendingLocalSeek
        var reconciled = Local.reconcileSeek(pendingLocalSeek,
            adapted.item && adapted.item.uri, adapted.progress_ms, playheadNow, state.position)
        pendingLocalSeek = reconciled.pending
        if (reconciled.timedOut)
            app.showErrorMessage(null, qsTr("Soloist did not confirm the requested playback position."))
        adapted.progress_ms = Local.clampPosition(reconciled.position, adapted.item.duration_ms)
        var oldContextUri = playbackState.context && playbackState.context.uri
        playbackState.importState(adapted)
        // Report MPRIS discontinuities only after the receiver confirms the
        // same-item seek, not on an optimistic slider update or failed command.
        if (priorSeek && priorSeek.acknowledged && !reconciled.pending && !reconciled.timedOut &&
                adapted.item && adapted.item.uri === priorSeek.uri)
            seekConfirmed(adapted.progress_ms)
        var newContextUri = adapted.context && adapted.context.uri
        if (playbackState.spoken || oldContextUri !== newContextUri) playbackState.contextDetails = null
        if (!playbackState.spoken && newContextUri && oldContextUri !== newContextUri) {
            var expected = newContextUri
            var type = adapted.context.type
            var response = function(error, data) {
                if (!error && data && localSelected && playbackState.context && playbackState.context.uri === expected)
                    playbackState.contextDetails = data
            }
            var id = Util.getIdFromURI(expected)
            if (type === "album") Spotify.getAlbum(id, {}, response)
            else if (type === "artist") Spotify.getArtist(id, {}, response)
            else if (type === "playlist") Spotify.getPlaylist(id, {}, response)
        }
    }

    Connections {
        target: app.soloist
        onSnapshotChanged: {
            if (localSelected && app.soloist.snapshot) {
                updateLocalState(app.soloist.snapshot)
                if (!volumeCommandBusy && pendingLocalVolume >= 0 &&
                        typeof app.soloist.snapshot.volume === "number" &&
                        Local.boundedVolume(app.soloist.snapshot.volume) === pendingLocalVolume) {
                    pendingLocalVolume = -1
                    volumeConfirmation.stop()
                }
            }
        }
    }

    Timer {
        interval: app.listening.nearSpokenEnd ? 700 : Native.pollInterval(Qt.application.active || cover.status === Cover.Active,
            currentPlaying, !!pendingLocalSeek, app.listening.sleepActive, !!localSnapshot)
        repeat: true
        running: localSelected
        // Keep tracking an externally resumed paused receiver even on the
        // lock screen; skip Web API polling in background if it is inactive.
        onTriggered: refreshPlaybackState(!Qt.application.active && cover.status !== Cover.Active)
    }

    // Check local state even when a stale Connect preference was saved.
    Timer {
        interval: 2000
        repeat: true
        running: !app.accountDisconnected && app.useSoloist && app.soloist.serviceRunning &&
                 app.soloist.localControlConfigured && !localSelected && !remoteTransferPending &&
                 (Qt.application.active || currentPlaying || cover.status === Cover.Active)
        onTriggered: app.soloist.refreshSnapshot(function(error, state) {
            if (app.accountDisconnected || error || !state || !state.is_active || remoteTransferPending) return
            if (!app.deviceName.value) {
                selectLocalPlayback(selectedSpokenEntry)
                updateLocalState(state)
            }
            refreshWebPlaybackState()
        })
    }

    Timer {
        interval: 5000
        repeat: true
        running: localSelected && !!localSnapshot && app.webPlaybackAllowed &&
                 Qt.application.active && !verifiedLocalDeviceId
        onTriggered: refreshWebPlaybackState()
    }
    Connections {
        target: app.soloist
        onServiceRunningChanged: if (!app.soloist.serviceRunning) {
            verifiedLocalDeviceId = ""
            localConnectAliasId = ""
        }
    }

    Timer {
        id: localRefresh
        interval: 350
        onTriggered: refreshPlaybackState()
    }

    function runLocal(args, callback, apply) {
        app.soloist.control(args, function(error) {
            if (!error && apply && localSelected) apply()
            if (callback) callback(error || null)
            else if (error) app.showErrorMessage(null, error)
            localRefresh.restart()
        })
    }

    function playbackOptions() {
        var id = getDeviceId()
        return id && id !== "-1" ? {device_id: id} : {}
    }

    ListModel {
        id: devicesModel
    }

    Timer {
        id: handleRendererInfo
        interval: 1000
        onRunningChanged: if (running) refreshCount = 0
        running: !localSelected && app.webPlaybackAllowed && (playbackState.is_playing || Qt.application.active || cover.status === Cover.Active)
        property int refreshCount: 0
        repeat: true
        onTriggered: {
            // Local playback has a timestamp anchor and its own playhead timer.
            if (localSelected) return
            // Estimate the Web API position between refreshes.
            if (playbackState.is_playing && playbackState.item) {
                if (playbackState.progress_ms < playbackState.item.duration_ms) {
                    playbackState.progress_ms = Math.min(playbackState.item.duration_ms, playbackState.progress_ms + 1000)
                } else
                    playbackState.progress_ms = playbackState.item.duration_ms
            }

            // close to switching tracks so refresh every time
            // also reload playbackState if we haven't done it in a long time
            if(app.listening.nearConnectEnd || (playbackState.is_playing && playbackState.item
               && (playbackState.item.duration_ms - playbackState.progress_ms) < 3000)) {
                refreshPlaybackState()
                refreshCount = 0
            } else if (++refreshCount >= 5) {
                refreshPlaybackState()
                refreshCount = 0
            }
        }
    }

    Connections {
        target: Qt.application
        onActiveChanged: if (Qt.application.active) { refreshPlaybackState(); requestArtwork() }
    }
    Connections {
        target: app
        onHasValidTokenChanged: {
            if(app.hasValidToken) {
                refreshPlaybackState()
                reloadDevices()
                requestArtwork()
            }
        }
    }

    Timer {
        id: timer
        function setTimeout(cb, delayTime) {
            interval = delayTime;
            repeat = false;
            triggered.connect(cb);
            triggered.connect(function() {
                triggered.disconnect(cb); // This is important
            });
            start();
        }
    }

    function updateVolume(value) {
        var device = {}
        for (var key in playbackState.device) device[key] = playbackState.device[key]
        device.volume_percent = value
        playbackState.device = device
    }

    // The displayed and editable volume is always the selected receiver's
    // volume, not the independent system output gain.
    readonly property bool phoneVolumeTarget: !app.accountDisconnected && (localSelected ||
        (legacyLocal && (!app.deviceName.value || app.deviceName.value === playbackState.device.name)))
    readonly property bool localVolumeReady: localSelected && localTransport && !!localSnapshot &&
        typeof localSnapshot.volume === "number"
    readonly property int receiverVolume: localSelected && localSnapshot && typeof localSnapshot.volume === "number" ?
        Local.boundedVolume(localSnapshot.volume) : Local.boundedVolume(playbackState.device.volume_percent)
    readonly property var volumeTargetDevice: {
        var id = getDeviceId()
        if (!id) return null
        for (var i = 0; i < devicesModel.count; ++i) {
            var device = devicesModel.get(i)
            if (device.id === id) return device
        }
        return playbackState.device.id === id ? playbackState.device : null
    }
    readonly property bool volumeAvailable: !app.accountDisconnected && (localSelected ? localVolumeReady :
        app.webPlaybackAllowed && !!volumeTargetDevice && volumeTargetDevice.supports_volume !== false &&
        !volumeTargetDevice.is_restricted)
    property int pendingLocalVolume: -1
    property bool volumeCommandBusy: false
    property int volumeSession: 0
    readonly property int playbackVolume: localSelected && pendingLocalVolume >= 0 ? pendingLocalVolume : receiverVolume
    readonly property bool observeHardwareVolume: localVolumeReady && currentPlaying &&
        phoneVolume.available && !phoneVolume.callActive
    property double lastVolumeKeyAt: 0
    property int lastPhoneVolume: -1
    property int lastPhoneStepCount: 0
    property int lastPhoneRoute: -2

    Binding {
        target: phoneVolume
        property: "enabled"
        value: localVolumeReady
    }
    Binding {
        target: phoneVolume
        property: "refreshInterval"
        value: Qt.application.active ? 500 : 1000
    }
    Binding {
        target: volumeKeys
        property: "enabled"
        // Resource policy itself arbitrates calls and other higher-priority apps.
        // The read-only call-state check is an additional guard when available.
        value: localVolumeReady && Qt.application.active && !phoneVolume.callActive
    }
    Connections {
        target: volumeKeys
        onAdjustmentRequested: {
            if (localVolumeReady && volumeKeys.acquired && !phoneVolume.callActive) {
                lastVolumeKeyAt = Date.now()
                setVolume(playbackVolume + delta)
            }
        }
        onChanged: resetPhoneVolumeBaseline()
    }
    Connections {
        target: phoneVolume
        onChanged: observePhoneVolume()
    }
    Connections {
        target: app
        onAudioOutputRouteChanged: resetPhoneVolumeBaseline()
    }
    onObserveHardwareVolumeChanged: resetPhoneVolumeBaseline()
    onLocalVolumeReadyChanged: {
        resetPhoneVolumeBaseline()
        if (!localVolumeReady && !localSelected) cancelLocalVolume()
    }

    function resetPhoneVolumeBaseline() {
        lastPhoneVolume = -1
        lastPhoneStepCount = 0
        lastPhoneRoute = -2
        if (observeHardwareVolume) {
            lastPhoneVolume = phoneVolume.percent
            lastPhoneStepCount = phoneVolume.stepCount
            lastPhoneRoute = app.audioOutputRoute
        }
    }
    function observePhoneVolume() {
        if (!observeHardwareVolume || phoneVolume.callActive ||
                lastPhoneVolume < 0 || lastPhoneStepCount !== phoneVolume.stepCount ||
                lastPhoneRoute !== app.audioOutputRoute) {
            resetPhoneVolumeBaseline()
            return
        }
        // When the compositor owns the keys (including lock screen), mirror
        // the relative media-volume change without forcing the phone's gain.
        var delta = phoneVolume.percent - lastPhoneVolume
        lastPhoneVolume = phoneVolume.percent
        // Some Sailfish releases deliver a system-volume change even when
        // scale-button resources are granted. Ignore that duplicate only
        // after an actual key event, not merely because the grant exists.
        if (delta && Date.now() - lastVolumeKeyAt > 1500) setVolume(playbackVolume + delta)
    }

    function cancelLocalVolume() {
        ++volumeSession
        volumeCommandBusy = false
        pendingLocalVolume = -1
        if (volumeSend) volumeSend.stop()
        if (volumeConfirmation) volumeConfirmation.stop()
    }
    Timer {
        id: volumeSend
        interval: 120
        onTriggered: flushLocalVolume()
    }
    Timer {
        id: volumeConfirmation
        interval: 5000
        onTriggered: {
            pendingLocalVolume = -1
            refreshPlaybackState()
        }
    }
    function flushLocalVolume() {
        if (!localSelected || !localTransport) { cancelLocalVolume(); return }
        if (volumeCommandBusy || pendingLocalVolume < 0) return
        var sent = pendingLocalVolume
        var generation = volumeSession
        volumeCommandBusy = true
        app.soloist.control(["volume", String(sent)], function(error) {
            if (generation !== volumeSession || !localSelected) return
            volumeCommandBusy = false
            if (error) {
                if (pendingLocalVolume === sent) {
                    pendingLocalVolume = -1
                    app.showErrorMessage(null, error)
                }
            } else {
                updateVolume(sent)
                if (pendingLocalVolume === sent) {
                    if (receiverVolume === sent) pendingLocalVolume = -1
                    else volumeConfirmation.restart()
                }
            }
            if (pendingLocalVolume >= 0 && pendingLocalVolume !== sent) volumeSend.restart()
            localRefresh.restart()
        })
    }
    function setVolume(volume) {
        var value = Local.boundedVolume(volume)
        if (localSelected) {
            if (!localTransport) { localRefresh.restart(); return }
            if (value === playbackVolume) return
            volumeConfirmation.stop()
            pendingLocalVolume = value
            volumeSend.restart()
            return
        }
        // A local selection must never fall through to a remote volume request.
        if (!volumeAvailable) return
        Spotify.setVolume(value, playbackOptions(), function(error) {
            if (!error) updateVolume(value)
            else app.showErrorMessage(error, qsTr("Volume change failed"))
        })
    }

    function seekRelative(delta) {
        if (!canSeekCurrentItem || !currentItem) return
        seek(currentPosition + delta, currentItem.uri)
    }

    function seek(position, expectedUri) {
        var item = currentItem
        if (!canSeekCurrentItem || !item || (expectedUri && expectedUri !== item.uri)) {
            refreshPlaybackState()
            return
        }
        var value = Local.clampPosition(position, item.duration_ms)
        var uri = item.uri
        if (localSelected) {
            // Use the active receiver's item/URI, not the old Web API state.
            // Preserve the requested position immediately, then wait for a
            // receiver snapshot to confirm it (including a seek while paused).
            app.listening.userSeek()
            var sequence = ++localSeekSerial
            playheadNow = Date.now()
            pendingLocalSeek = {uri: uri, position: value, issuedAt: playheadNow,
                                acknowledged: false, until: playheadNow + 12000}
            playbackState.progress_ms = value
            runLocal(["seek", String(value)], function(error) {
                if (sequence !== localSeekSerial || !pendingLocalSeek ||
                        pendingLocalSeek.uri !== uri) return
                if (error) {
                    pendingLocalSeek = null
                    if (localSnapshot) updateLocalState(localSnapshot)
                    app.showErrorMessage(null, error)
                } else {
                    var now = Date.now()
                    pendingLocalSeek = {uri: uri, position: value, issuedAt: pendingLocalSeek.issuedAt,
                                        acknowledged: true, until: now + 8000}
                    playheadNow = now
                }
            })
            return
        }
        app.listening.rememberConnectSeek(uri, value)
        // The Web API must not seek to exactly the duration: that would skip
        // into the next track. Clip only this remote route to the current item.
        if (item.duration_ms > 0) value = Math.min(value, item.duration_ms - 1)
        Spotify.seek(value, playbackOptions(), function(error) {
            if (!error && !localSelected && currentItem && currentItem.uri === uri) {
                playbackState.progress_ms = value
                seekConfirmed(value)
            }
            else if (error) app.showErrorMessage(error, qsTr("Seek failed"))
        })
    }

    ListModel {
        id: tmpDevicesModel
    }

    function checkForNewDevices() {
        Spotify.getMyDevices(function(error, data) {
            if (data) {
                try {
                    var i, j, added, removed, changed, found, device

                    // a new one has been added?
                    added = false
                    for(i=0; i < data.devices.length; i++) {
                        found = false
                        for(j=0; j < devicesModel.count; j++) {
                            device = devicesModel.get(j)
                            if(data.devices[i].id === device.id) {
                                found = true
                                break
                            }
                        }
                        if(!found) {
                            added = true
                            break
                        }
                    }
                    // an old one has been removed?
                    removed = false
                    for(i=0; i < devicesModel.count; i++) {
                        found = false
                        device = devicesModel.get(i)
                        for(j=0; j < data.devices.length; j++) {
                            if(data.devices[j].id === device.id) {
                                found = true
                                break
                            }
                        }
                        if(!found) {
                            removed = true
                            break
                        }
                    }
                    // changed
                    changed = false
                    for(i=0; i < data.devices.length; i++) {
                        for(j=0; j < devicesModel.count; j++) {
                            device = devicesModel.get(j)
                            if(data.devices[i].id === device.id) {
                                if(Util.hasDeviceChanged(data.devices[i], device))
                                    changed = true
                                break
                            }
                        }
                        if(changed)
                            break
                    }
                    if(added || removed || changed) {
                        devicesModel.clear();
                        for(i=0; i < data.devices.length; i++) {
                            devicesModel.append(data.devices[i])
                            //if (data.devices[i].is_active)
                            //    playbackState.device = data.devices[i]
                        }
                        //console.log("controller.checkForNewDevices: list differs")
                        // A receiver may have acquired a new Connect identifier.
                    // Rebind only a uniquely identified active saved receiver
                    // (or the known local Soloist); never transfer or start playback.
                    var recovered = localSelected ? null : Native.recoveredReceiver(data.devices, app.deviceId.value, app.deviceName.value)
                    if (recovered && recovered.id !== app.deviceId.value) {
                        app.deviceId.value = recovered.id
                        app.deviceId.sync()
                    }
                    devicesReloaded()
                    if (localSelected) refreshWebPlaybackState()
                    }
                } catch (err) {
                    console.log("controller.checkForNewDevices: error: " + err)
                }
            }
        })
    }

    signal devicesReloaded()

    function reloadDevices() {
        Spotify.getMyDevices(function(error, data) {
            if (data) {
                try {
                    console.log("controller.reloadDevices: #devices: " + data.devices.length)
                    devicesModel.clear();
                    for (var i=0; i < data.devices.length; i++) {
                        devicesModel.append(data.devices[i]);
                        if (data.devices[i].is_active && !localSelected)
                            playbackState.device = data.devices[i]
                    }
                    devicesReloaded()
                    if (localSelected) refreshWebPlaybackState()
                } catch (err) {
                    console.log("controller.reloadDevices: error: " + err)
                }
            } else {
                console.log("controller.reloadDevices: No Data for getMyDevices")
            }
        })
    }

    function delayedRefreshPlaybackState() {
        // for some reason we need to wait
        // thx spotify
        handleRendererInfo.refreshCount = 0
        timer.setTimeout(function () {
            refreshPlaybackState();
        }, 300)
    }

    function next(callback) {
        if (localTransport) {
            if (app.listening.nextRequested()) { if (callback) callback(null); return }
            runLocal(["next"], callback)
            return
        }
        app.listening.userSelection()
        // TODO: use playback queue to find out what happens next!
        // exciting!
        Spotify.skipToNext(playbackOptions(), function(error, data) {
            if (callback)
                callback(error, data)
            refreshPlaybackState()
        })
    }

    function previous(callback) {
        if (localTransport) {
            if (app.listening.transitioning || app.soloist.spokenCallback || app.listening.navigateSpoken(-1)) { if (callback) callback(null); return }
            app.listening.userSelection()
            runLocal(["prev"], callback); return
        }
        app.listening.userSelection()
        Spotify.skipToPrevious(playbackOptions(), function(error, data) {
            if (callback)
                callback(error, data)
            refreshPlaybackState()
        })
    }

    function play(callback) {
        app.listening.resumeRequested()
        if (localTransport) {
            runLocal(["play"], callback, function() { playbackState.is_playing = true })
            return
        }
        Spotify.play(playbackOptions(), function(error, data) {
            if(!error) {
                playbackState.is_playing = true;
                if(_waitForPlaybackState)
                    _ignorePlaybackState = true
                delayedRefreshPlaybackState()
            }
            if (callback)
                callback(error, data)
            else if(error)
                app.showErrorMessage(error, data)
        })
    }

    function pause(callback) {
        likedRequest = null
        ++shuffleRequestSerial
        pendingShuffle = null
        app.listening.pauseRequested()
        if (localTransport) {
            runLocal(["pause"], callback, function() { playbackState.is_playing = false })
            return
        }
        Spotify.pause(playbackOptions(), function(error, data) {
            if(!error) {
                playbackState.is_playing = false;
                if(_waitForPlaybackState)
                    _ignorePlaybackState = true
                delayedRefreshPlaybackState()
            }
            if (callback)
                callback(error, data)
            else if(error)
                app.showErrorMessage(error, data)
        })
    }

    function playPause(callback) {
        if (currentPlaying)
            pause(callback);
        else
            play(callback);
    }

    function setRepeat(value, callback) {
        if (localTransport) {
            runLocal(["repeat", value], callback, function() { playbackState.repeat_state = value })
            return
        }
        Spotify.setRepeat(value, playbackOptions(), function(error, data) {
            if (!error) {
                playbackState.repeat_state = value;
                delayedRefreshPlaybackState();
            }

            if (callback) callback(error, data)
        })
    }

    function setShuffle(value, callback) {
        if (localTransport) {
            runLocal(["shuffle", value ? "on" : "off"], callback, function() { playbackState.shuffle_state = value })
            return
        }
        Spotify.setShuffle(value, playbackOptions(), function(error, data) {
            if (!error) {
                playbackState.shuffle_state = value;
                delayedRefreshPlaybackState();
            }

            if (callback) callback(error, data)
        })
    }

    // this allows to check if a response is underway (with possibly outdated info)
    property bool _waitForPlaybackState: false
    property bool _ignorePlaybackState: false

    function refreshPlaybackState(localOnly) {
        if (app.accountDisconnected) return
        if (localSelected) {
            app.soloist.refreshSnapshot(function(error, state) {
                if (!localSelected) return
                if (state && state.is_active) {
                    // Also import the result explicitly; do not depend on a
                    // snapshotChanged connection having run in the right order.
                    updateLocalState(state)
                    return
                }
                // Only use Web API state when the local receiver is inactive or the
                // user has not enabled the optional local interface.
                if (!localOnly) refreshWebPlaybackState()
            })
            return
        }
        refreshWebPlaybackState()
    }

    function refreshWebPlaybackState() {
        if (_waitForPlaybackState || !app.webPlaybackAllowed) return
        _waitForPlaybackState = true
        var oldContextId = playbackState.context ? playbackState.context.uri : undefined;
        var selection = app.listening.serial

        Spotify.getMyCurrentPlaybackState({additional_types: 'track,episode'}, function (error, state) {
            _waitForPlaybackState = false
            if(_ignorePlaybackState) {
                _ignorePlaybackState = false
                return
            }

            if (!error && state && selection === app.listening.serial) recognizeLocalReceiver(state)
            if (localSelected && app.soloist.snapshot && app.soloist.snapshot.is_active) {
                // A Web API state for the very same track can supply missing
                // creator details without another catalogue request.
                var observed = app.soloist.snapshot.item
                if (!error && state && state.item && observed && state.item.uri === observed.uri &&
                        /^spotify:track:/.test(observed.uri) && Local.namedArtists(state.item.artists).length)
                    trackDetails = state.item
                updateLocalState(app.soloist.snapshot)
                return
            }
            if (!error && !localSelected && selection === app.listening.serial) app.listening.observeConnect(state)
            if (!error && (!state || !state.item)) {
                playbackState.clearState(state && state.device)
                return
            }
            if (state && !error) {
                playbackState.importState(state)
                if (playbackState.spoken || !state.context) {
                    playbackState.contextDetails = null
                } else if (state.context && state.context.uri !== oldContextId) {
                    var cid = Util.getIdFromURI(playbackState.context.uri)
                    switch (state.context.type) {
                        case 'album':
                            Spotify.getAlbum(cid, {}, function(error, data) {
                                playbackState.contextDetails = data
                            })
                            break
                        case 'artist':
                            Spotify.getArtist(cid, {}, function(error, data) {
                                playbackState.contextDetails = data
                            })
                            break
                        case 'playlist':
                            Spotify.getPlaylist(cid, {}, function(error, data) {
                                playbackState.contextDetails = data
                            })
                            break
                        default:
                            playbackState.contextDetails = null
                    }
                } else {
                    // ToDo why is this?
                    // Disabled since we lose ifo on what is being played
                    //playbackState.contextDetails = undefined
                }
            }
        })
        //reloadDevices() Why is this here? The info is not used.
    }

    property var likedRequest: null
    readonly property bool likedLoading: !!likedRequest && likedRequest.selection === app.listening.serial && app.hasValidToken && app.id === likedRequest.account
    Connections {
        target: app
        onHasValidTokenChanged: if (!app.hasValidToken) likedRequest = null
        onIdChanged: likedRequest = null
    }
    function playLikedSongs(startUri, shuffled) {
        if (!app.hasValidToken || !app.id) return
        var device = getDeviceId()
        if (!device) {
            app.showErrorMessage(null, qsTr("Select a playback device before playing Liked Songs."))
            reloadDevices()
            return
        }
        pendingShuffle = null
        app.listening.userSelection()
        var request = {selection:app.listening.serial,account:app.id,device:device,
            local:localSelected,startedAt:Date.now()}
        likedRequest = request
        function active() {
            var valid = likedRequest === request && request.selection === app.listening.serial &&
                app.hasValidToken && app.id === request.account && !app.accountDisconnected &&
                !app.listening.userPaused && request.local === localSelected && getDeviceId() === device
            if (!valid && likedRequest === request) likedRequest = null
            return valid
        }
        Library.collectLikedTracks(Spotify.getMySavedTracks,active,Util.isTrackPlayable,function(error,tracks) {
            if (!active()) return
            if (error || !tracks) {
                likedRequest = null
                app.showErrorMessage(error,qsTr("Could not load all Liked Songs. Playback was not changed."))
                return
            }
            var sequence = Library.likedSequence(tracks,startUri,shuffled,Math.random)
            if (!sequence.length) {
                likedRequest = null
                app.showErrorMessage(null,startUri ? qsTr("This song is no longer available in Liked Songs.") : qsTr("No playable Liked Songs found."))
                return
            }
            // Spotify owns the run of tracks, so playback continues when the
            // screen is locked. Do not alter the user's playlists or queue.
            var uris = sequence.map(function(track) { return track.uri })
            Spotify.play({device_id:device,uris:uris},function(err) {
                if (!active()) return
                likedRequest = null
                if (err) {
                    app.showErrorMessage(err,qsTr("Could not start Liked Songs on this device."))
                    return
                }
                selectedMusicTrack = sequence[0]
                // Reuse the catalogue data just read for this collection,
                // including for subsequent tracks while the phone is locked.
                var details = {}
                for (var i=0;i<sequence.length;++i) {
                    var t=sequence[i], album=t.album || {}
                    details[t.uri] = {uri:t.uri,name:t.name,artists:Local.namedArtists(t.artists),
                        duration_ms:t.duration_ms,album:{id:album.id,name:album.name,release_date:album.release_date}}
                }
                likedTrackMetadata = details
                // An explicitly shuffled URI order is already random. Turn
                // off a previous shuffle setting only after music is confirmed.
                pendingShuffle = {likedUris:uris,
                    uri:"",device:device,local:request.local,selection:request.selection,
                    value:false,deadline:Date.now()+12000}
                refreshPlaybackState()
            })
        })
    }

    function playTrack(track) {
        app.listening.userSelection()
        selectedMusicTrack = track
        likedTrackMetadata = ({})
        if (localTransport) {
            runLocal(["play", track.uri], null, null)
            return
        }
        var receiver = getDeviceId()
        if (localSelected && !receiver) {
            app.showErrorMessage(null, qsTr("Reload Devices to find Jolla (Soloist) before starting music."))
            reloadDevices()
            return
        }
        Spotify.play({
            'device_id': receiver,
            'uris': [track.uri]
        }, function(error, data) {
            if(!error) {
                playbackState.item = track
                refreshPlaybackState();
            } else
                app.showErrorMessage(error, qsTr("Play Failed"))
        })
    }

    property var pendingShuffle: null
    property int shuffleRequestSerial: 0

    // Shuffle is rejected while a spoken-audio context is active. Start the
    // requested music context first, then wait for the selected receiver to
    // actually report that context and a track before enabling shuffle.
    Timer {
        interval: 650
        repeat: true
        running: pendingShuffle !== null
        onTriggered: checkPendingShuffle()
    }
    function checkPendingShuffle() {
        var request = pendingShuffle
        if (!request) return
        if (request.selection !== app.listening.serial || app.accountDisconnected ||
                request.local !== localSelected ||
                (!request.local && request.device && getDeviceId() !== request.device)) {
            pendingShuffle = null
            return
        }
        var webReceiver = !!playbackState.device && playbackState.device.is_active &&
            (!request.device || playbackState.device.id === request.device)
        var selectedReceiver = request.local ? (!!localSnapshot && localSnapshot.status === "playing" && localTransport) ||
            (!!request.likedUris && !localSnapshot && !localTransport && webReceiver) : webReceiver
        if (selectedReceiver && currentPlaying && currentItem &&
                /^spotify:track:/.test(currentItem.uri || "") &&
                (request.likedUris ? request.likedUris.indexOf(currentItem.uri) !== -1 :
                    playbackState.context && playbackState.context.uri === request.uri)) {
            pendingShuffle = null
            // Match the verified target; a genuinely restricted receiver
            // may still reject shuffle, but the music should keep playing.
            if (request.likedUris && !playbackState.shuffle_state) return
            setShuffle(request.value !== false, function(error) {
                if (error && request.selection === app.listening.serial)
                    app.showErrorMessage(error, request.likedUris ? qsTr("Liked Songs started, but shuffle could not be reset.") : qsTr("Playlist started, but shuffle is unavailable"))
            })
        } else if (Date.now() >= request.deadline) {
            pendingShuffle = null
            app.showErrorMessage(null, request.likedUris ? qsTr("Could not confirm Liked Songs playback. Shuffle was not changed.") : qsTr("Could not confirm the new playlist. Shuffle was not changed."))
        } else refreshPlaybackState()
    }

    function playContext(context, shuffled) {
        if (!context || !context.uri) return
        likedTrackMetadata = ({})
        pendingShuffle = null
        var requestSerial = ++shuffleRequestSerial
        app.listening.userSelection()
        var selection = app.listening.serial
        var device = getDeviceId()
        var local = localSelected
        var options = {context_uri: context.uri}
        if (device) options.device_id = device
        // Never send a context command to an unrelated active device when
        // Soloist is selected but its Connect identifier has not been found.
        if (local && !device && !localTransport) {
            app.showErrorMessage(null, qsTr("Reload Devices to find Jolla (Soloist) before starting a playlist."))
            reloadDevices()
            return
        }
        function started(error, data) {
            if (requestSerial !== shuffleRequestSerial || selection !== app.listening.serial || app.accountDisconnected) return
            if (!error) {
                if (shuffled) pendingShuffle = {uri:context.uri, device:device, local:local,
                    selection:selection, deadline:Date.now()+12000}
                refreshPlaybackState()
            } else
                app.showErrorMessage(error, qsTr("Play Failed"))
        }
        if (localTransport) runLocal(["play", context.uri], started, null)
        else Spotify.play(options, started)
    }

    function playTrackInContext(track, context, position) {
        app.listening.userSelection()
        selectedMusicTrack = track
        likedTrackMetadata = ({})
        // Do not use a different receiver as a fallback for Soloist.
        if (localSelected && !getDeviceId()) {
            if (localTransport) {
                runLocal(["play", track.uri], null, null)
                reloadDevices()
            } else {
                app.showErrorMessage(null, qsTr("Reload Devices to find Jolla (Soloist) before starting music."))
                reloadDevices()
            }
            return
        }
        if (getDeviceId() || playbackState.device) {
            Spotify.play({
                "device_id": getDeviceId(),
                "context_uri": context.uri,
                "offset": context.uri.indexOf("spotify:playlist:") === 0 && position >= 0
                          ? {"position": position}
                          : {"uri": track.linked_from ? track.linked_from.uri : track.uri}
            }, function (error, data) {
                if (!error) {
                    playbackState.item = track
                    refreshPlaybackState();
                } else {
                    app.showErrorMessage(error, qsTr("Play failed"))
                }
            })
        } else {
            // TODO: handle that
            app.showErrorMessage(null, qsTr("No device selected"))
        }
    }

    function getDeviceId() {
        var selected = app.deviceId.value
        if (localSelected) {
            // An active phone/remote Connect device is not a fallback for
            // the separately managed local Soloist receiver.
            if (verifiedLocalDeviceId) return verifiedLocalDeviceId
            if (app.deviceName.value === Local.deviceName && selected && selected !== "-1") return selected
            for (var i = 0; i < devicesModel.count; ++i) {
                var local = devicesModel.get(i)
                if (local.name === Local.deviceName && local.id && local.id !== "-1") return local.id
            }
            var d = playbackState.device
            return d && d.name === Local.deviceName && d.id && d.id !== "-1" ? d.id : ""
        }
        if (selected && selected !== "-1") return selected
        return playbackState.device && playbackState.device.id !== "-1" ? playbackState.device.id : ""
    }

}

