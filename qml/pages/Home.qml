/** Personal listening home. License: MIT */
import QtQuick 2.2
import Sailfish.Silica 1.0
import "../components"
import "../Spotify.js" as Spotify
import "../LibraryState.js" as Library
import "../SpokenAudio.js" as Spoken
import "../Util.js" as Util

PlayerDockPage {
    id: page
    objectName: "HomePage"
    allowedOrientations: Orientation.All
    property int generation: 0
    property bool ready: false
    property bool loading: false
    property bool dirty: true
    property var sections: []
    property var spokenRows: []
    property string account: ""
    property double lastLoad: 0

    function newSections() {
        return [
            {key:"recent", title:qsTr("Recently played music"), category:2, rows:[], error:"", loading:false},
            {key:"tracks", title:qsTr("Liked songs"), category:3, rows:[], error:"", loading:false},
            {key:"playlists", title:qsTr("My playlists"), category:1, rows:[], error:"", loading:false}
        ]
    }
    function updateSpoken() {
        var result = []
        if (app.id && app.listening.account === app.id) {
            var entries = app.listening.recentEntries()
            for (var i=0; i<Math.min(3,entries.length); ++i) {
                var r = entries[i], e = r.entry
                result.push({entry:e, name:e.parentKind === "audiobook" ? (e.parentTitle || e.title) : e.title,
                    subtitle:(e.parentKind === "audiobook" ? e.title + " · " : "") +
                        (r.completed ? qsTr("Continue book") : qsTr("Resume at %1").arg(Spoken.durationText(r.position))),
                    artwork:e.parentImage || e.imageUrl || ""})
            }
        }
        spokenRows = result
    }
    function replaceSection(index, rows, error, busy) {
        var next = sections.slice()
        var previous = next[index]
        next[index] = {key:previous.key,title:previous.title,category:previous.category,rows:rows,error:error,loading:busy}
        sections = next
    }
    function current(g, requestedAccount) {
        return generation === g && requestedAccount === account && requestedAccount === app.id && app.hasValidToken
    }
    function reload(force) {
        var g = ++generation
        account = app.id || ""
        sections = newSections()
        updateSpoken()
        dirty = false
        loading = false
        if (!app.hasValidToken || !account) return
        Library.resetAccount(account)
        if (force) for (var i=0; i<sections.length; ++i) Library.invalidate(sections[i].key)
        loading = true
        lastLoad = Date.now()
        loadSection(0,g,account)
    }
    function loadSection(index,g,requestedAccount) {
        if (!current(g,requestedAccount)) return
        if (index >= sections.length) { loading=false; return }
        var key = sections[index].key
        var cached = Library.cached(requestedAccount,key,Date.now())
        if (cached) {
            replaceSection(index,Library.previewRows(cached.rows,4),"",false)
            loadSection(index+1,g,requestedAccount)
            return
        }
        replaceSection(index,[],"",true)
        var opts = {limit:10}
        if (key !== "recent") opts.offset=0
        function received(error,data) {
            if (!current(g,requestedAccount)) return
            if (error || !data || !Array.isArray(data.items)) {
                replaceSection(index,[],Spotify.discoveryError(error,qsTr("Couldn't load this section. Pull down to retry.")),false)
                // Preserve independent sections. Do not issue further requests
                // when Spotify reports an authentication or rate-limit failure.
                if (error && (error.status === 401 || error.status === 429 || error.status === 0)) {
                    for (var j=index+1;j<sections.length;++j)
                        replaceSection(j,[],Spotify.discoveryError(error,qsTr("Pull down to retry.")),false)
                    loading=false
                } else loadSection(index+1,g,requestedAccount)
                return
            }
            var rows = []
            for (var i=0;i<data.items.length;++i) {
                var row=Library.musicRow(key,data.items[i])
                if (row) rows.push(row)
            }
            rows = Library.mergeRows([],rows)
            var cursor=Library.nextPage(key,data,{offset:0,cursor:"",more:true})
            Library.remember(requestedAccount,key,{rows:rows,pagination:cursor},Date.now())
            replaceSection(index,Library.previewRows(rows,4),"",false)
            loadSection(index+1,g,requestedAccount)
        }
        if (key === "recent") Spotify.getMyRecentlyPlayedTracks(opts,received)
        else if (key === "tracks") Spotify.getMySavedTracks(opts,received)
        else Spotify.getUserPlaylists(opts,received)
    }
    function openRow(row, sectionKey) {
        if (!app.hasValidToken) return
        if (row.kind === "playlist") app.pushPage(Util.HutspotPage.Playlist,{playlist:row.entry})
        else if (row.kind === "track" && row.entry.uri && Util.isTrackPlayable(row.entry)) {
            if (sectionKey === "tracks") app.controller.playLikedSongs(row.entry.uri,false)
            else app.controller.playTrack(row.entry)
        }
    }
    function openLibrary(category) {
        pageStack.push(Qt.resolvedUrl("MyStuff.qml"),{categoryIndex:category})
    }
    function markDirty() {
        dirty=true
        if (ready && status === PageStatus.Active) reload(false)
        else ++generation
    }

    SilicaFlickable {
        id: view
        width: parent.width
        height: parent.height - dockSpace
        contentHeight: content.height + Theme.paddingLarge
        clip: dockExpanded
        // The legacy auto-hiding dock also calls this ListView-style helper.
        function positionViewAtEnd() { contentY = originY + Math.max(0,contentHeight-height) }
        PullDownMenu {
            MenuItem { text: qsTr("Main menu"); onClicked: app.openMainMenu() }
            MenuItem { text: qsTr("Reload"); onClicked: page.reload(true) }
        }
        Column {
            id: content
            width: parent.width
            spacing: Theme.paddingMedium
            PageHeader { title: qsTr("Home"); MenuButton {} }
            Row {
                width: parent.width
                spacing: Theme.paddingSmall
                Button {
                    width: (parent.width-parent.spacing)/2
                    text: qsTr("Search")
                    onClicked: app.showPage("SearchPage")
                }
                Button {
                    width: (parent.width-parent.spacing)/2
                    text: qsTr("Your Library")
                    onClicked: app.showPage("MyStuffPage")
                }
            }
            Label {
                x: Theme.horizontalPageMargin; width: parent.width-2*x
                text: qsTr("Sign in to Spotify to see your listening home.")
                visible: !app.hasValidToken || !app.id
                wrapMode: Text.WordWrap; color: Theme.secondaryColor
            }
            SectionHeader { text: qsTr("Continue listening") }
            Repeater {
                model: page.spokenRows
                delegate: HomeRow {
                    width: content.width; rowData: modelData
                    onClicked: app.pushPage(Util.HutspotPage.SpokenAudio,{entry:rowData.entry})
                }
            }
            Label {
                x: Theme.horizontalPageMargin; width: parent.width-2*x
                visible: spokenRows.length === 0
                text: qsTr("Unfinished audiobooks and podcasts will appear here after listening on this phone.")
                wrapMode: Text.WordWrap; color: Theme.secondaryColor
            }
            Button {
                anchors.horizontalCenter: parent.horizontalCenter
                text: qsTr("Continue listening")
                onClicked: app.doSelectedMenuItem(Util.HutspotMenuItem.ShowContinueListeningPage)
            }
            Repeater {
                model: page.sections
                delegate: Column {
                    width: content.width
                    property var sectionData: modelData
                    SectionHeader { text: sectionData.title }
                    BusyIndicator { anchors.horizontalCenter: parent.horizontalCenter; running: sectionData.loading; visible: running; size: BusyIndicatorSize.Small }
                    Label {
                        x: Theme.horizontalPageMargin; width: parent.width-2*x
                        visible: app.hasValidToken && !!app.id && !sectionData.loading && sectionData.rows.length === 0
                        wrapMode: Text.WordWrap; color: sectionData.error ? Theme.highlightColor : Theme.secondaryColor
                        text: sectionData.error || qsTr("No items found.")
                    }
                    Repeater {
                        model: sectionData.rows
                        delegate: HomeRow {
                            width: content.width; rowData: modelData
                            onClicked: page.openRow(rowData,sectionData.key)
                        }
                    }
                    Row {
                        width: parent.width - 2*Theme.horizontalPageMargin
                        x: Theme.horizontalPageMargin
                        spacing: Theme.paddingSmall
                        visible: sectionData.key === "tracks"
                        Button {
                            width: (parent.width-parent.spacing)/2
                            text: qsTr("Play all")
                            enabled: app.hasValidToken && !!app.id && !app.controller.likedLoading
                            onClicked: app.controller.playLikedSongs("",false)
                        }
                        Button {
                            width: (parent.width-parent.spacing)/2
                            text: qsTr("Shuffle play")
                            enabled: app.hasValidToken && !!app.id && !app.controller.likedLoading
                            onClicked: app.controller.playLikedSongs("",true)
                        }
                    }
                    BusyIndicator {
                        anchors.horizontalCenter: parent.horizontalCenter
                        size: BusyIndicatorSize.Small
                        running: sectionData.key === "tracks" && app.controller.likedLoading
                        visible: running
                    }
                    Button {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: qsTr("View all")
                        onClicked: page.openLibrary(sectionData.category)
                    }
                }
            }
            SectionHeader { text: qsTr("Discover") }
            Button {
                anchors.horizontalCenter: parent.horizontalCenter
                text: qsTr("New & Featured")
                onClicked: app.showPage("NewReleasePage")
            }
            Button {
                anchors.horizontalCenter: parent.horizontalCenter
                text: qsTr("Audiobooks & Podcasts")
                onClicked: app.showPage("SpokenAudioPage")
            }
        }
        VerticalScrollDecorator {}
    }
    Connections {
        target: app
        onIdChanged: if (ready) reload(false)
        onHasValidTokenChanged: if (ready) reload(false)
        onFavoriteEvent: { Library.invalidate(); markDirty() }
        onPlaylistEvent: { Library.invalidate("playlists"); markDirty() }
    }
    Connections {
        target: app.listening
        onRecordsChanged: if (ready && status === PageStatus.Active) updateSpoken()
    }
    Component.onCompleted: { ready=true; reload(false) }
    onStatusChanged: {
        if (status === PageStatus.Activating) {
            app.dockedPanel.registerListView(view)
            updateSpoken()
            if (ready && (dirty || (app.hasValidToken && Date.now()-lastLoad >= Library.ttl))) reload(false)
        } else if (status === PageStatus.Deactivating) app.dockedPanel.unregisterListView(view)
    }
}
