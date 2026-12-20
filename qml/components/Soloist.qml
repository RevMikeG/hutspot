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
        serviceRunning ? qsTr("Soloist running. Pair using the official Spotify app, then reload Devices.") :
        activeState === "failed" ? qsTr("Soloist failed to start. Check service logs privately and verify the installed build and API key.") :
        qsTr("Soloist stopped.")

    // Build lifetime is based on Spotify's build timestamp, not install date.
    property string buildVersion: ""
    property int daysRemaining: -999
    property bool apiKeyConfigured: false
    property bool unitConfigured: false
    property bool backupAvailable: false
    property string maintenanceMessage: ""
    property string maintenanceAction: ""
    property string notifiedBuild: ""
    readonly property bool maintenanceBusy: maintenanceAction !== "" || maintenance.state !== Processes.NotRunning
    readonly property bool maintenanceChanging: maintenanceBusy && maintenanceAction !== "status"
    readonly property bool maintenanceAllowed: !maintenanceBusy && !busy && !serviceRunning &&
        (activeState === "inactive" || activeState === "failed" || !serviceAvailable)

    function checkBuild() {
        if (maintenanceBusy) return
        runMaintenance("status", "", false)
    }

    function runMaintenance(action, secret, localControl) {
        if (maintenanceBusy || (action !== "status" && !maintenanceAllowed)) return
        maintenanceAction = action
        maintenance.secret = secret || ""
        if (action !== "status") maintenanceMessage = qsTr("Working…")
        var args = ["/usr/share/hutspot/tools/maintain-soloist.sh", action]
        if (action === "install") args.push(localControl ? "--local-control" : "--no-local-control")
        maintenance.start("/bin/sh", args)
    }

    function readBuildStatus(output) {
        var lines = output.split(/\r?\n/)
        for (var i = 0; i < lines.length; i++) {
            var line = lines[i]
            if (line.indexOf("version=") === 0) buildVersion = line.slice(8)
            else if (line.indexOf("key=") === 0) apiKeyConfigured = line === "key=present"
            else if (line.indexOf("unit=") === 0) unitConfigured = line === "unit=present"
            else if (line.indexOf("backup=") === 0) backupAvailable = line === "backup=present"
        }
        var match = / build ([0-9]{9,12}) /.exec(buildVersion)
        daysRemaining = match ? Math.ceil((Number(match[1]) * 1000 + 90 * 86400000 - Date.now()) / 86400000) : -999
        if (app.useSoloist && match && daysRemaining <= 30 && notifiedBuild !== buildVersion) {
            notifiedBuild = buildVersion
            app.showErrorMessage(null, daysRemaining <= 0 ? qsTr("Soloist build expired. Update in Settings.") :
                qsTr("Soloist expires in %1 days. Update in Settings.").arg(daysRemaining))
        }
    }

    Process {
        id: maintenance
        property string secret: ""
        onStateChanged: {
            if (state === Processes.Running) {
                if (secret.length) write(secret + "\n")
                secret = ""
                closeWriteChannel()
            }
        }
        onErrorChanged: {
            if (error === Processes.FailedToStart) {
                secret = ""
                root.maintenanceAction = ""
                root.maintenanceMessage = qsTr("Could not start Soloist maintenance.")
            }
        }
        onFinished: {
            var action = root.maintenanceAction
            var output = readAllStandardOutput()
            var err = readAllStandardError()
            var ok = exitCode === 0 && exitStatus === Processes.NormalExit
            secret = ""
            root.maintenanceAction = ""
            if (action === "status") {
                if (ok) root.readBuildStatus(output)
                else root.maintenanceMessage = qsTr("Could not check installed Soloist build.")
            } else {
                // Script only emits fixed messages and public download diagnostics.
                root.maintenanceMessage = ok ? output.trim() : (err.trim() || qsTr("Soloist maintenance failed."))
                root.refresh()
                recheck.restart()
            }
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
    property var snapshot: null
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
        localControlReady = true
        snapshot = state
        return state
    }

    // Periodic state reads must not queue up in front of user commands.
    function refreshSnapshot(callback) {
        if (!serviceRunning || ctlBusy || spokenCallback) return false
        runCtl(["now", "--json"], function(error, output) {
            var state = error ? null : rememberState(output)
            if (!state) {
                localControlReady = false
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

    function finishSpoken(error) {
        spokenPoll.stop()
        var callback = spokenCallback
        spokenCallback = null
        if (callback) callback(error)
    }

    function playSpoken(uri, position, callback) {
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
        spokenUri = uri
        spokenPosition = Math.max(0, Math.floor(Number(position) || 0))
        pollAttempts = 0
        runCtl(["play", uri], function(error) {
            if (!spokenCallback) return
            if (error) finishSpoken(error)
            else spokenPoll.restart()
        })
    }

    Timer {
        id: spokenPoll
        interval: 650
        onTriggered: root.verifySpoken()
    }

    function verifySpoken() {
        if (!spokenCallback) return
        runCtl(["now", "--json"], function(error, output) {
            if (error) {
                finishSpoken(error)
                return
            }
            if (!spokenCallback) return
            var state = rememberState(output)
            if (Spoken.isSoloistPlaying(state, spokenUri)) {
                // Never seek until Soloist confirms the requested item is playing.
                // Skip seeking if playback is already at the requested position.
                if (state.position && Math.abs(state.position.position_ms - spokenPosition) < 1500) {
                    finishSpoken("")
                } else {
                    runCtl(["seek", String(spokenPosition)], function(seekError) {
                        finishSpoken(seekError ? qsTr("Item started, but Soloist could not restore the requested position.") : "")
                    })
                }
            } else if (++pollAttempts < 12) {
                spokenPoll.restart()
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
            root.resourceInterrupted = true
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

