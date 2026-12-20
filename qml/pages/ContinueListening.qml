/** Recent spoken audio. License: MIT */
import QtQuick 2.2
import Sailfish.Silica 1.0
import "../components"
import "../SpokenAudio.js" as Spoken
import "../Util.js" as Util

PlayerDockPage {
    id: page
    allowedOrientations: Orientation.All
    property bool playing: false
    property string feedback: ""
    property int refreshGeneration: 0
    property bool refreshing: false
    ListModel { id: history }

    function bookFor(entry) {
        return {kind:"audiobook", itemId:entry.parentId, title:entry.parentTitle || entry.subtitle,
            subtitle:"", description:"", imageUrl:entry.parentImage || entry.imageUrl,
            uri:"spotify:audiobook:" + entry.parentId, externalUrl:"https://open.spotify.com/audiobook/" + entry.parentId,
            duration:0, resume:0, completed:false, playable:true}
    }
    function detail(entry, position, completed, source) {
        var book = entry.parentKind === "audiobook"
        var prefix = book ? (entry.chapterNumber > 0 ? qsTr("Chapter %1").arg(entry.chapterNumber) : entry.title) + " · " :
            entry.subtitle ? entry.subtitle + " · " : ""
        return prefix + (completed ? qsTr("Continue book") :
            qsTr("Resume at %1").arg(Spoken.durationText(position))) + " · " + source
    }
    function reload() {
        var generation = ++refreshGeneration
        var account = app.listening.account
        history.clear()
        var entries = app.listening.recentEntries()
        for (var i = 0; i < entries.length; i++) {
            var r = entries[i]
            var e = r.entry
            history.append({payload:JSON.stringify(e), itemUri:e.uri,
                titleText: e.parentKind === "audiobook" ? (e.parentTitle || e.subtitle || e.title) : e.title,
                detailText: detail(e, r.position, r.completed, qsTr("On this Jolla")),
                art: e.parentImage || e.imageUrl || ""})
        }
        // Refresh a bounded set of recent known items serially, avoiding a burst
        // of Spotify API requests. Playback re-checks Spotify immediately again.
        refreshing = app.hasValidToken && entries.length > 0
        function refreshAt(index) {
            if (generation !== refreshGeneration || account !== app.listening.account) return
            if (!refreshing || index >= Math.min(entries.length, 12)) { refreshing = false; return }
            var entry = entries[index].entry
            app.listening.freshResume(entry, function(fresh) {
                if (generation !== refreshGeneration || account !== app.listening.account) return
                if (fresh && fresh.resumeKnown) {
                    for (var j = 0; j < history.count; j++) {
                        if (history.get(j).itemUri !== entry.uri) continue
                        if (fresh.completed && fresh.parentKind !== "audiobook") history.remove(j)
                        else {
                            history.setProperty(j, "payload", JSON.stringify(fresh))
                            history.setProperty(j, "detailText", detail(fresh, fresh.resume, fresh.completed, qsTr("Spotify")))
                        }
                        break
                    }
                }
                refreshAt(index + 1)
            })
        }
        if (refreshing) refreshAt(0)
    }
    function resume(entry) {
        if (playing) return
        if (!app.useSoloist) {
            app.pushPage(Util.HutspotPage.SpokenAudio, {entry:entry.parentKind === "audiobook" ? bookFor(entry) : entry})
            return
        }
        playing = true
        feedback = ""
        function done(error) {
            playing = false
            feedback = error || qsTr("Playing on Jolla")
        }
        if (entry.parentKind === "audiobook") app.listening.playBook(bookFor(entry), done)
        else app.listening.playSpoken(entry, true, done)
    }

    SilicaListView {
        id: view
        width: parent.width
        height: parent.height - dockSpace
        clip: dockExpanded
        model: history
        PullDownMenu {
            MenuItem { text: qsTr("Main menu"); onClicked: app.openMainMenu() }
            MenuItem { text: qsTr("Reload"); onClicked: reload() }
        }
        header: Column {
            width: parent.width
            PageHeader { title: qsTr("Continue listening") }
            Label {
                x: Theme.horizontalPageMargin; width: parent.width - 2*x
                wrapMode: Text.WordWrap; font.pixelSize: Theme.fontSizeSmall
                color: Theme.secondaryColor
                text: qsTr("Recently listened to on Jolla; Spotify resume information is checked when available.")
            }
            Label {
                x: Theme.horizontalPageMargin
                width: parent.width - 2*x
                wrapMode: Text.WordWrap
                visible: feedback !== ""
                text: feedback
            }
            BusyIndicator {
                anchors.horizontalCenter: parent.horizontalCenter
                running: playing || refreshing
                visible: running
                size: BusyIndicatorSize.Medium
            }
        }
        delegate: ListItem {
            width: view.width
            contentHeight: Theme.itemSizeLarge
            Image {
                id: coverArt
                x: Theme.horizontalPageMargin
                anchors.verticalCenter: parent.verticalCenter
                width: Theme.itemSizeMedium
                height: width
                source: art
                fillMode: Image.PreserveAspectFit
                asynchronous: true
            }
            Column {
                anchors.left: coverArt.right
                anchors.leftMargin: Theme.paddingMedium
                anchors.right: parent.right
                anchors.rightMargin: Theme.horizontalPageMargin
                anchors.verticalCenter: parent.verticalCenter
                Label { width: parent.width; text: titleText; truncationMode: TruncationMode.Fade; textFormat: Text.PlainText }
                Label { width: parent.width; text: detailText; color: Theme.secondaryColor; font.pixelSize: Theme.fontSizeSmall; truncationMode: TruncationMode.Fade; textFormat: Text.PlainText }
            }
            menu: ContextMenu {
                MenuItem {
                    text: qsTr("View details")
                    onClicked: {
                        var e = JSON.parse(payload)
                        app.pushPage(Util.HutspotPage.SpokenAudio, {entry:e.parentKind === "audiobook" ? bookFor(e) : e})
                    }
                }
            }
            onClicked: resume(JSON.parse(payload))
        }
        ViewPlaceholder { enabled: history.count === 0; text: qsTr("Your unfinished audiobooks and podcasts will appear here.") }
        VerticalScrollDecorator {}
    }
    onStatusChanged: {
        if (status === PageStatus.Activating) {
            reload()
            app.dockedPanel.registerListView(view)
        } else if (status === PageStatus.Deactivating) { ++refreshGeneration; refreshing = false; app.dockedPanel.unregisterListView(view) }
    }
    Connections { target: app.listening; onAccountChanged: reload() }
}
