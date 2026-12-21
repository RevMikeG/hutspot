/**
 * Copyright (C) 2018 Willem-Jan de Hoog
 *
 * License: MIT
 */


import QtQuick 2.2
import Sailfish.Silica 1.0

import "../components"
import "../Spotify.js" as Spotify
import "../Util.js" as Util

PlayerDockPage {
    id: newRelease
    objectName: "NewReleasePage"

    property bool showBusy: false

    property int currentIndex: -1
    property string featuredPlaylistsMessage: ""
    property string loadError: ""
    property int generation: 0
    property int nextOffset: 0
    property bool moreAvailable: true
    property bool ready: false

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
            MenuItem { text: qsTr("Reload"); onClicked: { Spotify.clearCatalogCache(); refresh() } }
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
            spacing: Theme.paddingLarge

            PageHeader {
                id: pHeader
                width: parent.width
                title: {
                    switch(_itemClass) {
                    case 0: return Util.createPageHeaderLabel("", qsTr("New Releases"), Theme)
                    case 1: return Util.createPageHeaderLabel("", qsTr("Featured"), Theme)
                    }
                }
                MenuButton { z: 1} // set z so you can still click the button
            }
            ComboBox {
                label: qsTr("Browse")
                width: parent.width
                currentIndex: _itemClass
                menu: ContextMenu {
                    MenuItem { text: qsTr("New Releases") }
                    MenuItem { text: qsTr("Featured") }
                }
                onCurrentIndexChanged: {
                    if (!ready || currentIndex < 0 || currentIndex > 1 || currentIndex === _itemClass) return
                    _itemClass = currentIndex
                    app.current_item_classes.featuredStuff = currentIndex
                    refresh()
                }
            }

            SectionHeader {
                width: parent.width
                x: 0
                text: featuredPlaylistsMessage
                visible: _itemClass == 1
            }

        }

        delegate: ListItem {
            id: listItem
            width: parent.width
            contentHeight: Theme.itemSizeLarge

            SearchResultListItem {
                id: searchResultListItem
                dataModel: model
            }

            menu: SearchResultContextMenu {}

            onClicked: {
                switch(type) {
                case Util.SpotifyItemType.Album:
                    app.pushPage(Util.HutspotPage.Album, {album: item})
                    break
                case Util.SpotifyItemType.Playlist:
                    app.pushPage(Util.HutspotPage.Playlist, {playlist: item})
                    break
                }
            }
        }

        VerticalScrollDecorator {}

        footer: Column {
            width: parent.width; spacing: Theme.paddingMedium
            BusyIndicator { anchors.horizontalCenter: parent.horizontalCenter; running: showBusy; visible: running; size: BusyIndicatorSize.Medium }
            Label {
                x: Theme.horizontalPageMargin; width: parent.width-2*x
                visible: loadError !== ""; text: loadError
                wrapMode: Text.WordWrap; color: Theme.highlightColor
            }
            Button {
                anchors.horizontalCenter: parent.horizontalCenter
                visible: moreAvailable && !showBusy && app.hasValidToken
                text: loadError ? qsTr("Retry") : qsTr("Load more")
                onClicked: append()
            }
        }
        ViewPlaceholder {
            enabled: listView.count === 0 && !showBusy && !loadError
            text: qsTr("Nothing found")
        }
    }

    property var topTracks
    property var topArtists
    property int _itemClass: Math.max(0,Math.min(1,app.current_item_classes.featuredStuff))

    function refresh() {
        ++generation
        _loading=false
        showBusy=false
        loadError=""
        featuredPlaylistsMessage=""
        nextOffset=0
        moreAvailable=true
        searchModel.clear()
        if (app.hasValidToken) append()
    }
    property bool _loading: false
    function append() {
        if (_loading || !moreAvailable || !app.hasValidToken) return
        _loading=true; showBusy=true; loadError=""
        var g=generation, account=app.id, mode=_itemClass
        var options={offset:nextOffset,limit:cursorHelper.limit}
        function received(error,data) {
            if (g !== generation || account !== app.id || mode !== _itemClass) return
            _loading=false; showBusy=false
            var result=data && (mode === 0 ? data.albums : data.playlists)
            if (error || !result || !Array.isArray(result.items)) {
                loadError=Spotify.discoveryError(error,qsTr("Couldn't load discovery results. Try again."))
                return
            }
            if (mode === 1) featuredPlaylistsMessage=data.message || ""
            for (var i=0;i<result.items.length;++i) {
                var item=result.items[i]
                if (!item || !item.id || Util.doesListModelContain(searchModel,mode === 0 ? 0 : 2,item.id)>=0) continue
                searchModel.append({type:mode === 0 ? 0 : 2,name:item.name || qsTr("Untitled"),item:item,
                    following:mode === 1 && app.spotifyDataCache.isPlaylistFollowed(item.id),
                    saved:mode === 0 && app.spotifyDataCache.isAlbumSaved(item.id)})
            }
            nextOffset=options.offset+result.items.length
            moreAvailable=!!result.next && result.items.length>0
        }
        if (mode === 0) Spotify.getNewReleases(options,received)
        else {
            if(app.locale_config.country.length === 2) options.country=app.locale_config.country
            Spotify.getFeaturedPlaylists(options,received)
        }
    }

    property alias cursorHelper: cursorHelper

    CursorHelper {
        id: cursorHelper
    }

    Connections {
        target: app
        onHasValidTokenChanged: refresh()
        onIdChanged: refresh()
        onFavoriteEvent: {
            switch(event.type) {
            case Util.SpotifyItemType.Album:
            case Util.SpotifyItemType.Playlist:
                Util.setSavedInfo(event.type, [event.id], [event.isFavorite], searchModel)
                break
            }
        }
        // if this is the first page data might already be loaded before the data cache is ready
        onSpotifyDataCacheReady: Util.updateFollowingSaved(app.spotifyDataCache, searchModel)
    }

    Component.onCompleted: {
        ready=true
        if(app.hasValidToken)
            refresh()
    }

    onStatusChanged: {
        if(status === PageStatus.Activating)
            app.dockedPanel.registerListView(listView)
        else if(status === PageStatus.Deactivating)
            app.dockedPanel.unregisterListView(listView)
    }

}

