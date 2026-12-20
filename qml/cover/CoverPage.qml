/**
 * Copyright (C) 2018 Willem-Jan de Hoog
 * Copyright (C) 2018 Maciej Janiszewski
 *
 * License: MIT
 */

import QtQuick 2.0
import Sailfish.Silica 1.0
import "../Util.js" as Util
import "../NativePlayback.js" as Native

CoverBackground {
    id: cover
    readonly property bool hasItem: app.controller.coverControlAvailable
    readonly property var info: Native.metadata(hasItem ? app.controller.currentItem : null)

    Image {
        anchors.fill: parent
        fillMode: Image.PreserveAspectCrop
        source: "background.svg"
    }
    Image {
        anchors.fill: parent
        fillMode: Image.PreserveAspectCrop
        source: cover.info.art
        visible: cover.hasItem && status === Image.Ready
        asynchronous: true
    }

    Rectangle {
        visible: cover.hasItem
        anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
        height: Math.min(parent.height, playbackInfo.height + Theme.iconSizeLauncher + Theme.paddingLarge)
        color: "#cb000000"
    }
    Column {
        id: playbackInfo
        visible: cover.hasItem
        spacing: Theme.paddingSmall
        anchors {
            left: parent.left; right: parent.right; bottom: parent.bottom
            margins: Theme.paddingMedium
            bottomMargin: Theme.iconSizeLauncher + Theme.paddingSmall
        }
        Label {
            width: parent.width
            text: cover.info.title
            color: "white"
            font.pixelSize: Theme.fontSizeMedium
            maximumLineCount: 2
            wrapMode: Text.WrapAtWordBoundaryOrAnywhere
            elide: Text.ElideRight
        }
        Label {
            width: parent.width
            text: cover.info.artists.join(", ") || cover.info.album
            visible: text.length > 0
            color: "#dddddd"
            font.pixelSize: Theme.fontSizeSmall
            maximumLineCount: 1
            elide: Text.ElideRight
        }
        Label {
            width: parent.width
            text: (app.controller.currentPlaying ? "" : qsTr("Paused") + " · ") +
                Util.getDurationString(app.controller.currentPosition) +
                (cover.info.duration > 0 ? " / " + Util.getDurationString(cover.info.duration) : "")
            color: "#dddddd"
            font.pixelSize: Theme.fontSizeExtraSmall
            elide: Text.ElideRight
        }
        Rectangle {
            width: parent.width
            height: Math.max(2, Theme.paddingSmall / 2)
            color: "#666666"
            visible: cover.info.duration > 0
            Rectangle {
                height: parent.height
                width: parent.width * Native.progressFraction(app.controller.currentPosition,cover.info.duration)
                color: "white"
            }
        }
    }

    Column {
        visible: !cover.hasItem
        spacing: Theme.paddingSmall
        anchors {
            verticalCenter: parent.verticalCenter
            left: parent.left; right: parent.right
            margins: Theme.paddingMedium
        }
        Image {
            anchors.horizontalCenter: parent.horizontalCenter
            width: Theme.iconSizeLarge
            height: width
            fillMode: Image.PreserveAspectFit
            source: app.getAppIconSource()
        }
        Label {
            width: parent.width
            horizontalAlignment: Text.AlignHCenter
            font.pixelSize: Theme.fontSizeSmall
            text: qsTr("Hutspot Solo")
            wrapMode: Text.WordWrap
        }
        Label {
            width: parent.width
            horizontalAlignment: Text.AlignHCenter
            font.pixelSize: Theme.fontSizeSmall
            text: qsTr("Nothing is playing")
            wrapMode: Text.WordWrap
            color: Theme.secondaryColor
        }
    }

    CoverActionList {
        enabled: cover.hasItem
        CoverAction {
            iconSource: app.controller.currentPlaying ? "image://theme/icon-cover-pause" : "image://theme/icon-cover-play"
            onTriggered: if (cover.hasItem) app.controller.playPause()
        }
        CoverAction {
            iconSource: "image://theme/icon-cover-next-song"
            onTriggered: if (cover.hasItem) app.controller.next()
        }
    }
    onStatusChanged: if (status === Cover.Active) app.controller.refreshPlaybackState()
}
