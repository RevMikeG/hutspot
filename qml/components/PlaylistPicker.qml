/**
 * Copyright (C) 2018 Willem-Jan de Hoog
 *
 * License: MIT
 */

import QtQuick 2.0
import Sailfish.Silica 1.0

import "../Spotify.js" as Spotify
import "../Util.js" as Util

Dialog {
    id: itemPicker

    property string label: ""
    property var selectedItem

    property int currentIndex: -1
    property int nextOffset: 0
    property bool moreAvailable: true
    property int generation: 0
    property string loadError: ""
    canAccept: !!selectedItem && !!selectedItem.item

    ListModel { id: items }

    SilicaListView {
        id: listView

        anchors.fill: parent
        model: items

        VerticalScrollDecorator { flickable: listView }

        header: DialogHeader {
            acceptText: qsTr("OK")
            cancelText: qsTr("Cancel")
        }

        delegate: ListItem {
            id: delegateItem

            width: parent.width
            contentHeight: Theme.itemSizeLarge

            onClicked: {
                selectedItem = items.get(index)
                currentIndex = index
            }

            SearchResultListItem {
                id: searchResultListItem
                dataModel: model
            }
        }

        footer: Column {
            width: parent.width
            Label {
                width: parent.width - 2 * Theme.horizontalPageMargin
                x: Theme.horizontalPageMargin
                wrapMode: Text.WordWrap
                text: loadError || (!items.count && !_loading && !moreAvailable ? qsTr("Create a playlist to get started.") : "")
            }
            Button {
                anchors.horizontalCenter: parent.horizontalCenter
                visible: moreAvailable && !_loading
                text: qsTr("Load more")
                onClicked: append()
            }
        }

        section.property: "type"
        section.delegate : Component {
            id: sectionHeading
            Item {
                width: parent.width
                height: childrenRect.height

                Text {
                    width: parent.width
                    text: label
                    font.bold: true
                    font.pixelSize: Theme.fontSizeMedium
                    color: Theme.highlightColor
                    horizontalAlignment: Text.AlignRight
                }
            }
        }

        PullDownMenu {
            MenuItem {
                text: qsTr("Create New Playlist")
                onClicked: app.createPlaylist(function(error, data) {
                    if(data) {
                        refresh()
                    }
                })
            }
        }
        onAtYEndChanged: {
            if(listView.atYEnd && items.count > 0)
                append()
        }
    }

    CursorHelper {
        id: cursorHelper
    }

    Connections { target: app; onIdChanged: refresh() }
    Component.onCompleted: refresh()

    function refresh() {
        generation++
        _loading = false
        selectedItem = null
        currentIndex = -1
        items.clear()
        nextOffset = 0
        moreAvailable = true
        append()
    }

    property bool _loading: false

    function append() {
        if (_loading || !moreAvailable || !app.hasValidToken || !app.id) return
        _loading = true
        loadError = ""
        var g = generation
        var account = app.id
        var offset = nextOffset
        Spotify.getUserPlaylists({offset: offset, limit: Math.min(50,cursorHelper.limit)}, function(error, data) {
            if (g !== generation || account !== app.id) return
            _loading = false
            if (error || !data || !data.items) {
                loadError = qsTr("Could not load your playlists.")
                return
            }
            for (var i = 0; i < data.items.length; i++) {
                var item = data.items[i]
                if (!item || !item.owner || (item.owner.id !== app.id && !item.collaborative)) continue
                items.append({type: 2, stype: 2, name: item.name, item: item, following: true})
            }
            nextOffset = offset + data.items.length
            moreAvailable = !!data.next && data.items.length > 0
            if (!items.count && moreAvailable) append()
        })
    }
}
