/** Your Library, based on the original Hutspot music library (MIT). */
import QtQuick 2.2
import Sailfish.Silica 1.0
import "../components"
import "../Spotify.js" as Spotify
import "../Util.js" as Util
import "../SpokenAudio.js" as Spoken
import "../ListeningState.js" as Listen
import "../LibraryState.js" as Library

PlayerDockPage {
    id: page
    objectName: "MyStuffPage"
    allowedOrientations: Orientation.All

    // Preserve the existing category preference indices for upgraded installs.
    property int categoryIndex: Math.max(0, Math.min(8, app.current_item_classes.myStuff))
    readonly property var categories: ["albums","playlists","recent","tracks","artists","audiobook","show","episodes","savedEpisodes"]
    readonly property string category: categories[categoryIndex]
    property int sortOrder: 0
    property string filterText: ""
    property var rows: []
    property var pagination: ({offset:0, cursor:"", more:true})
    property bool loading: false
    property bool ready: false
    property bool dirty: false
    property int generation: 0
    property int failedShows: 0
    property string feedback: ""
    property string loadAccount: ""
    property int currentIndex: -1
    ListModel { id: results }

    function errorText(error) {
        return Spotify.discoveryError(error,qsTr("Couldn't load this library section. Pull down to reload."))
    }
    function rebuild() {
        var visibleRows = Library.displayRows(rows, filterText, sortOrder, category === "episodes")
        results.clear()
        for (var i = 0; i < visibleRows.length; ++i) {
            var r = visibleRows[i]
            results.append({payload: JSON.stringify(r), heading:r.name || qsTr("Untitled"),
                subheading:r.subtitle + ((category === "episodes" || category === "recent") && r.date ?
                    (r.subtitle ? " · " : "") + r.date.slice(0,10) : ""),
                artwork:r.artwork || "image://theme/icon-l-music", rowKind:r.kind})
        }
    }
    function reload(force) {
        ++generation
        loading = false
        dirty = false
        loadAccount = app.id || ""
        Library.resetAccount(loadAccount)
        rows = []
        pagination = {offset:0,cursor:"",more:true}
        failedShows = 0
        feedback = ""
        rebuild()
        if (!app.hasValidToken || !loadAccount) {
            feedback = qsTr("Sign in to Spotify from Settings.")
            return
        }
        if (force) Library.invalidate(category)
        var cache = force ? null : Library.cached(loadAccount, category, Date.now())
        if (cache) {
            rows = cache.rows
            pagination = cache.pagination
            rebuild()
        } else append()
    }
    function activeRequest(g, account) {
        return g === generation && account === app.id && app.hasValidToken
    }
    function finish(data, incoming, g, account) {
        if (!activeRequest(g, account)) return
        pagination = Library.nextPage(category, data, pagination)
        rows = Library.mergeRows(rows, incoming)
        loading = false
        if (failedShows) feedback = qsTr("Some followed shows could not be checked (%1). Reload to retry.").arg(failedShows)
        else {
            feedback = ""
            Library.remember(account, category, {rows:rows,pagination:pagination}, Date.now())
        }
        rebuild()
        // Explicit Load more remains available even after an empty page of restricted entries.
    }
    function append() {
        if (loading || !pagination.more || !app.hasValidToken || !app.id) return
        loading = true
        feedback = ""
        var g = generation, account = app.id, section = category
        var options = {limit:50, offset:pagination.offset}
        function received(error, data) {
            if (!activeRequest(g, account)) return
            if (section === "artists") data = data && data.artists
            if (error || !data || !Array.isArray(data.items)) {
                loading = false
                feedback = errorText(error)
                return
            }
            var incoming = []
            for (var i = 0; i < data.items.length; ++i) {
                var raw = data.items[i], row
                if (section === "audiobook" || section === "show" || section === "savedEpisodes") {
                    var spoken = Spoken.forCategory(raw, section === "savedEpisodes" ? "episode" : section, account)
                    row = Library.spokenRow(spoken, raw && raw.added_at)
                } else row = Library.musicRow(section, raw)
                if (row) incoming.push(row)
            }
            finish(data, incoming, g, account)
        }
        // Establish verified book identities before fetching any saved shows
        // or their episodes, whether or not the audiobook page was visited.
        if (pagination.offset === 0 && (section === "show" || section === "episodes" || section === "savedEpisodes")) {
            Spoken.indexSavedBooks(account, function(opts, callback) {
                Spotify.getSavedSpoken("audiobook", opts, callback)
            }, function() {
                return activeRequest(g, account)
            }, function(error) {
                if (!activeRequest(g, account)) return
                if (error && (error.status === 401 || error.status === 429)) {
                    loading = false
                    feedback = errorText(error)
                    return
                }
                requestSection()
            })
        } else requestSection()
        function requestSection() {
            if (!activeRequest(g, account)) return
            if (section === "albums") Spotify.getMySavedAlbums(options, received)
            else if (section === "tracks") Spotify.getMySavedTracks(options, received)
            else if (section === "playlists") Spotify.getUserPlaylists(options, received)
            else if (section === "artists") {
                var artistOptions = {limit:50}
                if (pagination.cursor) artistOptions.after = pagination.cursor
                Spotify.getFollowedArtists(artistOptions, received)
            } else if (section === "recent") {
                var recentOptions = {limit:50}
                if (pagination.cursor) recentOptions.before = pagination.cursor
                Spotify.getMyRecentlyPlayedTracks(recentOptions, received)
            } else if (section === "episodes") loadEpisodes(g, account)
            else Spotify.getSavedSpoken(section === "savedEpisodes" ? "episode" : section, options, received)
        }
    }

    // Fetch five followed shows per explicit page, then at most ten episodes
    // per show sequentially. Never fan out requests across all followed shows.
    function loadEpisodes(g, account) {
        Spotify.getSavedSpoken("show", {limit:5, offset:pagination.offset}, function(error, data) {
            if (!activeRequest(g, account)) return
            if (error || !data || !Array.isArray(data.items)) { loading=false; feedback=errorText(error); return }
            var incoming = []
            function check(i) {
                if (!activeRequest(g, account)) return
                if (i >= data.items.length) { finish(data,incoming,g,account); return }
                var show = Spoken.forCategory(data.items[i], "show", account)
                if (!show) { check(i+1); return }
                Spotify.getSpokenChildren("show", show.itemId, {limit:10,offset:0}, function(err, episodes) {
                    if (!activeRequest(g, account)) return
                    if (err && (err.status === 429 || err.status === 401)) {
                        rows = Library.mergeRows(rows,incoming)
                        rebuild()
                        loading=false
                        feedback=errorText(err)
                        // Preserve the show-page offset for a retry.
                        return
                    }
                    if (err || !episodes || !Array.isArray(episodes.items)) ++failedShows
                    else for (var j = 0; j < episodes.items.length; ++j) {
                        var raw = episodes.items[j]
                        if (!Library.recentEpisode(raw,Date.now())) continue
                        var item = Spoken.forCategory(raw,"episode",account)
                        if (item) incoming.push(Library.spokenRow(Listen.withParent(item,show,j),raw.release_date))
                    }
                    check(i+1)
                })
            }
            check(0)
        })
    }

    function openRow(r) {
        if (r.kind === "album") app.pushPage(Util.HutspotPage.Album,{album:r.entry})
        else if (r.kind === "playlist") app.pushPage(Util.HutspotPage.Playlist,{playlist:r.entry})
        else if (r.kind === "artist") app.pushPage(Util.HutspotPage.Artist,{currentArtist:r.entry})
        else if (r.kind === "track") {
            if (r.entry.uri && Util.isTrackPlayable(r.entry)) {
                if (category === "tracks") app.controller.playLikedSongs(r.entry.uri,false)
                else app.controller.playTrack(r.entry)
            }
        } else app.pushPage(Util.HutspotPage.SpokenAudio,{entry:r.entry})
    }
    function removeRow(r) {
        function done(error) { if (error) feedback=errorText(error) }
        if (r.kind === "album") app.unSaveAlbum(r.entry,done)
        else if (r.kind === "artist") app.unfollowArtist(r.entry,done)
        else if (r.kind === "playlist") app.unfollowPlaylist(r.entry,done)
        else if (r.kind === "track") app.unSaveTrack(r.entry,done)
        else {
            app.showConfirmDialog(qsTr("Remove this item from your Spotify library?"), function() {
                Spotify.setSpokenSaved(r.entry.uri,false,function(error) {
                    if (error) done(error)
                    else app.libraryChanged()
                })
            })
        }
    }
    function changed() {
        Library.invalidate()
        if (!ready) return
        if (status === PageStatus.Active) reload(true)
        else dirty = true
    }

    SilicaListView {
        id: view
        width: parent.width
        height: parent.height - dockSpace
        clip: dockExpanded
        model: results
        PullDownMenu {
            MenuItem { text: qsTr("Main menu"); onClicked: app.openMainMenu() }
            MenuItem { text: qsTr("Create playlist"); enabled: app.hasValidToken; onClicked: app.createPlaylist(function(error,data){}) }
            MenuItem { text: qsTr("Continue listening"); onClicked: app.doSelectedMenuItem(Util.HutspotMenuItem.ShowContinueListeningPage) }
            MenuItem { text: qsTr("Reload"); onClicked: reload(true) }
        }
        header: Column {
            width: parent.width
            PageHeader { width: parent.width; title: qsTr("Your Library"); MenuButton {} }
            ComboBox {
                label: qsTr("Show")
                width: parent.width
                currentIndex: page.categoryIndex
                menu: ContextMenu {
                    MenuItem { text: qsTr("Saved albums") }
                    MenuItem { text: qsTr("Playlists") }
                    MenuItem { text: qsTr("Recently played music") }
                    MenuItem { text: qsTr("Liked songs") }
                    MenuItem { text: qsTr("Followed artists") }
                    MenuItem { text: qsTr("Audiobooks") }
                    MenuItem { text: qsTr("Followed podcasts") }
                    MenuItem { text: qsTr("New podcast episodes") }
                    MenuItem { text: qsTr("Saved podcast episodes") }
                }
                onCurrentIndexChanged: {
                    if (!page.ready || currentIndex < 0 || currentIndex > 8 || currentIndex === page.categoryIndex) return
                    page.categoryIndex = currentIndex
                    app.current_item_classes.myStuff = currentIndex
                    filterField.text = ""
                    page.reload(false)
                }
            }
            Row {
                width: parent.width - 2*Theme.horizontalPageMargin
                x: Theme.horizontalPageMargin
                spacing: Theme.paddingSmall
                visible: category === "tracks"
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
                running: category === "tracks" && app.controller.likedLoading
                visible: running
            }
            SearchField {
                id: filterField
                width: parent.width
                placeholderText: qsTr("Filter loaded items")
                onTextChanged: { page.filterText = text; if (page.ready) page.rebuild() }
            }
            ComboBox {
                width: parent.width
                label: qsTr("Sort")
                currentIndex: page.sortOrder
                menu: ContextMenu {
                    MenuItem { text: qsTr("Default order") }
                    MenuItem { text: qsTr("Name A–Z") }
                    MenuItem { text: qsTr("Name Z–A") }
                }
                onCurrentIndexChanged: {
                    if (!page.ready || currentIndex < 0 || currentIndex === page.sortOrder) return
                    page.sortOrder = currentIndex
                    page.rebuild()
                }
            }
            Label {
                x: Theme.horizontalPageMargin; width: parent.width - 2*x
                color: Theme.secondaryColor; font.pixelSize: Theme.fontSizeSmall; wrapMode: Text.WordWrap
                text: category === "episodes" ? qsTr("Recent releases from followed shows (last 30 days). Load more shows to check further.") :
                    qsTr("%1 items loaded").arg(rows.length)
            }
            Label {
                x: Theme.horizontalPageMargin; width: parent.width - 2*x
                visible: feedback !== ""; text: feedback
                wrapMode: Text.WordWrap; color: Theme.highlightColor
            }
        }
        delegate: ListItem {
            id: row
            width: view.width
            contentHeight: Theme.itemSizeLarge
            property var rowData: payload ? JSON.parse(payload) : ({entry:{}})
            Image {
                id: art
                x: Theme.horizontalPageMargin
                anchors.verticalCenter: parent.verticalCenter
                width: Theme.itemSizeMedium; height: width
                source: artwork; fillMode: Image.PreserveAspectFit; asynchronous: true
            }
            Column {
                anchors.left: art.right; anchors.leftMargin: Theme.paddingMedium
                anchors.right: parent.right; anchors.rightMargin: Theme.horizontalPageMargin
                anchors.verticalCenter: parent.verticalCenter
                Label { width: parent.width; text: heading; truncationMode: TruncationMode.Fade; textFormat: Text.PlainText }
                Label { width: parent.width; text: subheading; visible: text !== ""; truncationMode: TruncationMode.Fade; color: Theme.secondaryColor; font.pixelSize: Theme.fontSizeSmall; textFormat: Text.PlainText }
            }
            onClicked: page.openRow(row.rowData)
            menu: ContextMenu {
                MenuItem {
                    text: qsTr("Play")
                    visible: rowKind === "album" || rowKind === "playlist" || rowKind === "artist"
                    onClicked: app.controller.playContext(row.rowData.entry)
                }
                MenuItem {
                    text: qsTr("View album")
                    visible: rowKind === "track" && !!row.rowData.entry.album
                    onClicked: app.pushPage(Util.HutspotPage.Album,{album:row.rowData.entry.album})
                }
                MenuItem {
                    text: qsTr("View artist")
                    visible: rowKind === "track" && row.rowData.entry.artists && row.rowData.entry.artists.length > 0
                    onClicked: app.loadArtist(row.rowData.entry.artists)
                }
                MenuItem {
                    text: qsTr("Add to playlist")
                    visible: rowKind === "track" || rowKind === "episode"
                    enabled: !!row.rowData.entry.uri
                    onClicked: app.addToPlaylist(row.rowData.entry)
                }
                MenuItem {
                    text: qsTr("Add to Hutspot Solo queue")
                    visible: app.useSoloist && (rowKind === "track" || rowKind === "episode")
                    enabled: !!row.rowData.entry.uri
                    onClicked: app.listening.enqueue(row.rowData.entry,false)
                }
                MenuItem {
                    text: qsTr("Edit playlist details")
                    visible: rowKind === "playlist" && row.rowData.entry.owner && row.rowData.entry.owner.id === app.id
                    onClicked: app.editPlaylistDetails(row.rowData.entry)
                }
                MenuItem {
                    text: rowKind === "artist" || rowKind === "show" || rowKind === "playlist" ? qsTr("Unfollow") : qsTr("Remove from library")
                    visible: category !== "recent" && category !== "episodes"
                    enabled: app.hasValidToken
                    onClicked: page.removeRow(row.rowData)
                }
            }
        }
        footer: Column {
            width: parent.width; spacing: Theme.paddingMedium
            BusyIndicator { anchors.horizontalCenter: parent.horizontalCenter; running: loading; visible: running; size: BusyIndicatorSize.Medium }
            Label {
                x: Theme.horizontalPageMargin; width: parent.width - 2*x
                visible: !loading && !results.count && feedback === ""
                color: Theme.secondaryColor; wrapMode: Text.WordWrap
                text: filterText ? qsTr("No matching loaded items.") : qsTr("No items found.")
            }
            Button {
                anchors.horizontalCenter: parent.horizontalCenter
                visible: pagination.more && !loading && app.hasValidToken && !!app.id
                text: category === "episodes" ? qsTr("Load more shows") : qsTr("Load more")
                onClicked: append()
            }
        }
        VerticalScrollDecorator {}
    }
    Connections {
        target: app
        onIdChanged: if (ready) reload(true)
        onHasValidTokenChanged: if (ready) reload(!app.hasValidToken)
        onFavoriteEvent: changed()
        onPlaylistEvent: changed()
        onLibraryChanged: { Spoken.invalidateBookIndex(); changed() }
    }
    Component.onCompleted: { ready = true; reload(false) }
    onStatusChanged: {
        if (status === PageStatus.Activating) {
            app.dockedPanel.registerListView(view)
            if (dirty && ready) reload(true)
        } else if (status === PageStatus.Deactivating) app.dockedPanel.unregisterListView(view)
    }
}
