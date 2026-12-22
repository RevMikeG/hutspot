/**
 * Optional Spotify Soloist service control for Hutspot.
 * License: MIT
 */
import QtQuick 2.0
import Sailfish.Silica 1.0
import org.nemomobile.dbus 2.0
import org.hildon.components 1.0
import "../SpokenAudio.js" as Spoken
import "../SoloistState.js" as State

Item {
    id: root

    readonly property string unitName: "hutspot-soloist.service"
    property bool serviceAvailable: false
    property string activeState: "unknown"
    property string lastError: ""
    property bool commandPending: false
    readonly property bool serviceRunning: activeState === "active"
    readonly property bool busy: commandPending || maintenanceChanging || activeState === "activating" ||
                                 activeState === "deactivating" || activeState === "reloading"
    readonly property string statusText: lastError !== "" ? lastError :
        !serviceAvailable ? qsTr("Soloist service not found. Follow the setup instructions.") :
        busy ? qsTr("Changing Soloist service state…") :
        serviceRunning ? (snapshot && snapshot.is_active ? qsTr("Soloist running and active.") :
            qsTr("Soloist running. For first-time pairing use the official Spotify app, then reload Devices.")) :
        activeState === "failed" ? qsTr("Soloist failed to start. Check service logs privately and verify the installed build and API key.") :
        qsTr("Soloist stopped.")

    // Status is checked directly by the C++ controller, independently of the
    // playback CLI process and the separately packaged maintenance scripts.
    readonly property string buildVersion: soloistMaintenance.buildVersion
    readonly property int daysRemaining: soloistMaintenance.daysRemaining
    readonly property bool apiKeyConfigured: soloistMaintenance.keyConfigured
    readonly property bool unitConfigured: soloistMaintenance.unitConfigured
    readonly property bool binaryPresent: soloistMaintenance.binaryPresent
    readonly property bool installationComplete: unitConfigured && binaryPresent
    readonly property bool localControlConfigured: soloistMaintenance.localControlConfigured
    readonly property bool backupAvailable: soloistMaintenance.backupAvailable
    readonly property bool helperAvailable: soloistMaintenance.helperAvailable
    readonly property string maintenanceMessage: soloistMaintenance.message
    readonly property bool maintenanceBusy: soloistMaintenance.busy
    readonly property bool maintenanceChecking: soloistMaintenance.checking
    readonly property bool maintenanceChanging: maintenanceBusy && !maintenanceChecking
    readonly property bool maintenanceAllowed: helperAvailable && !maintenanceBusy && !busy && !serviceRunning &&
        (activeState === "inactive" || activeState === "failed" || !serviceAvailable)
    property string notifiedBuild: ""
    property int notifiedExpiryBand: -1
    readonly property int expiryBand: daysRemaining === -999 || daysRemaining > 30 ? -1 :
        daysRemaining <= 0 ? 2 : daysRemaining <= 7 ? 1 : 0
    function notifyExpiry() {
        if (!app.useSoloist || maintenanceBusy || expiryBand < 0 || !Qt.application.active) return
        if (notifiedBuild !== buildVersion || notifiedExpiryBand < expiryBand) {
            notifiedBuild = buildVersion
            notifiedExpiryBand = expiryBand
            app.showErrorMessage(null, daysRemaining <= 0 ? qsTr("Soloist build expired. Update in Settings.") :
                qsTr("Soloist expires in %1 days. Update in Settings.").arg(daysRemaining))
        }
    }
    Connections {
        target: Qt.application
        onActiveChanged: {
            if (Qt.application.active && app.useSoloist) root.checkBuild()
        }
    }

    function checkBuild() {
        soloistMaintenance.check()
    }

    function runMaintenance(action, secret, localControl) {
        if (action === "status") checkBuild()
        else if (maintenanceAllowed) soloistMaintenance.run(action, secret || "", !!localControl)
    }

    Connections {
        target: soloistMaintenance
        onChanged: root.notifyExpiry()
        onOperationFinished: {
            root.refresh()
            recheck.restart()
        }
    }

    Timer {
        id: recheck
        interval: 500
        onTriggered: root.checkBuild()
    }

    Timer {
        interval: 86400000
        running: app.useSoloist
        repeat: true
        triggeredOnStart: true
        onTriggered: root.checkBuild()
    }

    function refresh() {
        manager.typedCall("LoadUnit", [{"type": "s", "value": unitName}],
            function(path) {
                unit.path = path
                unit.updateState()
                root.serviceAvailable = true
            },
            function() {
                root.serviceAvailable = false
                root.activeState = "unknown"
                unit.path = ""
            })
    }

    function start() {
        if (!serviceAvailable || busy || serviceRunning)
            return
        if (daysRemaining !== -999 && daysRemaining <= 0) {
            lastError = qsTr("Soloist build expired. Update in Settings.")
            return
        }
        request("StartUnit")
    }

    function stop() {
        if (serviceAvailable)
            request("StopUnit")
    }

    function request(method) {
        lastError = ""
        commandPending = true
        manager.typedCall(method,
            [{"type": "s", "value": unitName}, {"type": "s", "value": "replace"}],
            function(job) {
                root.commandPending = false
                root.refresh()
            },
            function() {
                root.commandPending = false
                root.lastError = qsTr("Could not control Soloist. Check the systemd user service.")
                root.refresh()
            })
    }

    // The CLI uses the official loopback-only endpoint created by opt-in setup.
    // No API keys are passed to or read by Hutspot.
    property var spokenCallback: null
    property string spokenUri: ""
    property int spokenPosition: 0
    property int pollAttempts: 0
    property bool spokenSeekIssued: false
    property int spokenSeekPolls: 0
    property int spokenGeneration: 0
    property string spokenBookUri: ""
    property bool spokenContextAttempt: false
    property bool spokenWalkBook: false
    property int spokenWalkSteps: 0
    property string spokenWalkExpected: ""
    property var spokenWalkPath: []
    property var snapshot: null
    property double snapshotReceivedAt: 0
    property bool localControlReady: false
    property var ctlQueue: []
    readonly property bool ctlBusy: ctl.callback !== null || ctlQueue.length > 0 || ctl.state !== Processes.NotRunning

    function runCtl(args, callback) {
        if (!serviceRunning) {
            callback(qsTr("Soloist is not running."), "")
            return
        }
        if (ctlQueue.length >= 12) {
            callback(qsTr("Soloist is busy."), "")
            return
        }
        ctlQueue = ctlQueue.concat([{args: args, callback: callback}])
        ctlPump.restart()
    }

    Timer {
        id: ctlPump
        interval: 10
        onTriggered: {
            if (ctl.callback || ctl.state !== Processes.NotRunning || !root.ctlQueue.length) return
            var request = root.ctlQueue[0]
            root.ctlQueue = root.ctlQueue.slice(1)
            ctl.callback = request.callback
            ctlTimeout.restart()
            ctl.start(StandardPaths.home + "/.local/bin/soloist",
                ["ctl"].concat(request.args).concat(["--data-dir", StandardPaths.home + "/.local/share/hutspot-soloist"]))
        }
    }

    function finishCtl(error, output) {
        ctlTimeout.stop()
        var callback = ctl.callback
        ctl.callback = null
        if (callback) callback(error, output)
        ctlPump.restart()
    }

    function rememberState(output) {
        var state = null
        try { state = JSON.parse(output) } catch (e) {}
        if (!State.validSnapshot(state)) return null
        state = State.withPositionAnchor(state, snapshot, Date.now())
        localControlReady = true
        snapshotReceivedAt = Date.now()
        snapshot = state
        return state
    }

    // Periodic state reads must not queue up in front of user commands.
    function refreshSnapshot(callback) {
        if (!serviceRunning || ctlBusy || spokenCallback || activationBusy) return false
        runCtl(["now", "--json"], function(error, output) {
            var state = error ? null : rememberState(output)
            if (!state) {
                localControlReady = false
                snapshotReceivedAt = 0
                snapshot = null
            }
            callback(error || (!state ? qsTr("Soloist playback state unavailable.") : ""), state)
        })
        return true
    }

    function control(args, callback) {
        if (args[0] === "pause" && spokenCallback)
            finishSpoken(qsTr("Playback paused."))
        runCtl(args, function(error) { callback(error) })
    }

    Process {
        id: ctl
        property var callback: null
        onErrorChanged: {
            if (ctl.error === Processes.FailedToStart)
                root.finishCtl(qsTr("Soloist executable unavailable."), "")
        }
        onFinished: {
            var output = ctl.readAllStandardOutput()
            ctl.readAllStandardError()
            root.finishCtl(ctl.exitCode === 0 && ctl.exitStatus === Processes.NormalExit ? "" :
                qsTr("Soloist control command failed. Enable local control using the updated setup script and confirm the receiver is paired."), output)
        }
    }

    Timer {
        id: ctlTimeout
        interval: 10000
        onTriggered: {
            if (ctl.state !== Processes.NotRunning)
                ctl.kill()
            root.finishCtl(qsTr("Soloist control command timed out."), "")
        }
    }

    // Explicit user-requested activation uses the local receiver, even when
    // Spotify's device list is incomplete. Never select it on an ACK alone.
    property var activationCallback: null
    property int activationGeneration: 0
    property int activationAttempts: 0
    readonly property bool activationBusy: activationCallback !== null

    function activateReceiver(callback) {
        if (!serviceRunning || !app.useSoloist || app.accountDisconnected ||
                busy || activationBusy || spokenCallback) {
            callback(qsTr("Soloist is unavailable or busy."))
            return
        }
        activationCallback = callback
        var generation = ++activationGeneration
        activationAttempts = 0
        runCtl(["activate"], function(error) {
            if (!activationCallback || generation !== activationGeneration) return
            if (error) finishActivation(error)
            else activationPoll.restart()
        })
    }

    Timer {
        id: activationPoll
        interval: 650
        onTriggered: root.verifyActivation(root.activationGeneration)
    }

    function verifyActivation(generation) {
        if (!activationCallback || generation !== activationGeneration) return
        if (!serviceRunning || !app.useSoloist || app.accountDisconnected) {
            finishActivation(qsTr("Soloist is no longer available."))
            return
        }
        runCtl(["now", "--json"], function(error, output) {
            if (!activationCallback || generation !== activationGeneration) return
            var state = error ? null : rememberState(output)
            if (state && state.is_active) finishActivation("", state)
            else if (error || ++activationAttempts >= 6)
                finishActivation(qsTr("Soloist did not confirm activation. Pair it using the official Spotify app, then try again."))
            else activationPoll.restart()
        })
    }

    function finishActivation(error, state) {
        activationPoll.stop()
        var callback = activationCallback
        activationCallback = null
        ++activationGeneration
        if (callback) callback(error, state)
    }

    onServiceRunningChanged: {
        if (!serviceRunning && activationBusy)
            finishActivation(qsTr("Soloist stopped before activation completed."))
    }

    function finishSpoken(error) {
        spokenPoll.stop()
        var callback = spokenCallback
        spokenCallback = null
        ++spokenGeneration
        if (callback) callback(error)
    }

    function playSpoken(uri, position, callback, bookUri, navigation) {
        if (!serviceRunning) {
            callback(qsTr("Start Soloist using Devices or Settings first."))
            return
        }
        if (spokenCallback) {
            callback(qsTr("Soloist is busy."))
            return
        }
        if (!/^spotify:(episode|chapter):[A-Za-z0-9]+$/.test(uri)) {
            callback(qsTr("Invalid spoken-audio URI."))
            return
        }
        spokenCallback = callback
        var generation = ++spokenGeneration
        spokenUri = uri
        spokenBookUri = /^spotify:show:[A-Za-z0-9]+$/.test(bookUri || "") ? bookUri : ""
        spokenContextAttempt = false
        spokenWalkBook = false
        spokenWalkSteps = 0
        spokenWalkExpected = ""
        spokenWalkPath = []
        spokenPosition = Math.max(0, Math.floor(Number(position) || 0))
        pollAttempts = 0
        spokenSeekIssued = false
        spokenSeekPolls = 0
        runCtl(["now","--json"], function(readError, output) {
            if (!spokenCallback || generation !== spokenGeneration) return
            var current = readError ? null : rememberState(output)
            var same = Spoken.matchesSoloistItem(current, uri)
            var inBook = Spoken.matchesBookContext(current, spokenBookUri)
            // Try opening the book as a collection, rather than replacing
            // the native chapter queue with a standalone chapter.
            if (spokenBookUri && (!same || !inBook)) {
                if (inBook && navigation && Spoken.matchesSoloistItem(current, navigation.fromUri) &&
                        (navigation.direction === 1 || navigation.direction === -1))
                    startSpokenCommand([navigation.direction === 1 ? "next" : "prev"], generation, true)
                else
                    startSpokenCommand(["play", spokenBookUri], generation, true)
                return
            }
            if (same && (current.status === "playing" || current.status === "buffering")) {
                spokenPoll.restart()
                return
            }
            startSpokenCommand(same && current.status === "paused" ? ["play"] : ["play", uri], generation, false)
        })
    }

    function startSpokenCommand(args, generation, contextAttempt) {
        if (!spokenCallback || generation !== spokenGeneration) return
        spokenContextAttempt = contextAttempt
        spokenWalkBook = contextAttempt && args[0] === "play" && args[1] === spokenBookUri
        spokenWalkExpected = ""
        spokenWalkPath = []
        pollAttempts = 0
        runCtl(args, function(error) {
            if (!spokenCallback || generation !== spokenGeneration) return
            if (error && contextAttempt) {
                // Not every catalogue item accepts a collection start.
                startSpokenCommand(["play", spokenUri], generation, false)
            } else if (error) finishSpoken(error)
            else spokenPoll.restart()
        })
    }

    // Opening a book starts at its first chapter on some receivers. Walk
    // only a verified path to the target in the native context queue, waiting
    // for each real chapter transition, so the remaining queue stays intact.
    function walkBookQueue(state, generation) {
        if (!spokenCallback || generation !== spokenGeneration) return
        var currentUri = state && state.item && state.item.uri || ""
        runCtl(["queue", "80", "--json"], function(error, output) {
            if (!spokenCallback || generation !== spokenGeneration) return
            var queue = null
            if (!error) {
                try { queue = JSON.parse(output) } catch(e) {}
            }
            var path = Spoken.nativeChapterPath(queue, spokenUri, currentUri)
            var previousPath = spokenWalkPath
            // Re-read the queue before every skip, and require its remaining
            // prefix to agree with the originally verified route.
            if (path.length && previousPath.length) {
                if (path.length !== previousPath.length) path = []
                else for (var i = 0; i < previousPath.length; ++i) {
                    if (!Spoken.sameChapterUri(path[i], previousPath[i])) { path = []; break }
                }
            }
            if (!path.length || spokenWalkSteps + path.length > 80) {
                if (spokenWalkSteps > 0 || ++pollAttempts >= 12) {
                    console.log("Hutspot audiobook: requested chapter not confirmed in native queue; using chapter fallback")
                    startSpokenCommand(["play", spokenUri], generation, false)
                } else spokenPoll.restart()
                return
            }
            if (!spokenWalkSteps)
                console.log("Hutspot audiobook: native queue confirmed; remaining chapter steps=" + path.length)
            spokenWalkPath = path
            spokenWalkExpected = path[0]
            ++spokenWalkSteps
            pollAttempts = 0
            runCtl(["next"], function(skipError) {
                if (!spokenCallback || generation !== spokenGeneration) return
                if (skipError) startSpokenCommand(["play", spokenUri], generation, false)
                else spokenPoll.restart()
            })
        })
    }

    Timer {
        id: spokenPoll
        interval: 650
        onTriggered: root.verifySpoken()
    }

    function verifySpoken() {
        if (!spokenCallback) return
        var generation = spokenGeneration
        runCtl(["now", "--json"], function(error, output) {
            if (!spokenCallback || generation !== spokenGeneration) return
            if (error) {
                finishSpoken(error)
                return
            }
            var state = rememberState(output)
            var matches = Spoken.isSoloistPlaying(state, spokenUri)
            // Before using a saved position, follow the collection's own
            // chapters to the exact target. Context metadata can be absent;
            // explicit conflicting contexts are never eligible for walking.
            if (spokenWalkBook && !matches) {
                var currentUri = state && state.item && state.item.uri || ""
                var contextUri = state && state.context && state.context.uri || ""
                var inContext = state && state.is_active &&
                    (!contextUri || Spoken.matchesBookContext(state, spokenBookUri))
                if (inContext && state.status === "playing" && Spoken.sameChapterUri(currentUri, currentUri)) {
                    if (!spokenWalkExpected && (contextUri || spokenWalkSteps > 0 || pollAttempts >= 2)) {
                        walkBookQueue(state, generation)
                        return
                    }
                    if (Spoken.sameChapterUri(currentUri, spokenWalkExpected)) {
                        spokenWalkExpected = ""
                        spokenWalkPath = spokenWalkPath.slice(1)
                        pollAttempts = 0
                        walkBookQueue(state, generation)
                        return
                    }
                }
            }
            // Allow the receiver to settle after a collection command. Never
            // seek an unrelated chapter, even if it is part of the same book.
            if (matches && (!spokenContextAttempt || Spoken.matchesBookContext(state, spokenBookUri) || (spokenWalkSteps > 0 && Spoken.sameChapterUri(spokenWalkExpected, spokenUri)) || pollAttempts >= 3)) {
                // The target is now confirmed. Never restart the collection or
                // chapter if playback changes while confirming the seek.
                spokenContextAttempt = false
                spokenWalkBook = false
                // Confirm actual restored position (not just the play ACK).
                var tolerance = spokenSeekIssued ? 3500 : 1500
                if (state.position && Math.abs(state.position.position_ms - spokenPosition) < tolerance) {
                    finishSpoken("")
                } else if (!spokenSeekIssued) {
                    spokenSeekIssued = true
                    runCtl(["seek", String(spokenPosition)], function(seekError) {
                        if (!spokenCallback || generation !== spokenGeneration) return
                        if (seekError) finishSpoken(qsTr("Item started, but Soloist could not restore the requested position."))
                        else spokenPoll.restart()
                    })
                } else if (++spokenSeekPolls < 8) {
                    spokenPoll.restart()
                } else {
                    finishSpoken(qsTr("Soloist did not confirm the requested listening position."))
                }
            } else if (++pollAttempts < 12) {
                spokenPoll.restart()
            } else if (spokenContextAttempt) {
                // If Spotify selected a different chapter, preserve the
                // requested chapter and resume point using the old fallback.
                startSpokenCommand(["play", spokenUri], generation, false)
            } else {
                finishSpoken(qsTr("Soloist did not confirm playback of this item. Check your account entitlement and try an ordinary podcast episode."))
            }
        })
    }


    // Resource belongs to Soloist's systemd MainPID, not Hutspot's process.
    property bool resourceInterrupted: false
    DBusInterface {
        id: serviceDetails
        bus: DBus.SessionBus
        service: "org.freedesktop.systemd1"
        iface: "org.freedesktop.systemd1.Service"
        path: unit.path
    }
    Timer {
        interval: 1500
        repeat: true
        running: true
        triggeredOnStart: true
        onTriggered: {
            var playing = root.serviceRunning && app.useSoloist && root.snapshot &&
                          root.snapshot.is_active &&
                          (root.snapshot.status === "playing" || root.snapshot.status === "buffering")
            if (!playing) root.resourceInterrupted = false
            var pid = playing && unit.path ? Number(serviceDetails.getProperty("MainPID")) : 0
            soloistAudioResource.setActive(!!playing && !root.resourceInterrupted, pid || 0)
        }
    }
    Connections {
        target: soloistAudioResource
        onInterrupted: {
            if (root.resourceInterrupted || !root.serviceRunning || !app.useSoloist ||
                    !root.snapshot || !root.snapshot.is_active ||
                    (root.snapshot.status !== "playing" && root.snapshot.status !== "buffering")) return
            root.resourceInterrupted = true
            if (app.controller.localSelected) app.listening.pauseRequested()
            root.control(["pause"], function(error) {
                if (error) root.lastError = qsTr("Audio focus was lost; Soloist could not be paused.")
            })
        }
    }

    DBusInterface {
        id: unit
        bus: DBus.SessionBus
        service: "org.freedesktop.systemd1"
        iface: "org.freedesktop.systemd1.Unit"
        path: ""
        signalsEnabled: true

        function updateState() {
            root.activeState = path !== "" ? getProperty("ActiveState") || "unknown" : "unknown"
            if (!root.serviceRunning) {
                root.snapshotReceivedAt = 0
                root.snapshot = null
                root.localControlReady = false
            }
        }

        onPropertiesChanged: updateState()
        onPathChanged: updateState()
    }

    DBusInterface {
        id: manager
        bus: DBus.SessionBus
        service: "org.freedesktop.systemd1"
        path: "/org/freedesktop/systemd1"
        iface: "org.freedesktop.systemd1.Manager"
        signalsEnabled: true

        Component.onCompleted: {
            call("Subscribe", undefined)
            root.refresh()
        }

        signal jobRemoved(int id, string path, string unit, string result)
        onJobRemoved: {
            if (unit === root.unitName) {
                if (result !== "done")
                    root.lastError = qsTr("Soloist service job failed. Check the service status privately.")
                root.refresh()
            }
        }
    }
}

