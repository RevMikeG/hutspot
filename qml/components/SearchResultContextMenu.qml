/**
 * Hutspot. 
 * Copyright (C) 2018 Willem-Jan de Hoog
 * Copyright (C) 2018 Maciej Janiszewski
 *
 * License: MIT
 */

import QtQuick 2.2
import Sailfish.Silica 1.0

import "../Util.js" as Util

ContextMenu {

    property int contextType: -1

    MenuItem {
        text: qsTr("Play")
        onClicked: {
            switch(type) {
            case Util.SpotifyItemType.Album:
            case Util.SpotifyItemType.Artist:
            case Util.SpotifyItemType.Playlist:
                app.controller.playContext(item)
                break;
            case Util.SpotifyItemType.Track:
                switch(contextType) {
                case Util.SpotifyItemType.Album:
                    app.controller.playTrackInContext(item, album, index)
                    break
                case Util.SpotifyItemType.Playlist:
                    app.controller.playTrackInContext(item, playlist, index)
                    break
                default:
                    app.controller.playTrack(item)
                    break
                }
                break;
            }
        }
        enabled: type !== Util.SpotifyItemType.Track || Util.isTrackPlayable(item)
        visible: enabled
    }
    MenuItem {
        text: qsTr("View")
        enabled: type !== Util.SpotifyItemType.Track
        visible: enabled
        onClicked: {
            switch(type) {
            case Util.SpotifyItemType.Album:
                app.pushPage(Util.HutspotPage.Album, {album: item})
                break
            case Util.SpotifyItemType.Artist:
                app.pushPage(Util.HutspotPage.Artist, {currentArtist: item})
                break
            case Util.SpotifyItemType.Playlist:
                app.pushPage(Util.HutspotPage.Playlist, {playlist: item})
                break
            }
        }
    }
    MenuItem {
        enabled: type === Util.SpotifyItemType.Track && !!item.album
        visible: enabled
        text: qsTr("View Album")
        onClicked: app.pushPage(Util.HutspotPage.Album, {album: item.album})
    }
    MenuItem {
        visible: type === Util.SpotifyItemType.Track && item.artists && item.artists.length > 0
        text: qsTr("View Artist")
        onClicked: app.loadArtist(item.artists)
    }
    MenuItem {
        enabled: (type === Util.SpotifyItemType.Track && Util.isTrackPlayable(item))
                 && contextType !== Util.SpotifyItemType.Playlist
        visible: enabled
        text: qsTr("Add to Playlist")
        onClicked: app.addToPlaylist(item)
    }
    MenuItem {
        visible: app.useSoloist && type === Util.SpotifyItemType.Track && Util.isTrackPlayable(item)
        text: qsTr("Play next")
        onClicked: app.listening.enqueue(item, true)
    }
    MenuItem {
        visible: app.useSoloist && type === Util.SpotifyItemType.Track && Util.isTrackPlayable(item)
        text: qsTr("Add to Hutspot Solo queue")
        onClicked: app.listening.enqueue(item, false)
    }
    MenuItem {
        enabled: type === Util.SpotifyItemType.Playlist
        visible: enabled
        text: qsTr("Use as Seeds for Recommendations")
        onClicked: app.useAsSeeds(item)
    }
}

