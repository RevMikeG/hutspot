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
    id: recommendatedPage
    objectName: "RecommendatedPage"

    property bool showBusy: false
    property string loadError: ""
    property string genreError: ""
    property int generation: 0
    property int seedGeneration: 0

    property int currentIndex: -1
    property var genreSeeds: []

    // 0 for genre seeds
    // 1 genre seeds + attributes
    // 2 for track seeds
    // 3 for track seeds + attributes
    property int recommendationMode: app.current_item_classes.recommended

    allowedOrientations: Orientation.All

    ListModel {
        id: searchModel
    }

    SilicaListView {
        id: listView
        model: searchModel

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
                text: qsTr("Reload")
                onClicked: { if (recommendationMode <= 1 && !genreSeeds.length) genresButton.loadItems(); refresh() }
            }
            MenuItem {
                text: qsTr("Play as Playlist")
                onClicked: playAsPlaylist()
            }
        }

        header: Column {
            id: lvColumn

            width: parent.width - 2*Theme.paddingMedium
            x: Theme.paddingMedium
            anchors.bottomMargin: Theme.paddingLarge
            spacing: Theme.paddingMedium

            PageHeader {
                id: pHeader
                width: parent.width
                title: {
                    switch(recommendationMode) {
                    default:
                    case 0: return Util.createPageHeaderLabel(qsTr("Recommended "), qsTr("Genres"), Theme)
                    case 1: return Util.createPageHeaderLabel(qsTr("Recommended "), qsTr("Genres+Attributes"), Theme)
                    case 2: return Util.createPageHeaderLabel(qsTr("Recommended "), qsTr("Tracks"), Theme)
                    case 3: return Util.createPageHeaderLabel(qsTr("Recommended "), qsTr("Tracks+Attributes"), Theme)
                    }
                }
                MenuButton { z: 1} // set z so you can still click the button
                MouseArea {
                    anchors.fill: parent
                    propagateComposedEvents: true
                    onClicked: {
                        nextRecommendationMode()
                        refresh()
                    }
                }
            }

            // Genre Seeds
            ValueButton {
                id: genresButton
                property var indexes: []
                width: parent.width
                label: qsTr("Genres")
                visible: recommendationMode <= 1

                ListModel {
                    id: items
                }

                Connections {
                    target: app
                    onHasValidTokenChanged: genresButton.loadItems()
                }

                Component.onCompleted: genresButton.loadItems()

                function loadItems() {
                    value = qsTr("None")
                    indexes = []

                    var g=++seedGeneration, account=app.id
                    items.clear(); genreSeeds=[]; genreError=""
                    if (!app.hasValidToken) return
                    // load possible choices
                    Spotify.getAvailableGenreSeeds(function(error, data) {
                        if (g !== seedGeneration || account !== app.id || !app.hasValidToken) return
                        if (!error && data && Array.isArray(data.genres)) {
                            var i

                            // add selectables
                            for(i=0;i<data.genres.length;i++)
                                items.append({id: i, name: data.genres[i]})

                            // read the selected
                            var seeds = app.genre_seeds.value
                            if(seeds.length > 0)
                                value = ""
                            for(var j=0;j<seeds.length;j++) {
                                for(i=0;i<items.count;i++) {
                                    if(seeds[j] === items.get(i).name) {
                                        indexes.push(i)
                                        genreSeeds.push(seeds[j])
                                        value += ((j>0)?", ":"") + seeds[j]
                                    }
                                }
                            }

                            refresh()
                        } else genreError=Spotify.discoveryError(error,qsTr("Could not load Spotify genres. Try again."))
                    })


                }

                onClicked: {
                    if(items.count === 0) { loadItems(); return }
                    var ms = pageStack.push(Qt.resolvedUrl("../components/MultiItemPicker.qml"),
                                            { items: items, label: label, indexes: indexes } );
                    ms.accepted.connect(function() {
                        indexes = ms.indexes.sort(function (a, b) { return a - b })
                        genreSeeds = []
                        if (indexes.length == 0) {
                            value = qsTr("None")
                        } else {
                            value = ""
                            for(var i=0;i<indexes.length;i++) {
                                var name = items.get(indexes[i]).name
                                value += ((i>0) ? ", " : "") + name
                                genreSeeds.push(name)
                            }
                        }
                        if(genreSeeds.length > 5)
                            app.showErrorMessage(undefined, qsTr("Spotify allows max. 5 seeds"))
                        refresh()
                        app.genre_seeds.value = genreSeeds
                    })
                }

            }

            // track seeds
            SilicaListView {
                id: seedsListView
                model: app.seedsModel
                width: parent.width
                height: contentHeight
                visible: recommendationMode == 2 || recommendationMode == 3
                header: SectionHeader {
                    text: qsTr("Seed Tracks")
                }
                delegate: ListItem {
                    id: seedListItem
                    width: parent.width
                    contentHeight: Theme.itemSizeLarge
                    SearchResultListItem {
                        id: seedResultListItem
                        dataModel: model
                    }
                }
            }

            // Attributes
            Column {
                id: attributesColumn
                width: parent.width
                visible: recommendationMode == 1 || recommendationMode == 3

                Slider {
                    id: energySlider
                    width: parent.width
                    minimumValue: 0
                    maximumValue: 1.0
                    label: qsTr("Energy")
                    onReleased: {
                        app.recommended_attributes.energy = value
                        refresh()
                    }
                }
                Slider {
                    id: danceabilitySlider
                    width: parent.width
                    minimumValue: 0
                    maximumValue: 1.0
                    label: qsTr("Danceability")
                    onReleased: {
                        app.recommended_attributes.danceability = value
                        refresh()
                    }
                }
                Slider {
                    id: instrumentalnessSlider
                    width: parent.width
                    minimumValue: 0
                    maximumValue: 1.0
                    label: qsTr("Instrumentalness")
                    onReleased: {
                        app.recommended_attributes.instrumentalness = value
                        refresh()
                    }
                }
                Slider {
                    id: speechinessSlider
                    width: parent.width
                    minimumValue: 0
                    maximumValue: 1.0
                    label: qsTr("Speechiness")
                    onReleased: {
                        app.recommended_attributes.speechiness = value
                        refresh()
                    }
                }
                Slider {
                    id: acousticnessSlider
                    width: parent.width
                    minimumValue: 0
                    maximumValue: 1.0
                    label: qsTr("Acousticness")
                    onReleased: {
                        app.recommended_attributes.acousticness = value
                        refresh()
                    }
                }
                Slider {
                    id: livenessSlider
                    width: parent.width
                    minimumValue: 0
                    maximumValue: 1.0
                    label: qsTr("Liveness")
                    onReleased: {
                        app.recommended_attributes.liveness = value
                        refresh()
                    }
                }
                Slider {
                    id: valenceSlider
                    width: parent.width
                    minimumValue: 0
                    maximumValue: 1.0
                    label: qsTr("Positiveness")
                    onReleased: {
                        app.recommended_attributes.valence = value
                        refresh()
                    }
                }
                Slider {
                    id: popularitySlider
                    width: parent.width
                    minimumValue: 0
                    maximumValue: 100
                    label: qsTr("Popularity")
                    onReleased: {
                        app.recommended_attributes.popularity = value
                        refresh()
                    }
                }
                onVisibleChanged: {
                    if(!visible)
                        return
                    energySlider.value = app.recommended_attributes.energy
                    danceabilitySlider.value = app.recommended_attributes.danceability
                    instrumentalnessSlider.value = app.recommended_attributes.instrumentalness
                    speechinessSlider.value = app.recommended_attributes.speechiness
                    acousticnessSlider.value = app.recommended_attributes.acousticness
                    livenessSlider.value = app.recommended_attributes.liveness
                    valenceSlider.value = app.recommended_attributes.valence
                    popularitySlider.value = app.recommended_attributes.popularity
                    refresh()
                }
            }
            SectionHeader {
                text: qsTr("Recommended Tracks")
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
                app.pushPage(Util.HutspotPage.Album, {album: item.album})
            }
        }

        VerticalScrollDecorator {}

        footer: Column {
            width: parent.width
            BusyIndicator { anchors.horizontalCenter: parent.horizontalCenter; running: showBusy; visible: running; size: BusyIndicatorSize.Medium }
            Label {
                x: Theme.horizontalPageMargin; width: parent.width-2*x
                visible: text !== ""; text: loadError || (recommendationMode <= 1 ? genreError : "")
                wrapMode: Text.WordWrap; color: Theme.highlightColor
            }
        }
        ViewPlaceholder {
            enabled: listView.count === 0 && !showBusy && !loadError && !(recommendationMode <= 1 && genreError)
            text: qsTr("No Recommendations found")
            hintText: qsTr("Enter Seeds/Attributes and Reload")
        }

    }

    function nextRecommendationMode() {
        var i = recommendationMode
        i++
        if(i > 3)
            i = 0
        recommendationMode = i
        app.current_item_classes.recommended = i
    }

    function refresh() {
        var i, g=++generation, account=app.id;
        showBusy=false;loadError=""
        searchModel.clear()
        if (!app.hasValidToken) return

        if(recommendationMode <= 1 && genreSeeds.length === 0)
            return
        if(recommendationMode >= 2 && app.seedsModel.count === 0)
            return

        var options
        if(recommendationMode <= 1) {
            var gs = genreSeeds.slice(0,5) // Spotify allows max 5 seed entries
            options = {seed_genres: gs.join(',')}
        } else {
            var ids = ""
            for(i = 0; i < app.seedsModel.count && i < 5; i++) {
                if(ids.length > 0) ids += ","
                ids += app.seedsModel.get(i).item.id
            }
            options = {seed_tracks: ids}
        }

        if(recommendationMode === 1 || recommendationMode === 3) {
            options.target_energy = app.recommended_attributes.energy
            options.target_danceability = app.recommended_attributes.danceability
            options.target_instrumentalness = app.recommended_attributes.instrumentalness
            options.target_speechiness = app.recommended_attributes.speechiness
            options.target_acousticness = app.recommended_attributes.acousticness
            options.target_liveness = app.recommended_attributes.liveness
            options.target_valence = app.recommended_attributes.valence
            options.target_popularity = app.recommended_attributes.popularity
        }

        options.limit = app.searchLimit.value
        if(app.query_for_market.value)
            options.market = "from_token"
        showBusy=true
        Spotify.getRecommendations(options, function(error, data) {
            if (g !== generation || account !== app.id || !app.hasValidToken) return
            showBusy=false
            if (!error && data && Array.isArray(data.tracks)) {
                try {
                    //console.log("number of Recommendations: " + data.tracks.length)
                    app.loadTracksInModel(data, data.tracks.length, searchModel, function(data, i) {return data.tracks[i]})
                } catch (err) {
                    console.log(err)
                }
            } else loadError=Spotify.discoveryError(error,qsTr("Could not load recommendations. Try again."))
        })

    }

    function playAsPlaylist(state) {
        var uris = [searchModel.count]
        for(var i=0;i<searchModel.count;i++)
            uris[i] = searchModel.get(i).track.uri
        app.queue.replaceQueueWith(uris)
    }

    Connections {
        target: app
        onHasValidTokenChanged: refresh()
        onIdChanged: { genresButton.loadItems(); refresh() }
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

