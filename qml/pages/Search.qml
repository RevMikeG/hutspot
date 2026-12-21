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
import "../SearchCategory.js" as SearchCategory

PlayerDockPage {
    id: searchPage
    objectName: "SearchPage"

    property int searchInType: 0
    property bool showBusy: false
    property string searchString: ""
    property int searchCategory: 0
    property int musicGeneration: 0
    property string submittedMusicQuery: ""
    property int nextOffset: 0
    property bool moreAvailable: false
    property string searchError: ""
    property bool ready: false
    property int favoriteRevision: 0
    property var loadedRows: []
    property string filterText: ""
    property int sortOrder: 0

    property int currentIndex: -1

    property var searchTargets: [qsTr("Albums"), qsTr("Artists"), qsTr("Playlists"), qsTr("Tracks")]
    property var scMap: []

    allowedOrientations: Orientation.All

    ListModel {
        id: searchModel
    }

    ListModel {
        id: searchHistoryModel
    }

    SilicaListView {
        id: listView
        model: searchCategory === 0 ? searchModel : null

        width: parent.width
        anchors.top: parent.top
        height: parent.height - dockSpace
        clip: dockExpanded

        PullDownMenu {
            MenuItem {
                text: qsTr("Main menu")
                onClicked: app.openMainMenu()
            }
            MenuItem {
                text: qsTr("Audiobooks & Podcasts")
                onClicked: app.showPage("SpokenAudioPage")
            }
        }

        header: Column {
            id: lvColumn

            width: parent.width - 2*Theme.paddingMedium
            x: Theme.paddingMedium
            //spacing: Theme.paddingSmall

            PageHeader {
                id: pHeader
                width: parent.width
                title: {
                    if (searchCategory === 1) return qsTr("Search audiobooks")
                    if (searchCategory === 2) return qsTr("Search podcasts")
                    if (searchCategory === 3) return qsTr("Search podcast episodes")
                    switch(_itemClass) {
                    case 0: return Util.createPageHeaderLabel(qsTr("Search "), qsTr("Albums"), Theme)
                    case 1: return Util.createPageHeaderLabel(qsTr("Search "), qsTr("Artists"), Theme)
                    case 2: return Util.createPageHeaderLabel(qsTr("Search "), qsTr("Playlists"), Theme)
                    case 3: return Util.createPageHeaderLabel(qsTr("Search "), qsTr("Tracks"), Theme)
                    default: qsTr("Search")
                    }
                }
                MenuButton { z: 1} // set z so you can still click the button

            }

            ComboBox {
                width: parent.width
                label: qsTr("Search for")
                currentIndex: searchPage.searchCategory
                menu: ContextMenu {
                    MenuItem { text: qsTr("Music") }
                    MenuItem { text: qsTr("Audiobooks") }
                    MenuItem { text: qsTr("Podcasts") }
                    MenuItem { text: qsTr("Podcast episodes") }
                }
                onCurrentIndexChanged: {
                    if (currentIndex < 0 || currentIndex > 3 || searchPage.searchCategory === currentIndex) return
                    searchPage.searchCategory = currentIndex
                    searchPage.musicGeneration++
                    searchPage._loading = false
                    searchPage.showBusy = false
                    loadedRows = []
                    searchModel.clear()
                    submittedMusicQuery = ""
                    moreAvailable = false
                    searchError = ""
                }
            }

            ComboBox {
                width: parent.width
                visible: searchCategory === 0
                label: qsTr("Music type")
                currentIndex: searchPage._itemClass
                menu: ContextMenu {
                    MenuItem { text: qsTr("Albums") }
                    MenuItem { text: qsTr("Artists") }
                    MenuItem { text: qsTr("Playlists") }
                    MenuItem { text: qsTr("Tracks") }
                }
                onCurrentIndexChanged: {
                    if (!ready || currentIndex < 0 || currentIndex > 3 || currentIndex === searchPage._itemClass) return
                    searchPage._itemClass = currentIndex
                    app.current_item_classes.search = currentIndex
                    if (submittedMusicQuery) refresh(submittedMusicQuery)
                }
            }

            SearchFieldWithMenu {
                id: searchField
                width: parent.width
                placeholderText: qsTr("Search text")
                Binding {
                    target: searchPage
                    property: "searchString"
                    value: searchField.text.trim()
                }
                EnterKey.enabled: text.length > 0
                EnterKey.onClicked: searchPage.performSearch(searchField.text)
                EnterKey.iconSource: "image://theme/icon-m-search"
                Component.onCompleted: searchField.forceActiveFocus()

                menu: ContextMenu {
                    onActiveChanged: {
                        // somehow the menu is opened by scrolling up. very annoying.
                        // and also causing the button to become too close to the 'next page' bulb
                        // so if the menu opens or closes scroll back to the top
                        listView.positionViewAtBeginning()
                    }

                    MenuItem {
                        text: qsTr("Clear Current Text")
                        onClicked: {
                            searchField.text = ""
                            searchField.forceActiveFocus()
                        }
                    }
                    MenuItem {
                        text: qsTr("Select Recently Used Query")
                        onClicked: {
                            searchHistoryModel.clear()
                            var sh = app.search_history.value
                            for(var i=0;i<sh.length;i++)
                                searchHistoryModel.append({id: i, name: sh[i]})
                            var ms = pageStack.push(Qt.resolvedUrl("../components/ItemPicker.qml"),
                                                    {items: searchHistoryModel, label: qsTr("Search History")} );
                            ms.accepted.connect(function() {
                                if(ms.selectedIndex === -1)
                                    return
                                searchField.text = ms.items.get(ms.selectedIndex).name
                                searchField.forceActiveFocus()
                                searchPage.performSearch(searchField.text)
                            })
                                listView.positionViewAtBeginning() // see above
                        }
                    }
                    MenuItem {
                        text: qsTr("Clear Recently Used Queries")
                        onClicked: {
                            app.showConfirmDialog(qsTr("Please confirm Clearing the Search History"), function() {
                                app.search_history.value = []
                            })
                        }
                    }
                }
            }

            Button {
                anchors.horizontalCenter: parent.horizontalCenter
                text: qsTr("Search")
                enabled: searchField.text.trim().length > 0
                onClicked: searchPage.performSearch(searchField.text)
            }

            SearchField {
                id: filterField
                width: parent.width
                visible: searchCategory === 0 && submittedMusicQuery !== "" && loadedRows.length > 0
                placeholderText: qsTr("Filter loaded results")
                onTextChanged: {
                    searchPage.filterText = text
                    searchPage.rebuildResults()
                }
            }
            ComboBox {
                width: parent.width
                visible: filterField.visible
                label: qsTr("Sort results")
                currentIndex: searchPage.sortOrder
                menu: ContextMenu {
                    MenuItem { text: qsTr("Spotify relevance") }
                    MenuItem { text: qsTr("Name A–Z") }
                    MenuItem { text: qsTr("Name Z–A") }
                }
                onCurrentIndexChanged: {
                    if (currentIndex >= 0 && searchPage.sortOrder !== currentIndex) {
                        searchPage.sortOrder = currentIndex
                        searchPage.rebuildResults()
                    }
                }
            }
            Label {
                x: Theme.horizontalPageMargin; width: parent.width - 2*x
                visible: filterField.visible
                font.pixelSize: Theme.fontSizeSmall; color: Theme.secondaryColor
                text: qsTr("%1 of %2 loaded results").arg(searchModel.count).arg(loadedRows.length)
            }
        }



        delegate: ListItem {
            id: listItem
            width: parent.width
            contentHeight: Theme.itemSizeLarge

            SearchResultListItem {
                id: searchResultListItem
                dataModel: model
                onToggleFavorite: {
                    searchPage.toggleLoadedFavorite(model.type,model.item.id)
                }
            }

            menu: SearchResultContextMenu {}

            onClicked: {
                switch(type) {
                case 0:
                    app.pushPage(Util.HutspotPage.Album, {album: item})
                    break;
                case 1:
                    app.pushPage(Util.HutspotPage.Artist, {currentArtist: item})
                    break;
                case 2:
                    app.pushPage(Util.HutspotPage.Playlist, {playlist: item})
                    break;
                case 3:
                    if (Util.isTrackPlayable(item)) app.controller.playTrack(item)
                    break;
                }
            }
        }

        VerticalScrollDecorator {}

        footer: Column {
            width: parent.width
            BusyIndicator {
                anchors.horizontalCenter: parent.horizontalCenter
                running: showBusy
                visible: running
                size: BusyIndicatorSize.Medium
            }
            Label {
                x: Theme.horizontalPageMargin; width: parent.width - 2*x
                visible: searchError !== ""
                text: searchError; wrapMode: Text.WordWrap; color: Theme.highlightColor
            }
            Button {
                anchors.horizontalCenter: parent.horizontalCenter
                visible: searchCategory === 0 && moreAvailable && !showBusy
                text: searchError ? qsTr("Retry") : qsTr("Load more")
                onClicked: append()
            }
        }
        ViewPlaceholder {
            enabled: listView.count === 0 && !showBusy && searchError === ""
            text: submittedMusicQuery ? (loadedRows.length ? qsTr("No matching loaded results") : qsTr("Nothing found")) : qsTr("Enter a search and select Search")
        }
    }

    property int _itemClass: Math.max(0,Math.min(3,app.current_item_classes.search))

    function performSearch(text) {
        var query = text.trim()
        if (!query) return
        if (!app.hasValidToken) { searchError=qsTr("Sign in to Spotify from Settings."); return }
        Util.updateSearchHistory(query, app.search_history, app.search_history_max_size.value)
        var request = SearchCategory.spokenRequest(searchCategory, query)
        if (request) app.pushPage(Util.HutspotPage.SpokenAudio, request)
        else refresh(query)
    }

    function rebuildResults() {
        var visibleRows = SearchCategory.filterMusicRows(loadedRows,filterText,sortOrder)
        searchModel.clear()
        for (var i=0;i<visibleRows.length;++i) searchModel.append(visibleRows[i])
    }
    function toggleLoadedFavorite(type,id) {
        // Use an independent JS row, not a delegate that a filter change
        // could destroy before Spotify confirms the write.
        for (var i=0;i<loadedRows.length;++i) {
            var row=loadedRows[i]
            if (row.type !== type || row.item.id !== id) continue
            var item=row.item
            if (type === 3) { if (row.saved) app.unSaveTrack(item); else app.saveTrack(item) }
            else if (type === 0) { if (row.saved) app.unSaveAlbum(item); else app.saveAlbum(item) }
            else if (type === 1) { if (row.following) app.unfollowArtist(item); else app.followArtist(item) }
            else if (type === 2) { if (row.following) app.unfollowPlaylist(item); else app.followPlaylist(item) }
            return
        }
    }
    function applyFavoriteValues(type,ids,values) {
        if (!ids || !values || ids.length !== values.length) return
        for (var i=0;i<loadedRows.length;++i) {
            var row=loadedRows[i], index=ids.indexOf(row.item.id)
            if (row.type !== type || index < 0) continue
            if (type === 1 || type === 2) row.following=!!values[index]
            else row.saved=!!values[index]
        }
        Util.setSavedInfo(type,ids,values,searchModel)
    }
    function refresh(query) {
        if (searchCategory !== 0 || !query || !app.hasValidToken) return
        submittedMusicQuery = query
        ++musicGeneration
        _loading = false
        showBusy = false
        nextOffset = 0
        moreAvailable = true
        searchError = ""
        loadedRows = []
        searchModel.clear()
        append()
    }

    property bool _loading: false
    function append() {
        if (_loading || !moreAvailable || !submittedMusicQuery || searchCategory !== 0 || !app.hasValidToken) return
        _loading = true
        showBusy = true
        searchError = ""
        var category = _itemClass, requestGeneration = musicGeneration, account = app.id
        var type = ["album","artist","playlist","track"][category]
        var options = {offset:nextOffset,limit:Math.min(10,1000-nextOffset)}
        if(app.query_for_market.value) options.market = "from_token"
        Spotify.search(Util.processSearchString(submittedMusicQuery),[type],options,function(error,data) {
            if (requestGeneration !== musicGeneration || searchCategory !== 0 || account !== app.id) return
            _loading = false
            showBusy = false
            var result = data && data[type+"s"]
            if (error || !result || !Array.isArray(result.items)) {
                searchError = Spotify.discoveryError(error, qsTr("Search failed. Try again."))
                return
            }
            var ids = [], nextRows=loadedRows.slice(), seen={}
            for (var k=0;k<nextRows.length;++k) seen["id:"+nextRows[k].item.id]=true
            for (var i=0;i<result.items.length;++i) {
                var item = result.items[i]
                if (!item || !item.id) continue
                if (seen["id:"+item.id]) continue
                seen["id:"+item.id]=true
                nextRows.push({type:category,name:item.name || qsTr("Untitled"),item:item,
                    following:category === 1 ? app.spotifyDataCache.isArtistFollowed(item.id) :
                        category === 2 ? app.spotifyDataCache.isPlaylistFollowed(item.id) : false,
                    saved:category === 0 ? app.spotifyDataCache.isAlbumSaved(item.id) : false})
                ids.push(item.id)
            }
            loadedRows=nextRows
            rebuildResults()
            nextOffset = options.offset + result.items.length
            moreAvailable = !!result.next && result.items.length > 0 && nextOffset < 1000
            var revision = favoriteRevision
            if (ids.length) Spotify.containsLibraryIds(type,ids,function(err,values) {
                if (!err && values && revision === favoriteRevision && requestGeneration === musicGeneration && account === app.id)
                    applyFavoriteValues(category,ids,values)
            })
            // Offer explicit Load more, including after a page of null results.
        })
    }

    Connections {
        target: app
        onFavoriteEvent: { ++favoriteRevision; applyFavoriteValues(event.type,[event.id],[event.isFavorite]) }
        onIdChanged: {
            ++musicGeneration
            loadedRows = []
            filterField.text = ""
            searchModel.clear()
            _loading=false;showBusy=false;moreAvailable=false;submittedMusicQuery="";searchError=""
        }
        onHasValidTokenChanged: if (!app.hasValidToken) {
            ++musicGeneration
            loadedRows = []
            filterField.text = ""
            searchModel.clear()
            _loading=false;showBusy=false;moreAvailable=false;submittedMusicQuery="";searchError=""
        }
    }
    Component.onCompleted: ready = true

    onStatusChanged: {
        if(status === PageStatus.Activating)
            app.dockedPanel.registerListView(listView)
        else if(status === PageStatus.Deactivating)
            app.dockedPanel.unregisterListView(listView)
    }

}

