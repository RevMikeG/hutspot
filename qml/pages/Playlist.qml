/**
 * Copyright (C) 2018 Willem-Jan de Hoog
 * Copyright (C) 2018 Maciej Janiszewski
 *
 * License: MIT
 */


import QtQuick 2.2
import Sailfish.Silica 1.0

import "../components"
import "../Spotify.js" as Spotify
import "../Util.js" as Util
import "../SpokenAudio.js" as Spoken

PlayerDockPage {
    id: playlistPage
    objectName: "PlaylistPage"

    property string defaultImageSource : "image://theme/icon-l-music"
    property bool showBusy: false

    property var playlist
    property bool isFollowed: false
    property bool editable: !!playlist && !!playlist.owner && (playlist.owner.id === app.id || playlist.collaborative)
    property bool owned: !!playlist && !!playlist.owner && playlist.owner.id === app.id
    property bool _mutating: false
    property string loadError: ""
    property int nextOffset: 0
    property bool moreAvailable: true
    property int generation: 0

    property int currentIndex: -1

    // binding to playlist properties does not seem to work
    // (not updated when modified)
    property string playListName: ""
    property string playlistDescription: ""
    property string playlistMetaText: ""

    allowedOrientations: Orientation.All

    ListModel {
        id: searchModel
    }

    SilicaListView {
        PullDownMenu {
            MenuItem {
                text: qsTr("Main menu")
                onClicked: app.openMainMenu()
            }
            MenuItem {
                text: qsTr("Reload playlist")
                onClicked: refresh()
            }
            MenuItem {
                text: qsTr("Play playlist")
                enabled: !!playlist
                onClicked: app.controller.playContext(playlist)
            }
            MenuItem {
                text: qsTr("Shuffle play")
                enabled: !!playlist
                onClicked: app.controller.setShuffle(true, function(error) {
                    if (error) app.showErrorMessage(error, qsTr("Could not enable shuffle"))
                    else app.controller.playContext(playlist)
                })
            }
            MenuItem {
                text: qsTr("Edit playlist details")
                visible: owned
                onClicked: app.editPlaylistDetails(playlist)
            }
        }

        id: listView
        model: searchModel

        width: parent.width
        anchors.top: parent.top
        height: parent.height - dockSpace
        clip: dockExpanded

        header: Column {
            id: lvColumn

            width: parent.width - 2*Theme.paddingMedium
            x: Theme.paddingMedium
            anchors.bottomMargin: Theme.paddingLarge
            spacing: Theme.paddingMedium

            PageHeader {
                id: pHeader
                width: parent.width
                title: qsTr("Playlist")
                MenuButton {}
            }

            Image {
                id: imageItem
                source: (playlist && playlist.images && playlist.images.length)
                        ? playlist.images[0].url : defaultImageSource
                width: parent.width * 0.75
                height: width
                fillMode: Image.PreserveAspectFit
                anchors.horizontalCenter: parent.horizontalCenter
                onPaintedHeightChanged: height = Math.min(parent.width, paintedHeight)
                MouseArea {
                     anchors.fill: parent
                     onClicked: app.controller.playContext(playlist)
                }
            }

            MetaInfoPanel {
                id: metaInfoPanel

                isFavorite: isFollowed

                // unfortunately binding to playlist properties (playlist.name)
                // does not work: the text is not updated when the property changes value
                firstLabelText: playListName
                secondLabelText: playlistDescription
                thirdLabelText: playlistMetaText

                onFirstLabelClicked: secondLabelClicked()
                onSecondLabelClicked: if (owned) app.editPlaylistDetails(playlist)
                onThirdLabelClicked: secondLabelClicked()

                onToggleFavorite: app.toggleFollowPlaylist(playlist, isFollowed, function(followed) {
                    isFollowed = followed
                })
            }

            Separator {
                width: parent.width
                color: Theme.primaryColor
            }

            Rectangle {
                width: parent.width
                height:Theme.paddingMedium
                opacity: 0
            }
        }

        delegate: ListItem {
            id: listItem
            width: parent.width
            contentHeight: Theme.itemSizeLarge

            SearchResultListItem {
                id: searchResultListItem
                dataModel: model
                contextType: Util.SpotifyItemType.Playlist
                onToggleFavorite: { if (!item.type || item.type === "track") app.toggleSavedTrack(model) }
            }

            menu: ContextMenu {
                MenuItem {
                    text: qsTr("Play from here")
                    enabled: !!item.uri && Util.isTrackPlayable(item)
                    onClicked: playRow(item, playlistPosition)
                }
                MenuItem {
                    text: qsTr("View album")
                    visible: !!item.album
                    onClicked: app.pushPage(Util.HutspotPage.Album, {album: item.album})
                }
                MenuItem {
                    text: qsTr("View artist")
                    visible: !!item.artists && item.artists.length > 0
                    onClicked: app.loadArtist(item.artists)
                }
                MenuItem {
                    text: qsTr("Play next")
                    visible: app.useSoloist
                    onClicked: app.listening.enqueue(item, true)
                }
                MenuItem {
                    text: qsTr("Add to Hutspot Solo queue")
                    visible: app.useSoloist
                    onClicked: app.listening.enqueue(item, false)
                }
                MenuItem {
                    text: qsTr("Add to another playlist")
                    enabled: !!item.uri
                    onClicked: app.addToPlaylist(item)
                }
                MenuItem {
                    text: qsTr("Move up")
                    visible: editable && playlistPosition > 0
                    enabled: !_mutating && !_loading && !!playlist.snapshot_id
                    onClicked: moveRow(playlistPosition, playlistPosition - 1)
                }
                MenuItem {
                    text: qsTr("Move down")
                    visible: editable && playlistPosition + 1 < cursorHelper.total
                    enabled: !_mutating && !_loading && !!playlist.snapshot_id
                    onClicked: moveRow(playlistPosition, playlistPosition + 2)
                }
                MenuItem {
                    text: qsTr("Move to top")
                    visible: editable && playlistPosition > 1
                    enabled: !_mutating && !_loading && !!playlist.snapshot_id
                    onClicked: moveRow(playlistPosition, 0)
                }
                MenuItem {
                    text: qsTr("Move to end")
                    visible: editable && playlistPosition + 2 < cursorHelper.total
                    enabled: !_mutating && !_loading && !!playlist.snapshot_id
                    onClicked: moveRow(playlistPosition, cursorHelper.total)
                }
                MenuItem {
                    text: qsTr("Remove from playlist")
                    visible: editable
                    enabled: !_mutating && !_loading && !!item.uri
                    onClicked: app.removeFromPlaylist(playlist, item, playlistPosition)
                }
            }

            onClicked: playRow(item, playlistPosition)
        }

        VerticalScrollDecorator {}

        ViewPlaceholder {
            enabled: listView.count === 0 && !_loading
            text: loadError || qsTr("No available items")
        }

        footer: Column {
            width: parent.width
            Label {
                width: parent.width - 2 * Theme.horizontalPageMargin
                x: Theme.horizontalPageMargin
                visible: loadError !== "" && searchModel.count > 0
                wrapMode: Text.WordWrap
                text: loadError
            }
            Button {
                anchors.horizontalCenter: parent.horizontalCenter
                visible: moreAvailable && searchModel.count > 0
                enabled: !_loading
                text: qsTr("Load more")
                onClicked: append()
            }
        }

        onAtYEndChanged: {
            if(listView.atYEnd && searchModel.count > 0)
                append()
        }
    }

    // when the page is on the stack but not on top a refresh can wait
    property bool _needsRefresh: false

    property alias cursorHelper: cursorHelper

    CursorHelper {
        id: cursorHelper
    }

    Connections {
        target: app

        onPlaylistEvent: {
            if(!playlist || playlist.id !== event.playlistId)
                return
            switch(event.type) {
            case Util.PlaylistEventType.RemovedTrack:
            case Util.PlaylistEventType.ReplacedAllTracks:
            case Util.PlaylistEventType.AddedTrack:
                if (event.snapshotId) playlist.snapshot_id = event.snapshotId
                // in theory it has been added at the end of the list
                // so we could load the info and add it to the model but
                // we schedule a refresh
                if(playlistPage.status === PageStatus.Active)
                    refresh()
                else
                    _needsRefresh = true
                break
            case Util.PlaylistEventType.ChangedDetails:
                refreshDetails()
                break
            }
        }

        onFavoriteEvent: {
            switch(event.type) {
            case Util.SpotifyItemType.Playlist:
                if(playlist && playlist.id === event.id) {
                    isFollowed = event.isFavorite
                }
                break
            }
        }
    }

    onPlaylistChanged: refresh()

    // binding firstLabelText to playlist.name will not work since changing
    // playlist.name value does not seem to trigger an update
    function updatePlaylistTexts() {
        playListName = playlist.name
        playlistDescription = playlist.description ? playlist.description : ""
        var contents = playlist.items || playlist.tracks
        var s = contents && typeof contents.total === "number" ? contents.total + " " + qsTr("items") : ""
        if (playlist.owner) s += (s ? ", " : "") + qsTr("by") + " " + (playlist.owner.display_name || playlist.owner.id || "")
        if(playlist.followers && playlist.followers.total > 0)
            s += ", " + Util.abbreviateNumber(playlist.followers.total) + " " + qsTr("followers")
        if(playlist["public"])
            s += ", " +  qsTr("public")
        if(playlist.collaborative)
            s += ", " +  qsTr("collaborative")
        playlistMetaText = s
    }

    function refresh() {
        if (!playlist || !playlist.id) return
        generation++
        _loading = false
        nextOffset = 0
        moreAvailable = true
        loadError = ""
        searchModel.clear()
        updatePlaylistTexts()
        append()
        var g = generation
        app.isFollowingPlaylist(playlist.id, function(error, data) {
            if (g === generation && data) isFollowed = data[0]
        })
        app.notifyHistoryUri(playlist.uri)
        refreshDetails()
    }

    property bool _loading: false

    function append() {
        if (!moreAvailable || _loading || !playlist) return
        _loading = true
        loadError = ""
        var g = generation
        var offset = nextOffset
        app.getPlaylistTracks(playlist.id, {offset: offset, limit: Math.min(50, cursorHelper.limit)},
            function(error, data) {
                if (g !== generation) return
                if (error || !data || !data.items) {
                    loadError = qsTr("Could not load playlist items. Spotify may restrict access to this playlist.")
                    _loading = false
                    return
                }
                cursorHelper.total = data.total
                var ids = []
                for (var i = 0; i < data.items.length; i++) {
                    var row = data.items[i]
                    var entry = row && row.track
                    if (!entry || !entry.uri || !entry.id) continue
                    searchModel.append({type: Spotify.ItemType.Track, name: entry.name || qsTr("Unavailable item"),
                        item: entry, saved: false, following: false, added_at: row.added_at || "",
                        playlistPosition: offset + i})
                    if (!entry.type || entry.type === "track") ids.push(entry.id)
                }
                nextOffset = offset + data.items.length
                moreAvailable = !!data.next && data.items.length > 0
                _loading = false
                if (ids.length) Spotify.containsMySavedTracks(ids, function(error, data) {
                    if (g === generation && data) Util.setSavedInfo(Spotify.ItemType.Track, ids, data, searchModel)
                })
                if (!searchModel.count && moreAvailable) append()
            })
    }

    function playRow(entry, position) {
        if (!entry.uri || !Util.isTrackPlayable(entry)) return
        if (entry.type === "episode" && app.controller.localSelected) {
            app.listening.playSpoken(Spoken.normalize(entry, "episode"), true, function(error) {
                if (error) app.showErrorMessage(error, qsTr("Could not play episode"))
            })
        } else {
            app.controller.playTrackInContext(entry, playlist, position)
        }
    }

    function moveRow(from, before) {
        if (!editable || _mutating || _loading || !playlist.snapshot_id ||
                from < 0 || from >= cursorHelper.total || before < 0 || before > cursorHelper.total ||
                before === from || before === from + 1) return
        _mutating = true
        Spotify.reorderTracksInPlaylist(playlist.id, from, before, {range_length: 1, snapshot_id: playlist.snapshot_id},
            function(error, data) {
                _mutating = false
                if (error || !data) app.showErrorMessage(error, qsTr("Could not reorder playlist"))
                else {
                    playlist.snapshot_id = data.snapshot_id
                    app.playlistEvent(new Util.PlayListEvent(Util.PlaylistEventType.ReplacedAllTracks, playlist.id, data.snapshot_id))
                }
            })
    }

    function refreshDetails() {
        var g = generation
        app.getPlaylist(playlist.id, function(error, data) {
            if (g !== generation || !data) return
            // Assign a fresh object so ownership, artwork and metadata bindings update.
            playlist.name = data.name
            playlist.description = data.description
            playlist['public'] = data['public']
            playlist.collaborative = data.collaborative
            playlist.snapshot_id = data.snapshot_id
            playlist.items = data.items || data.tracks
            playlist.tracks = data.tracks || data.items
            updatePlaylistTexts()
        })
    }

    onStatusChanged: {
        if(status === PageStatus.Activating) {
            if(_needsRefresh) {
                _needsRefresh = false
                refresh()
            }
        }

        if(status === PageStatus.Activating)
            app.dockedPanel.registerListView(listView)
        else if(status === PageStatus.Deactivating)
            app.dockedPanel.unregisterListView(listView)
    }
}

