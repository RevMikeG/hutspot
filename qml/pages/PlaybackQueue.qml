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
    ListModel { id: pending }
    ListModel { id: receiver }

    function rebuild() {
        pending.clear()
        var items = app.listening.pendingQueue
        for (var i = 0; i < items.length; i++) pending.append({name:items[i].title, subtitle:items[i].subtitle || ""})
    }
    function refreshReceiver() {
        if (loading) return
        loading = true
        feedback = ""
        receiver.clear()
        if (app.controller.localSelected) {
            app.soloist.runCtl(["queue", "40", "--json"], function(error, output) {
                loading = false
                var data
                try { data = JSON.parse(output) } catch(e) {}
                if (error || !data || !Array.isArray(data.upcoming)) { feedback = qsTr("Could not read Soloist queue."); return }
                for (var i = 0; i < data.upcoming.length; i++) {
                    var row = data.upcoming[i]
                    if (row && row.item) receiver.append({name: Local.entityName(row.item) || row.item.uri, subtitle:row.source || ""})
                }
            })
        } else {
            Spotify.getPlaybackQueue(function(error, data) {
                loading = false
                if (error || !data || !Array.isArray(data.queue)) { feedback = qsTr("Could not read Spotify queue."); return }
                for (var i = 0; i < data.queue.length; i++) {
                    var row = data.queue[i]
                    if (row) receiver.append({name:row.name || row.uri, subtitle:(row.artists || []).map(function(a) { return a.name }).join(", ")})
                }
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
        } else if (status === PageStatus.Deactivating) app.dockedPanel.resetHidden()
    }
}
