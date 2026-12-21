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
    id: genreMoodPlaylistPage
    objectName: "GenreMoodPlaylistPage"

    property string defaultImageSource : "image://theme/icon-l-music"
    property bool showBusy: false
    property string loadError: ""
    property int generation: 0
    property int nextOffset: 0
    property bool moreAvailable: true

    property int currentIndex: -1

    property var category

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
            MenuItem { text: qsTr("Reload"); onClicked: refresh() }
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
                title: category.name
                MenuButton {}
            }
        }

        delegate: ListItem {
            id: listItem
            width: parent.width
            contentHeight: Theme.itemSizeLarge

            SearchResultListItem {
                dataModel: model
            }

            menu: SearchResultContextMenu {}

            onClicked: app.pushPage(Util.HutspotPage.Playlist, {playlist: item})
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
            text: qsTr("No Playlists found")
        }
    }
    function refresh() {
        ++generation
        _loading=false;showBusy=false;loadError=""
        nextOffset=0;moreAvailable=true
        searchModel.clear()
        if (app.hasValidToken) append()
    }
    property bool _loading: false
    function append() {
        if (_loading || !moreAvailable || !app.hasValidToken || !category || !category.id) return
        _loading=true;showBusy=true;loadError=""
        var g=generation,account=app.id
        var options={offset:nextOffset,limit:cursorHelper.limit}
        function received(error,data) {
            if (g !== generation || account !== app.id) return
            _loading=false;showBusy=false
            var result=data && data.playlists
            if (error || !result || !Array.isArray(result.items)) {
                loadError=Spotify.discoveryError(error,qsTr("Couldn't load discovery results. Try again."))
                return
            }
            for (var i=0;i<result.items.length;++i) {
                var item=result.items[i]
                if (!item || !item.id) continue
                searchModel.append({type:2,name:item.name || qsTr("Untitled"),item:item,following:app.spotifyDataCache.isPlaylistFollowed(item.id),saved:false})
            }
            nextOffset=options.offset+result.items.length
            moreAvailable=!!result.next && result.items.length>0
        }
        Spotify.getCategoryPlaylists(category.id,options,received)
    }

    property alias cursorHelper: cursorHelper

    CursorHelper {
        id: cursorHelper
    }

    Connections {
        target: app
        onFavoriteEvent: {
            switch(event.type) {
            case Util.SpotifyItemType.Playlist:
                Util.setSavedInfo(event.type, [event.id], [event.isFavorite], searchModel)
                break
            }
        }
        onHasValidTokenChanged: refresh()
        onIdChanged: refresh()
    }

    Component.onCompleted: {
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

