/** Recent spoken audio. License: MIT */
import QtQuick 2.2
import Sailfish.Silica 1.0
import "../components"
import "../SpokenAudio.js" as Spoken
import "../Spotify.js" as Spotify
import "../ListeningState.js" as Listen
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
            playbackUri:entry.parentPlaybackUri || "", uri:"spotify:audiobook:" + entry.parentId, externalUrl:"https://open.spotify.com/audiobook/" + entry.parentId,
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
    function discoverSpotify() {
        if (refreshing || playing || !app.hasValidToken) return
        var generation = ++refreshGeneration
        var account = app.listening.account
        var found = 0, partial = false
        refreshing = true
        feedback = ""
        function current() { return generation === refreshGeneration && account === app.listening.account }
        function done() {
            if (!current()) return
            refreshing = false
            feedback = found ? qsTr("%1 Spotify listening positions found.").arg(found) : qsTr("No additional Spotify listening positions found.")
            if (partial) feedback += " " + qsTr("Some library results could not be checked.")
        }
        function failed(error) {
            if (!error) return false
            partial = true
            if (error.status === 401 || error.status === 429) { done(); return true }
            return false
        }
        function add(e) {
            if (!e || !e.resumeKnown || e.completed || !e.playable) return
            if (e.parentKind !== "audiobook" && !e.resume) return
            var index = -1
            for (var i=0; i<history.count; ++i) {
                var old = JSON.parse(history.get(i).payload)
                if (old.uri === e.uri || (e.parentKind === "audiobook" && old.parentKind === "audiobook" && old.parentId === e.parentId)) {
                    index=i; break
                }
            }
            var row = {payload: JSON.stringify(e), itemUri:e.uri,
                titleText:e.parentKind === "audiobook" ? (e.parentTitle || e.title) : e.title,
                detailText:detail(e, e.resume, e.parentKind === "audiobook" && !e.resume, qsTr("Spotify")),
                art:e.parentImage || e.imageUrl || ""}
            if (index < 0) history.append(row)
            else history.set(index,row)
            found++
        }
        function scanBooks(books,index) {
            if (!current()) return
            if (index >= books.length) { scanShows(); return }
            var book = books[index], entries = []
            function pageAt(offset, pages) {
                Spotify.getSpokenChildren("audiobook",book.itemId,{limit:50,offset:offset},function(error,data) {
                    if (!current() || failed(error)) return
                    if (!error && data && Array.isArray(data.items)) {
                        for (var i=0; i<data.items.length; ++i) {
                            var e = Spoken.forCategory(data.items[i],"chapter",account)
                            if (e) entries.push(Listen.withParent(e,book,offset+i))
                        }
                        if (data.next && data.items.length && pages < 3) { pageAt(offset+data.items.length,pages+1); return }
                        if (data.next) partial = true
                        add(Listen.cloudBookEntry(entries))
                    } else partial = true
                    scanBooks(books,index+1)
                })
            }
            pageAt(0,1)
        }
        function scanShows() {
            Spotify.getSavedSpoken("show",{limit:5,offset:0},function(error,data) {
                if (!current() || failed(error)) return
                var shows = !error && data && Array.isArray(data.items) ? data.items.map(function(raw) {
                    return Spoken.forCategory(raw,"show",account)
                }).filter(Boolean) : []
                if (error || !data) partial = true
                function nextAt(index) {
                    if (!current()) return
                    if (index >= shows.length) { done(); return }
                    var show = shows[index]
                    Spotify.getSpokenChildren("show",show.itemId,{limit:10,offset:0},function(err,items) {
                        if (!current() || failed(err)) return
                        if (!err && items && Array.isArray(items.items)) {
                            for (var i=0;i<items.items.length;++i) {
                                var e=Spoken.forCategory(items.items[i],"episode",account)
                                if (e) add(Listen.withParent(e,show,i))
                            }
                        } else partial = true
                        nextAt(index+1)
                    })
                }
                nextAt(0)
            })
        }
        Spotify.getSavedSpoken("episode",{limit:20,offset:0},function(error,data) {
            if (!current() || failed(error)) return
            if (!error && data && Array.isArray(data.items)) {
                for (var i=0;i<data.items.length;++i) add(Spoken.forCategory(data.items[i],"episode",account))
            } else partial = true
            Spotify.getSavedSpoken("audiobook",{limit:5,offset:0},function(err,books) {
                if (!current() || failed(err)) return
                var rows = !err && books && Array.isArray(books.items) ? books.items.map(function(raw) {
                    return Spoken.forCategory(raw,"audiobook",account)
                }).filter(Boolean) : []
                if (err || !books) partial = true
                scanBooks(rows,0)
            })
        })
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
                text: qsTr("Recently listened to on Jolla; Spotify resume information is checked when available. You can also check a limited selection of saved audiobooks and podcasts for listening positions from other devices.")
            }
            Label {
                x: Theme.horizontalPageMargin
                width: parent.width - 2*x
                wrapMode: Text.WordWrap
                visible: feedback !== ""
                text: feedback
            }
            Button {
                anchors.horizontalCenter: parent.horizontalCenter
                text: qsTr("Check Spotify library progress")
                enabled: app.hasValidToken && !refreshing && !playing
                onClicked: discoverSpotify()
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
