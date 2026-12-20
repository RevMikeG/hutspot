/** Personal Spotify playlists. License: MIT */
import QtQuick 2.2
import Sailfish.Silica 1.0
import "../components"
import "../Spotify.js" as Spotify
import "../Util.js" as Util

Page {
    id: playlistsPage
    objectName: "PlaylistsPage"
    allowedOrientations: Orientation.All
    property int currentIndex: -1
    property bool loading: false
    property bool moreAvailable: true
    property int nextOffset: 0
    property int generation: 0
    property string loadError: ""
    property bool needsRefresh: false

    ListModel { id: playlists }

    SilicaListView {
        id: listView
        width: parent.width
        anchors.top: parent.top
        height: parent.height - app.dockedPanel.visibleSize
        clip: app.dockedPanel.expanded
        model: playlists

        PullDownMenu {
            MenuItem {
                text: qsTr("Main menu")
                onClicked: app.openMainMenu()
            }
            MenuItem {
                text: qsTr("Create playlist")
                enabled: app.hasValidToken
                onClicked: app.createPlaylist(function(error, data) {})
            }
            MenuItem {
                text: qsTr("Reload playlists")
                onClicked: refresh()
            }
        }
        header: PageHeader { title: qsTr("My Playlists") }
        delegate: ListItem {
            width: listView.width
            contentHeight: Theme.itemSizeLarge
            SearchResultListItem {
                dataModel: model
                onToggleFavorite: app.unfollowPlaylist(item, function(error, data) {})
            }
            menu: ContextMenu {
                MenuItem {
                    text: qsTr("Play playlist")
                    onClicked: app.controller.playContext(item)
                }
                MenuItem {
                    text: qsTr("Shuffle play")
                    onClicked: {
                        var entry = item
                        app.controller.setShuffle(true, function(error) {
                            if (error) app.showErrorMessage(error, qsTr("Could not enable shuffle"))
                            else app.controller.playContext(entry)
                        })
                    }
                }
                MenuItem {
                    text: qsTr("Edit details")
                    visible: item.owner && item.owner.id === app.id
                    onClicked: app.editPlaylistDetails(item)
                }
                MenuItem {
                    text: qsTr("Unfollow playlist")
                    onClicked: app.unfollowPlaylist(item, function(error, data) {})
                }
            }
            onClicked: app.pushPage(Util.HutspotPage.Playlist, {playlist: item})
        }
        footer: Column {
            width: parent.width
            BusyIndicator {
                anchors.horizontalCenter: parent.horizontalCenter
                running: playlistsPage.loading
                visible: running
                size: BusyIndicatorSize.Medium
            }
            Label {
                x: Theme.horizontalPageMargin
                width: parent.width - 2 * Theme.horizontalPageMargin
                visible: listView.count > 0 && loadError !== ""
                wrapMode: Text.WordWrap
                text: loadError
            }
            Button {
                anchors.horizontalCenter: parent.horizontalCenter
                visible: listView.count > 0 && moreAvailable && !loading
                text: qsTr("Load more")
                onClicked: append()
            }
        }
        ViewPlaceholder {
            enabled: listView.count === 0 && !loading
            text: loadError || (!app.hasValidToken ? qsTr("Sign into Spotify to load playlists") :
                          qsTr("No playlists found. Pull down to create one."))
        }
        VerticalScrollDecorator {}
        onAtYEndChanged: if (atYEnd && count > 0) append()
    }

    function refresh() {
        generation++
        loading = false
        playlists.clear()
        nextOffset = 0
        moreAvailable = true
        loadError = ""
        if (app.hasValidToken) append()
    }

    function append() {
        if (loading || !moreAvailable || !app.hasValidToken) return
        loading = true
        loadError = ""
        var g = generation
        var offset = nextOffset
        Spotify.getUserPlaylists({offset: offset, limit: 50}, function(error, data) {
            if (generation !== g) return
            if (error || !data || !data.items) {
                loadError = qsTr("Could not load playlists") + (error && error.status ? " (" + error.status + ")" : "") +
                    qsTr(". Pull down to retry.")
                loading = false
                return
            }
            for (var i = 0; i < data.items.length; ++i) {
                var entry = data.items[i]
                if (!entry || !entry.id) continue
                playlists.append({type: Spotify.ItemType.Playlist, stype: Spotify.ItemType.Playlist,
                    name: entry.name || qsTr("Untitled playlist"), item: entry, following: true, saved: false})
            }
            nextOffset = offset + data.items.length
            moreAvailable = !!data.next && data.items.length > 0
            loading = false
            if (!playlists.count && moreAvailable) append()
        })
    }

    function scheduleRefresh() {
        if (status === PageStatus.Active) refresh()
        else needsRefresh = true
    }
    Connections {
        target: app
        onHasValidTokenChanged: refresh()
        onPlaylistEvent: scheduleRefresh()
        onFavoriteEvent: if (event.type === Util.SpotifyItemType.Playlist) scheduleRefresh()
    }
    Component.onCompleted: refresh()
    propagateComposedEvents: true
    onStatusChanged: {
        if (status === PageStatus.Activating) {
            app.dockedPanel.registerListView(listView)
            if (needsRefresh) {
                needsRefresh = false
                refresh()
            }
        } else if (status === PageStatus.Deactivating) {
            app.dockedPanel.unregisterListView(listView)
        }
    }
}
