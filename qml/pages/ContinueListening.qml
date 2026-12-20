/** Recent spoken audio. License: MIT */
import QtQuick 2.2
import Sailfish.Silica 1.0
import "../components"
import "../SpokenAudio.js" as Spoken
import "../Util.js" as Util

PlayerDockPage {
    id: page
    allowedOrientations: Orientation.All
    property bool playing: false
    property string feedback: ""
    ListModel { id: history }

    function bookFor(entry) {
        return {kind:"audiobook", itemId:entry.parentId, title:entry.parentTitle || entry.subtitle,
            subtitle:"", description:"", imageUrl:entry.parentImage || entry.imageUrl,
            uri:"spotify:audiobook:" + entry.parentId, externalUrl:"https://open.spotify.com/audiobook/" + entry.parentId,
            duration:0, resume:0, completed:false, playable:true}
    }
    function reload() {
        history.clear()
        var entries = app.listening.recentEntries()
        for (var i = 0; i < entries.length; i++) {
            var r = entries[i]
            var e = r.entry
            history.append({payload:JSON.stringify(e),
                titleText: e.parentKind === "audiobook" ? (e.parentTitle || e.subtitle || e.title) : e.title,
                detailText: (e.parentKind === "audiobook" ? qsTr("Chapter %1").arg(e.chapterNumber || e.chapterIndex + 1) + " · " : e.subtitle ? e.subtitle + " · " : "") +
                    (r.completed ? qsTr("Continue with next chapter") : qsTr("Resume at %1").arg(Spoken.durationText(r.position))),
                art: e.parentImage || e.imageUrl || ""})
        }
    }
    function resume(entry) {
        if (playing) return
        if (!app.useSoloist) {
            app.pushPage(Util.HutspotPage.SpokenAudio, {entry:entry.parentKind === "audiobook" ? bookFor(entry) : entry})
            return
        }
        playing = true
        feedback = ""
        function done(error) {
            playing = false
            feedback = error || qsTr("Playing on Jolla")
        }
        if (entry.parentKind === "audiobook") app.listening.playBook(bookFor(entry), done)
        else app.listening.playSpoken(entry, true, done)
    }

    SilicaListView {
        id: view
        width: parent.width
        height: parent.height - dockSpace
        clip: dockExpanded
        model: history
        PullDownMenu {
            MenuItem { text: qsTr("Main menu"); onClicked: app.openMainMenu() }
            MenuItem { text: qsTr("Reload"); onClicked: reload() }
        }
        header: Column {
            width: parent.width
            PageHeader { title: qsTr("Continue listening") }
            Label {
                x: Theme.horizontalPageMargin
                width: parent.width - 2*x
                wrapMode: Text.WordWrap
                visible: feedback !== ""
                text: feedback
            }
            BusyIndicator {
                anchors.horizontalCenter: parent.horizontalCenter
                running: playing
                visible: running
                size: BusyIndicatorSize.Medium
            }
        }
        delegate: ListItem {
            width: view.width
            contentHeight: Theme.itemSizeLarge
            Image {
                id: coverArt
                x: Theme.horizontalPageMargin
                anchors.verticalCenter: parent.verticalCenter
                width: Theme.itemSizeMedium
                height: width
                source: art
                fillMode: Image.PreserveAspectFit
                asynchronous: true
            }
            Column {
                anchors.left: coverArt.right
                anchors.leftMargin: Theme.paddingMedium
                anchors.right: parent.right
                anchors.rightMargin: Theme.horizontalPageMargin
                anchors.verticalCenter: parent.verticalCenter
                Label { width: parent.width; text: titleText; truncationMode: TruncationMode.Fade; textFormat: Text.PlainText }
                Label { width: parent.width; text: detailText; color: Theme.secondaryColor; font.pixelSize: Theme.fontSizeSmall; truncationMode: TruncationMode.Fade; textFormat: Text.PlainText }
            }
            menu: ContextMenu {
                MenuItem {
                    text: qsTr("View details")
                    onClicked: {
                        var e = JSON.parse(payload)
                        app.pushPage(Util.HutspotPage.SpokenAudio, {entry:e.parentKind === "audiobook" ? bookFor(e) : e})
                    }
                }
            }
            onClicked: resume(JSON.parse(payload))
        }
        ViewPlaceholder { enabled: history.count === 0; text: qsTr("Your unfinished audiobooks and podcasts will appear here.") }
        VerticalScrollDecorator {}
    }
    onStatusChanged: {
        if (status === PageStatus.Activating) {
            reload()
            app.dockedPanel.registerListView(view)
        } else if (status === PageStatus.Deactivating) app.dockedPanel.unregisterListView(view)
    }
    Component.onCompleted: reload()
}
