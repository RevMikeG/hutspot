/** Hutspot-managed and receiver queues. License: MIT */
import QtQuick 2.2
import Sailfish.Silica 1.0
import "../Spotify.js" as Spotify
import "../SoloistState.js" as Local

Page {
    id: page
    allowedOrientations: Orientation.All
    property bool loading: false
    property string feedback: ""
    property int receiverGeneration: 0
    property string displayedReceiver: ""
    readonly property string receiverTarget: app.controller.localSelected ? "local" :
        (app.controller.playbackState.device && app.controller.playbackState.device.is_active &&
        app.controller.playbackState.device.id && app.controller.playbackState.device.id !== "-1" &&
        (!app.deviceId.value || app.deviceId.value === "-1" ||
        app.deviceId.value === app.controller.playbackState.device.id) &&
        (!app.deviceName.value || app.deviceName.value === app.controller.playbackState.device.name) ?
        "remote:" + app.controller.playbackState.device.id : "")
    readonly property string receiverName: receiverTarget === "local" ? qsTr("Jolla (Soloist)") :
        receiverTarget ? app.controller.playbackState.device.name : qsTr("No active selected receiver")
    onReceiverTargetChanged: {
        ++receiverGeneration
        loading = false
        if (receiver) receiver.clear()
        displayedReceiver = ""
        if (status === PageStatus.Active || status === PageStatus.Activating) refreshReceiver()
    }
    Timer {
        interval: 15000
        repeat: true
        running: page.status === PageStatus.Active && Qt.application.active
        onTriggered: refreshReceiver()
    }
    ListModel { id: pending }
    ListModel { id: receiver }

    function rebuild() {
        pending.clear()
        var items = app.listening.pendingQueue
        for (var i = 0; i < items.length; i++) pending.append({name:items[i].title, subtitle:items[i].subtitle || ""})
    }
    function refreshReceiver() {
        if (loading) return
        var target = receiverTarget
        var generation = ++receiverGeneration
        if (target !== displayedReceiver) receiver.clear()
        displayedReceiver = target
        feedback = ""
        if (!target) { feedback = qsTr("Select and activate a listening device first."); return }
        if (target === "local" && !app.soloist.localControlConfigured) {
            feedback = qsTr("Enable Soloist local controls to view the receiver queue.")
            return
        }
        loading = true
        function finish(error, rows) {
            if (generation !== receiverGeneration || target !== receiverTarget) return
            loading = false
            if (error || !Array.isArray(rows)) {
                feedback = qsTr("Could not refresh the receiver queue. Previously loaded items may be out of date.")
                return
            }
            receiver.clear()
            for (var i = 0; i < rows.length; i++) receiver.append(rows[i])
        }
        if (target === "local") {
            app.soloist.runCtl(["queue", "40", "--json"], function(error, output) {
                var data
                try { data = JSON.parse(output) } catch(e) {}
                if (error || !data || !Array.isArray(data.upcoming)) { finish(true); return }
                finish(null, data.upcoming.filter(function(row) { return row && row.item }).map(function(row) {
                    return {name: Local.entityName(row.item) || row.item.uri || "", subtitle: row.source || ""}
                }))
            })
        } else {
            Spotify.getPlaybackQueue(function(error, data) {
                if (error || !data || !Array.isArray(data.queue)) { finish(true); return }
                finish(null, data.queue.filter(Boolean).map(function(row) {
                    return {name: row.name || row.uri || "", subtitle: (row.artists || []).map(function(a) { return a.name }).join(", ") || (row.show && row.show.name) || ""}
                }))
            })
        }
    }

    SilicaFlickable {
        id: view
        anchors.fill: parent
        contentHeight: column.height + Theme.paddingLarge
        PullDownMenu {
            MenuItem { text: qsTr("Main menu"); onClicked: app.openMainMenu() }
            MenuItem { text: qsTr("Reload receiver queue"); onClicked: refreshReceiver() }
            MenuItem {
                text: qsTr("Clear Hutspot Solo queue")
                enabled: pending.count > 0 && !app.listening.transitioning
                onClicked: app.listening.clearQueue()
            }
        }
        Column {
            id: column
            width: parent.width
            PageHeader { title: qsTr("Playback queue") }
            SectionHeader { text: qsTr("Hutspot Solo queue") }
            Label {
                x: Theme.horizontalPageMargin; width: parent.width - 2*x
                wrapMode: Text.WordWrap; color: Theme.secondaryColor
                text: qsTr("Saved for your Spotify account across app restarts. Items play in order on Jolla while Hutspot Solo is running. Long-press to move or remove an item.")
            }
            Button {
                anchors.horizontalCenter: parent.horizontalCenter
                text: qsTr("Play next now")
                enabled: pending.count > 0 && app.useSoloist && app.soloist.serviceRunning && !app.listening.transitioning
                onClicked: app.listening.advanceQueue()
            }
            Label {
                visible: pending.count === 0
                x: Theme.horizontalPageMargin; width: parent.width - 2*x
                text: qsTr("No items queued in Hutspot Solo.")
                color: Theme.secondaryColor
            }
            Repeater {
                model: pending
                delegate: ListItem {
                    width: column.width
                    contentHeight: Theme.itemSizeMedium
                    Column {
                        x: Theme.horizontalPageMargin
                        width: parent.width - 2*x
                        anchors.verticalCenter: parent.verticalCenter
                        Label { width: parent.width; text: name; truncationMode: TruncationMode.Fade; textFormat: Text.PlainText }
                        Label { width: parent.width; visible: subtitle !== ""; text: subtitle; font.pixelSize: Theme.fontSizeSmall; color: Theme.secondaryColor; truncationMode: TruncationMode.Fade; textFormat: Text.PlainText }
                    }
                    menu: ContextMenu {
                        MenuItem {
                            text: qsTr("Move to front")
                            enabled: index > 0 && !app.listening.transitioning
                            onClicked: app.listening.moveQueue(index, 0)
                        }
                        MenuItem {
                            text: qsTr("Move up")
                            enabled: index > 0 && !app.listening.transitioning
                            onClicked: app.listening.moveQueue(index, index - 1)
                        }
                        MenuItem {
                            text: qsTr("Move down")
                            enabled: index + 1 < pending.count && !app.listening.transitioning
                            onClicked: app.listening.moveQueue(index, index + 1)
                        }
                        MenuItem {
                            text: qsTr("Remove")
                            enabled: !app.listening.transitioning
                            onClicked: app.listening.removeQueue(index)
                        }
                    }
                }
            }
            SectionHeader { text: qsTr("Spotify receiver queue") }
            DetailItem { label: qsTr("Receiver"); value: receiverName }
            DetailItem {
                visible: !!receiverTarget && !!app.controller.currentItem && !!app.controller.currentItem.name
                label: qsTr("Current item")
                value: visible ? app.controller.currentItem.name : ""
            }
            Label {
                x: Theme.horizontalPageMargin; width: parent.width - 2*x
                wrapMode: Text.WordWrap; color: Theme.secondaryColor
                text: qsTr("Upcoming items reported by Spotify. This queue is read-only in Hutspot Solo.")
            }
            BusyIndicator { anchors.horizontalCenter: parent.horizontalCenter; running: loading; visible: running; size: BusyIndicatorSize.Medium }
            Label {
                x: Theme.horizontalPageMargin; width: parent.width - 2*x; wrapMode: Text.WordWrap
                visible: !loading && (feedback !== "" || receiver.count === 0)
                text: feedback || qsTr("No upcoming items reported.")
            }
            Repeater {
                model: receiver
                delegate: BackgroundItem {
                    width: column.width
                    height: Theme.itemSizeMedium
                    Column {
                        x: Theme.horizontalPageMargin
                        width: parent.width - 2*x
                        anchors.verticalCenter: parent.verticalCenter
                        Label { width: parent.width; text: name; truncationMode: TruncationMode.Fade; textFormat: Text.PlainText }
                        Label { width: parent.width; visible: subtitle !== ""; text: subtitle; font.pixelSize: Theme.fontSizeSmall; color: Theme.secondaryColor; truncationMode: TruncationMode.Fade; textFormat: Text.PlainText }
                    }
                }
            }
        }
        VerticalScrollDecorator {}
    }
    Connections { target: app.listening; onPendingQueueChanged: rebuild() }
    onStatusChanged: {
        if (status === PageStatus.Activating) {
            app.dockedPanel.setHidden()
            rebuild()
            refreshReceiver()
        } else if (status === PageStatus.Deactivating) {
            ++receiverGeneration
            loading = false
            app.dockedPanel.resetHidden()
        }
    }
}
