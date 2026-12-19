/**
 * Optional Spotify Soloist service control for Hutspot.
 * License: MIT
 */
import QtQuick 2.0
import org.nemomobile.dbus 2.0

Item {
    id: root

    readonly property string unitName: "hutspot-soloist.service"
    property bool serviceAvailable: false
    property string activeState: "unknown"
    property string lastError: ""
    property bool commandPending: false
    readonly property bool serviceRunning: activeState === "active"
    readonly property bool busy: commandPending || activeState === "activating" ||
                                 activeState === "deactivating" || activeState === "reloading"
    readonly property string statusText: lastError !== "" ? lastError :
        !serviceAvailable ? qsTr("Soloist service not found. Follow the setup instructions.") :
        busy ? qsTr("Changing Soloist service state…") :
        serviceRunning ? qsTr("Soloist running. Pair using the official Spotify app, then reload Devices.") :
        activeState === "failed" ? qsTr("Soloist failed to start. Check service logs privately and verify the installed build and API key.") :
        qsTr("Soloist stopped.")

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

    DBusInterface {
        id: unit
        bus: DBus.SessionBus
        service: "org.freedesktop.systemd1"
        iface: "org.freedesktop.systemd1.Unit"
        path: ""
        signalsEnabled: true

        function updateState() {
            root.activeState = path !== "" ? getProperty("ActiveState") || "unknown" : "unknown"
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
