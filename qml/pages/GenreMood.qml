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
    id: genreMoodPage
    objectName: "GenreMoodPage"

    property bool showBusy: false
    property string loadError: ""
    property int generation: 0
    property int nextOffset: 0
    property bool moreAvailable: true

    property int currentIndex: -1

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
                title: qsTr("Genres & Moods")
                MenuButton {}
            }
        }

        delegate: ListItem {
            id: listItem
            width: parent.width
            contentHeight: Theme.itemSizeLarge

            Image {
                id: categoryIcon
                width: Theme.iconSizeLarge
                height: width
                x: Theme.horizontalPageMargin
                anchors.verticalCenter: parent.verticalCenter
                asynchronous: true
                fillMode: Image.PreserveAspectFit
                source: category.icons && category.icons.length ? category.icons[0].url : "image://theme/icon-m-music"
            }

            Label {
                id: categoryName
                anchors.left: categoryIcon.right
                anchors.right: parent.right
                anchors.rightMargin: Theme.horizontalPageMargin
                anchors.leftMargin: Theme.paddingMedium
                anchors.verticalCenter: parent.verticalCenter
                color: Theme.primaryColor
                truncationMode: TruncationMode.Fade
                text: category.name
            }
            onClicked: app.pushPage(Util.HutspotPage.GenreMoodPlaylist, {category: category})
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
            text: qsTr("No Genres or Moods found")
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
        if (_loading || !moreAvailable || !app.hasValidToken) return
        _loading=true;showBusy=true;loadError=""
        var g=generation,account=app.id
        var options={offset:nextOffset,limit:cursorHelper.limit}
        function received(error,data) {
            if (g !== generation || account !== app.id) return
            _loading=false;showBusy=false
            var result=data && data.categories
            if (error || !result || !Array.isArray(result.items)) {
                loadError=Spotify.discoveryError(error,qsTr("Couldn't load discovery results. Try again."))
                return
            }
            for (var i=0;i<result.items.length;++i) {
                var item=result.items[i]
                if (!item || !item.id) continue
                searchModel.append({category:item})
            }
            nextOffset=options.offset+result.items.length
            moreAvailable=!!result.next && result.items.length>0
        }
        Spotify.getCategories(options,received)
    }

    property alias cursorHelper: cursorHelper

    CursorHelper {
        id: cursorHelper
    }

    Connections {
        target: app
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

