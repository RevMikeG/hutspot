/** Hutspot favorite lookup cache. Original copyright (C) 2019 Willem-Jan de Hoog; MIT. */
import QtQuick 2.0
import "../Spotify.js" as Spotify
import "../Util.js" as Util
import "../LibraryState.js" as Library

Item {
    id: root
    property string account: ""
    property int generation: 0
    property var playlists: ({})
    property var artists: ({})
    property var albums: ({})

    function isPlaylistFollowed(id) { return !!playlists["id:"+id] }
    function isArtistFollowed(id) { return !!artists["id:"+id] }
    function isAlbumSaved(id) { return !!albums["id:"+id] }

    function reset() {
        ++generation
        account = app.hasValidToken ? app.id || "" : ""
        playlists = {}; artists = {}; albums = {}
        Library.resetAccount(account)
        if (!account) return
        // Bounded warm-up; detail pages and search also query actual membership.
        load("playlists", {offset:0,cursor:"",more:true},generation,0)
        load("artists", {offset:0,cursor:"",more:true},generation,0)
        load("albums", {offset:0,cursor:"",more:true},generation,0)
    }

    function load(category, pointer, token, count) {
        function received(error, data) {
            if (token !== generation || account !== app.id || !app.hasValidToken) return
            if (category === "artists") data = data && data.artists
            var mask = category === "playlists" ? app.doBeforeStart.followedPlaylistsMask :
                category === "artists" ? app.doBeforeStart.followedArtistsMask : app.doBeforeStart.savedAlbumsMask
            if (error || !data || !Array.isArray(data.items)) { app.doBeforeStart.notifyHappend(mask); return }
            var target = category === "playlists" ? playlists : category === "artists" ? artists : albums
            for (var i=0; i<data.items.length; ++i) {
                var raw = data.items[i], item = category === "albums" && raw ? raw.album : raw
                if (item && item.id) target["id:"+item.id] = true
            }
            var next = Library.nextPage(category,data,pointer)
            if (next.more && count + data.items.length < 200)
                load(category,next,token,count+data.items.length)
            else app.doBeforeStart.notifyHappend(mask)
        }
        if (category === "artists") {
            var options = {limit:50}
            if (pointer.cursor) options.after=pointer.cursor
            Spotify.getFollowedArtists(options,received)
        } else if (category === "playlists")
            Spotify.getUserPlaylists({limit:50,offset:pointer.offset},received)
        else Spotify.getMySavedAlbums({limit:50,offset:pointer.offset},received)
    }

    Connections {
        target: app
        onIdChanged: root.reset()
        onHasValidTokenChanged: if (!app.hasValidToken || root.account !== app.id) root.reset()
        onFavoriteEvent: {
            Library.invalidate()
            // Prevent an in-flight warm-up result from undoing a confirmed edit.
            ++root.generation
            var target = event.type === Util.SpotifyItemType.Album ? root.albums :
                event.type === Util.SpotifyItemType.Artist ? root.artists :
                event.type === Util.SpotifyItemType.Playlist ? root.playlists : null
            if (target && event.id) target["id:"+event.id] = !!event.isFavorite
        }
        onPlaylistEvent: { Library.invalidate("playlists"); Spotify.clearCatalogCache() }
        onLibraryChanged: { Library.invalidate("show"); Library.invalidate("audiobook"); Library.invalidate("episodes"); Library.invalidate("savedEpisodes") }
    }
    Component.onCompleted: reset()
}
