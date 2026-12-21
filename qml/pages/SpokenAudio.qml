import QtQuick 2.2
import Sailfish.Silica 1.0
import "../components"
import "../Spotify.js" as Spotify
import "../SpokenAudio.js" as Spoken
import "../ListeningState.js" as Listen
import "../Util.js" as Util

PlayerDockPage {
    id: page
    objectName: "SpokenAudioPage"
    allowedOrientations: Orientation.All
    property var entry: null
    readonly property bool detail: entry !== null
    readonly property bool isCollection: detail && Spoken.collection(entry.kind)
    readonly property bool canSave: detail && entry.kind !== "chapter" && entry.uri.length > 0
    property string kind: "audiobook"
    property bool savedMode: true
    property string submittedQuery: ""
    property bool ready: false
    property bool busy: false
    property bool detailBusy: false
    property bool saveBusy: false
    property bool savedKnown: false
    property bool saved: false
    property bool more: false
    property int offset: 0
    property int generation: 0
    property string feedback: ""
    property string resumeMetadataStatus: ""
    readonly property bool localPlayback: app.useSoloist
    readonly property var resumeInfo: detail && !isCollection ? app.listening.resumeEntry(entry) : null
    readonly property bool currentLocalItem: localPlayback && detail && !isCollection &&
        app.controller.localTransport && app.controller.playbackState.item &&
        app.controller.playbackState.item.uri === entry.uri

    property var loadedEntries: []
    property int catalogueTotal: 0
    property bool catalogueComplete: false
    property int remainingPages: 0
    property string episodeQuery: ""
    property int episodeFilter: 0
    property int episodeOrder: 0
    readonly property bool bookDetail: detail && entry.kind === "audiobook"
    readonly property bool episodeList: detail ? entry.kind === "show" : kind === "episode"
    readonly property var bookSummary: Listen.bookProgress(loadedEntries, app.listening.records,
        catalogueTotal, catalogueComplete, app.controller.localSelected && app.listening.lastSample &&
        (app.listening.lastSample.status === "playing" || app.listening.lastSample.status === "paused") ? app.listening.lastSample : null)

    ListModel { id: results }

    function rebuildRows() {
        results.clear()
        var rows = episodeList ? Listen.episodeRows(loadedEntries, app.listening.records,
            episodeQuery, episodeFilter, episodeOrder) : loadedEntries.map(function(e) { return app.listening.resumeEntry(e) })
        for (var i = 0; i < rows.length; ++i) {
            var row = rows[i]
            results.append({payload: JSON.stringify(row), heading: row.title,
                subheading: row.subtitle, artwork: row.imageUrl, durationLabel: row.duration ? Spoken.durationText(row.duration) : "",
                positionLabel: row.completed ? qsTr("Finished") : row.resume ? qsTr("Resume at %1").arg(Spoken.durationText(row.resume)) :
                    row.resumeSource !== "none" ? qsTr("Not started") : "",
                chapterLabel: row.chapterNumber ? qsTr("Chapter %1").arg(row.chapterNumber) : ""})
        }
        feedback = results.count ? "" : more ? qsTr("No matching items in the loaded results. Load more to continue.") : qsTr("Nothing found")
    }
    onEpisodeQueryChanged: if (ready && episodeList) rebuildRows()
    onEpisodeFilterChanged: if (ready && episodeList) rebuildRows()
    onEpisodeOrderChanged: if (ready && episodeList) rebuildRows()
    Connections {
        target: app.listening
        onAccountChanged: if (ready) resetList()
    }

    function errorMessage(error) {
        if (error && error.status === 401) return qsTr("Please sign in to Spotify again.")
        if (error && error.status === 403) return qsTr("Spotify has denied access. Check your account, app permissions and device.")
        if (error && error.status === 429) return qsTr("Spotify is rate limiting requests. Please try again later.")
        var code = error && error.status ? " (" + error.status + ")" : ""
        var reason = error && error.message ? ": " + error.message : ""
        return qsTr("Spotify could not complete the request.") + code + reason
    }

    function resetList() {
        generation++
        results.clear()
        loadedEntries = []
        catalogueTotal = 0
        catalogueComplete = false
        remainingPages = 0
        busy = false
        more = false
        offset = 0
        feedback = ""
        if (!app.hasValidToken) {
            feedback = qsTr("Sign in to Spotify from Settings.")
            return
        }
        if (detail && !isCollection) return
        if (!detail && !savedMode && !submittedQuery.length) {
            feedback = qsTr("Enter a title, author or podcast name.")
            return
        }
        if (!detail && (kind === "show" || kind === "episode")) {
            // Use the book endpoint to recognise audiobook aliases even when
            // the user opens podcasts before the audiobook page.
            var account = app.id, token = generation
            busy = true
            Spoken.indexSavedBooks(account, function(options, callback) {
                Spotify.getSavedSpoken("audiobook", options, callback)
            }, function() {
                return token === generation && account === app.id
            }, function(error) {
                if (token !== generation || account !== app.id) return
                busy = false
                if (error && (error.status === 401 || error.status === 429)) {
                    feedback = errorMessage(error)
                    return
                }
                loadMore()
            })
        } else loadMore()
    }

    function loadMore() {
        if (busy || !app.hasValidToken) return
        busy = true
        var requestGeneration = generation
        var account = app.id
        var options = {limit: isCollection ? 50 : 10, offset: offset}
        var fallbackKind = detail ? (entry.kind === "audiobook" ? "chapter" : "episode") : kind
        function received(error, data) {
            if (requestGeneration !== generation || account !== app.id) return
            busy = false
            if (error || !data || !Array.isArray(data.items)) {
                remainingPages = 0
                feedback = errorMessage(error)
                return
            }
            var loaded = loadedEntries.slice()
            var seen = {}
            for (var j = 0; j < loaded.length; ++j) seen[loaded[j].kind + ":" + loaded[j].itemId] = true
            for (var i = 0; i < data.items.length; ++i) {
                var row = Spoken.forCategory(data.items[i], fallbackKind, account)
                if (row && isCollection) row = Listen.withParent(row, entry, options.offset + i)
                if (row && !seen[row.kind + ":" + row.itemId]) {
                    seen[row.kind + ":" + row.itemId] = true
                    loaded.push(row)
                }
            }
            loadedEntries = loaded
            catalogueTotal = Number(data.total) || catalogueTotal || (bookDetail ? entry.totalChapters || 0 : 0)
            offset = options.offset + data.items.length
            more = data.items.length > 0 && !!data.next
            catalogueComplete = !more && (!catalogueTotal || offset >= catalogueTotal)
            rebuildRows()
            if (more && remainingPages > 0) {
                --remainingPages
                loadMore()
            }
        }
        if (isCollection) Spotify.getSpokenChildren(entry.kind, entry.itemId, options, received)
        else if (savedMode) Spotify.getSavedSpoken(kind, options, received)
        else Spotify.searchSpoken(submittedQuery, kind, options, received)
    }

    function refreshDetails() {
        if (!detail || !app.hasValidToken || detailBusy) return
        detailBusy = true
        Spotify.getSpokenDetails(entry.kind, entry.itemId, function(error, data) {
            detailBusy = false
            if (!isCollection) {
                resumeMetadataStatus = Spoken.resumeMetadataStatus(error, data, entry.kind)
                console.log("Spoken resume: " + entry.kind + ", " + resumeMetadataStatus +
                    ", permission: " + spotify.playbackPositionPermission)
            }
            var updated = !error && data ? (isCollection ? Spoken.forCategory(data, entry.kind, app.id) : Spoken.normalize(data, entry.kind)) : null
            if (updated) entry = app.listening.resumeEntry(Listen.refreshed(entry, updated))
        })
        if (canSave) {
            Spotify.spokenLibraryContains(entry.uri, function(error, data) {
                if (!error && Array.isArray(data) && data.length) {
                    savedKnown = true
                    saved = !!data[0]
                }
            })
        }
    }

    function resumeStatusText() {
        if (resumeInfo && resumeInfo.resumeSource === "spotify")
            return qsTr("Resume position from Spotify")
        var reason
        if (spotify.playbackPositionPermission === "missing")
            reason = qsTr("Spotify has not granted playback position permission. Sign in again in Settings.")
        else if (resumeMetadataStatus.indexOf("http:") === 0)
            reason = qsTr("Spotify position request failed (HTTP %1).").arg(resumeMetadataStatus.slice(5))
        else if (resumeMetadataStatus === "absent")
            reason = spotify.playbackPositionPermission === "granted" ?
                qsTr("Spotify returned no resume point, despite playback position permission being granted.") :
                qsTr("Spotify returned no resume point. Sign in again to check playback position permission.")
        else if (resumeMetadataStatus === "invalid")
            reason = qsTr("Spotify returned incomplete resume metadata.")
        else if (resumeMetadataStatus === "available")
            reason = qsTr("Spotify returned resume metadata for a different item.")
        else
            reason = qsTr("Spotify position unavailable.")
        return resumeInfo && resumeInfo.resumeSource === "local" ?
            reason + " " + qsTr("Using local progress.") : reason
    }

    function changeSaved(wanted) {
        if (!canSave || saveBusy || !app.hasValidToken) return
        saveBusy = true
        var account = app.id, uri = entry.uri
        Spotify.setSpokenSaved(uri, wanted, function(error) {
            saveBusy = false
            if (account !== app.id || !entry || entry.uri !== uri) return
            if (error) feedback = errorMessage(error)
            else {
                savedKnown = true
                saved = wanted
                app.libraryChanged()
                feedback = entry.kind === "show" ? (wanted ? qsTr("Podcast followed.") : qsTr("Podcast unfollowed.")) :
                    (wanted ? qsTr("Saved to your Spotify library.") : qsTr("Removed from your Spotify library."))
            }
        })
    }

    function goBack() {
        if (pageStack.depth > 1)
            pageStack.pop()
        else
            app.showPage("SearchPage")
    }

    function chooseDevice() {
        app.doSelectedMenuItem(Util.HutspotMenuItem.ShowDevicesPage)
    }

    function playEntry(resume, local) {
        if (!app.hasValidToken || !detail || busy || detailBusy) return
        var item = app.listening.resumeEntry(entry)
        var options = Spoken.playbackOptions(item, null, resume)
        if (!options) {
            feedback = qsTr("This item is unavailable for playback.")
            return
        }
        busy = true
        feedback = ""
        if (local) {
            app.listening.playSpoken(item, resume, function(error) {
                busy = false
                if (error) feedback = error
                else {
                    feedback = qsTr("Playing on this phone (Soloist).")
                    app.controller.delayedRefreshPlaybackState()
                }
            })
            return
        }

        // Resolve a fresh Connect device rather than reusing a possibly stale ID.
        app.listening.userSelection()
        var selection = app.listening.serial
        function playOnDevice(fresh) {
            if (selection !== app.listening.serial) { busy = false; return }
            options = Spoken.playbackOptions(fresh, null, resume)
            if (!options) { busy = false; feedback = qsTr("This item is unavailable for playback."); return }
            Spotify.getMyDevices(function(error, data) {
                if (selection !== app.listening.serial) { busy = false; return }
                if (error) {
                    busy = false
                    feedback = qsTr("Could not refresh playback devices.") + " " + errorMessage(error)
                    return
                }
                var device = Spoken.resolveDevice(data && data.devices,
                    app.deviceId.value, app.deviceName.value)
                if (!device) {
                    busy = false
                    feedback = qsTr("No available selected device. Open Devices and select a Spotify Connect device.")
                    return
                }
                options.device_id = device.id
                Spotify.play(options, function(playError) {
                    busy = false
                    if (selection !== app.listening.serial) return
                    if (playError) {
                        feedback = errorMessage(playError) + " " +
                            qsTr("Spotify Web API playback of episodes and chapters is not guaranteed. Choose a compatible device, use Soloist on Jolla, or open this item in Spotify.")
                    } else {
                        if (!app.controller.localSelected && app.deviceName.value === device.name && app.deviceId.value !== device.id) {
                            app.deviceId.value = device.id
                            app.deviceId.sync()
                        }
                        app.listening.armConnectBook(fresh, device.id)
                        feedback = qsTr("Playback requested on your Spotify Connect device.")
                        app.controller.delayedRefreshPlaybackState()
                    }
                })
            })
        }
        if (resume) app.listening.freshResume(item, playOnDevice)
        else playOnDevice(item)
    }

    Connections {
        target: app
        onLibraryChanged: { Spoken.invalidateBookIndex(); if (ready && !detail && savedMode) resetList() }
        onHasValidTokenChanged: {
            if (!ready) return
            resetList()
            if (detail) refreshDetails()
        }
    }

    SilicaListView {
        id: view
        width: parent.width
        height: parent.height - dockSpace
        clip: dockExpanded
        model: results

        PullDownMenu {
            MenuItem {
                text: qsTr("Main menu")
                onClicked: app.openMainMenu()
            }
            MenuItem {
                text: qsTr("Choose playback device")
                onClicked: chooseDevice()
            }
            MenuItem {
                text: qsTr("Refresh")
                onClicked: {
                    resetList()
                    if (detail) refreshDetails()
                }
            }
            MenuItem {
                text: detail && entry.kind === "show" ? qsTr("Unfollow podcast") : qsTr("Remove from library")
                visible: canSave && (!savedKnown || saved)
                enabled: !saveBusy
                onClicked: changeSaved(false)
            }
            MenuItem {
                text: qsTr("Open in Spotify")
                visible: detail
                onClicked: Qt.openUrlExternally(entry.externalUrl)
            }
        }

        header: Column {
            width: view.width
            spacing: Theme.paddingMedium
            PageHeader {
                title: detail ? (entry.kind === "audiobook" ? qsTr("Audiobook") :
                    entry.kind === "show" ? qsTr("Podcast") :
                    entry.kind === "chapter" ? qsTr("Chapter") : qsTr("Episode")) : qsTr("Audiobooks & Podcasts")
                MenuButton { z: 1 }
            }
            Button {
                anchors.horizontalCenter: parent.horizontalCenter
                text: qsTr("Back")
                onClicked: goBack()
            }
            ComboBox {
                visible: !detail
                width: parent.width
                label: qsTr("Content")
                currentIndex: page.kind === "show" ? 1 : page.kind === "episode" ? 2 : 0
                menu: ContextMenu {
                    MenuItem { text: qsTr("Audiobooks") }
                    MenuItem { text: qsTr("Podcasts") }
                    MenuItem { text: qsTr("Episodes") }
                }
                onCurrentIndexChanged: {
                    if (!ready || detail || currentIndex < 0 || currentIndex > 2) return
                    var nextKind = ["audiobook", "show", "episode"][currentIndex] || "audiobook"
                    if (page.kind !== nextKind) {
                        page.kind = nextKind
                        resetList()
                    }
                }
            }
            TextSwitch {
                visible: !detail
                text: qsTr("My saved library")
                checked: page.savedMode
                onCheckedChanged: {
                    if (!ready || detail || savedMode === checked) return
                    savedMode = checked
                    resetList()
                }
            }
            SearchField {
                visible: !detail && !savedMode
                width: parent.width
                placeholderText: qsTr("Search Spotify")
                text: page.submittedQuery
                EnterKey.iconSource: "image://theme/icon-m-search"
                EnterKey.enabled: text.trim().length > 0
                EnterKey.onClicked: {
                    submittedQuery = text.trim()
                    focus = false
                    resetList()
                }
            }
            Button {
                visible: detail && canSave
                anchors.horizontalCenter: parent.horizontalCenter
                text: detail && entry.kind === "show" ? (savedKnown && saved ? qsTr("Following podcast") : qsTr("Follow podcast")) :
                    (savedKnown && saved ? qsTr("Saved to library") : qsTr("Save to library"))
                enabled: !saveBusy && (!savedKnown || !saved) && app.hasValidToken
                onClicked: changeSaved(true)
            }
            Image {
                visible: detail && entry && entry.imageUrl.length > 0
                anchors.horizontalCenter: parent.horizontalCenter
                width: Theme.itemSizeHuge * 2
                height: visible ? width : 0
                asynchronous: true
                fillMode: Image.PreserveAspectFit
                source: detail ? entry.imageUrl : ""
            }
            Label {
                visible: detail
                x: Theme.horizontalPageMargin
                width: parent.width - 2 * x
                text: detail ? entry.title : ""
                textFormat: Text.PlainText
                wrapMode: Text.Wrap
                font.pixelSize: Theme.fontSizeLarge
                color: Theme.highlightColor
            }
            Label {
                visible: detail && entry && (entry.subtitle.length || entry.duration)
                x: Theme.horizontalPageMargin
                width: parent.width - 2 * x
                text: detail ? [entry.subtitle, entry.duration ? Spoken.durationText(entry.duration) : ""].filter(Boolean).join(" · ") : ""
                textFormat: Text.PlainText
                color: Theme.secondaryColor
                wrapMode: Text.Wrap
            }
            Label {
                visible: detail && entry && entry.description.length
                x: Theme.horizontalPageMargin
                width: parent.width - 2 * x
                text: detail ? entry.description : ""
                textFormat: Text.PlainText
                wrapMode: Text.Wrap
                font.pixelSize: Theme.fontSizeSmall
            }
            Button {
                visible: detail && entry.kind === "audiobook" && localPlayback
                anchors.horizontalCenter: parent.horizontalCenter
                enabled: !busy && !app.listening.transitioning && app.hasValidToken
                text: qsTr("Continue audiobook")
                onClicked: {
                    busy = true
                    app.listening.playBook(entry, function(error) {
                        busy = false
                        feedback = error || qsTr("Playing on this phone (Soloist).")
                    })
                }
            }
            Label {
                visible: detail && !isCollection && !detailBusy && app.hasValidToken && (resumeMetadataStatus.length > 0 || (resumeInfo && resumeInfo.resumeSource !== "none"))
                x: Theme.horizontalPageMargin
                width: parent.width - 2*x
                text: resumeStatusText()
                color: Theme.secondaryColor
                font.pixelSize: Theme.fontSizeSmall
                wrapMode: Text.WordWrap
            }
            Button {
                visible: detail && !isCollection
                anchors.horizontalCenter: parent.horizontalCenter
                text: currentLocalItem ?
                    (app.controller.playbackState.is_playing ? qsTr("Pause") : qsTr("Resume")) : localPlayback ?
                    (resumeInfo && resumeInfo.resume > 0 ? qsTr("Resume on Jolla at %1").arg(Spoken.durationText(resumeInfo.resume)) : qsTr("Play on this phone")) :
                    (resumeInfo && resumeInfo.resume > 0 ? qsTr("Resume at %1").arg(Spoken.durationText(resumeInfo.resume)) : qsTr("Play"))
                enabled: app.hasValidToken && detail && entry.playable && !busy && !detailBusy && entry.uri.length > 0
                onClicked: {
                    if (currentLocalItem) app.controller.playPause()
                    else playEntry(true, localPlayback)
                }
            }
            Button {
                visible: detail && !isCollection && localPlayback
                anchors.horizontalCenter: parent.horizontalCenter
                text: qsTr("Add to Hutspot Solo queue")
                enabled: entry.playable
                onClicked: app.listening.enqueue(app.listening.resumeEntry(entry), false)
            }
            SoloistVolume {
                visible: detail && !isCollection && app.controller.localSelected && app.soloist.serviceRunning
            }
            Button {
                visible: currentLocalItem
                anchors.horizontalCenter: parent.horizontalCenter
                text: qsTr("Now playing")
                onClicked: app.showPage("PlayingPage")
            }
            Button {
                visible: detail && !isCollection && resumeInfo && resumeInfo.resume > 0
                anchors.horizontalCenter: parent.horizontalCenter
                text: qsTr("Play from beginning")
                enabled: app.hasValidToken && detail && entry.playable && !busy && !detailBusy
                onClicked: playEntry(false, localPlayback)
            }
            Button {
                visible: detail && !isCollection && localPlayback && !app.controller.localSelected
                anchors.horizontalCenter: parent.horizontalCenter
                text: qsTr("Play on selected Connect device")
                enabled: app.hasValidToken && detail && entry.playable && !busy && !detailBusy && entry.uri.length > 0
                onClicked: playEntry(true, false)
            }
            Label {
                visible: detail && !isCollection && !entry.playable
                x: Theme.horizontalPageMargin
                width: parent.width - 2 * x
                wrapMode: Text.Wrap
                text: qsTr("Not available to play through Spotify Connect.")
            }
            SectionHeader { visible: bookDetail; text: qsTr("Book progress") }
            Label {
                visible: bookDetail
                x: Theme.horizontalPageMargin
                width: parent.width - 2*x
                color: Theme.secondaryColor
                wrapMode: Text.WordWrap
                text: bookSummary.total ? qsTr("%1 of %2 chapters confirmed finished").arg(bookSummary.finished).arg(bookSummary.total) :
                    qsTr("%1 chapters confirmed finished").arg(bookSummary.finished)
            }
            ProgressBar {
                visible: bookDetail && bookSummary.fullDuration && bookSummary.known > 0
                width: parent.width
                minimumValue: 0
                maximumValue: 100
                value: Math.max(0, bookSummary.percent)
                valueText: (bookSummary.exact ? "" : qsTr("At least ")) + Math.max(0, bookSummary.percent) + "%"
            }
            Label {
                visible: bookDetail
                x: Theme.horizontalPageMargin
                width: parent.width - 2*x
                wrapMode: Text.WordWrap
                color: Theme.secondaryColor
                font.pixelSize: Theme.fontSizeSmall
                text: !bookSummary.fullDuration ? qsTr("Load all chapters to calculate total listening progress.") :
                    bookSummary.exact ? qsTr("%1 remaining").arg(Spoken.durationText(bookSummary.remaining)) :
                    qsTr("Some resume positions are unavailable. Up to %1 remaining.").arg(Spoken.durationText(bookSummary.remaining))
            }
            Button {
                visible: bookDetail && more
                anchors.horizontalCenter: parent.horizontalCenter
                enabled: !busy
                text: qsTr("Load remaining chapters")
                onClicked: { remainingPages = 9; loadMore() }
            }
            SearchField {
                visible: episodeList
                width: parent.width
                placeholderText: qsTr("Filter loaded episodes")
                onTextChanged: page.episodeQuery = text
            }
            ComboBox {
                visible: episodeList
                width: parent.width
                label: qsTr("Listening status")
                currentIndex: page.episodeFilter
                menu: ContextMenu {
                    MenuItem { text: qsTr("All episodes") }
                    MenuItem { text: qsTr("In progress") }
                    MenuItem { text: qsTr("Not started") }
                    MenuItem { text: qsTr("Finished") }
                    MenuItem { text: qsTr("Progress unavailable") }
                }
                onCurrentIndexChanged: if (currentIndex >= 0) page.episodeFilter = currentIndex
            }
            ComboBox {
                visible: episodeList
                width: parent.width
                label: qsTr("Episode order")
                currentIndex: page.episodeOrder
                menu: ContextMenu {
                    MenuItem { text: qsTr("Spotify order") }
                    MenuItem { text: qsTr("Newest first") }
                    MenuItem { text: qsTr("Oldest first") }
                }
                onCurrentIndexChanged: if (currentIndex >= 0) page.episodeOrder = currentIndex
            }
            SectionHeader {
                visible: isCollection
                text: detail && entry.kind === "audiobook" ? qsTr("Chapters") : qsTr("Episodes")
            }
            Label {
                visible: feedback.length > 0
                x: Theme.horizontalPageMargin
                width: parent.width - 2 * x
                color: Theme.secondaryColor
                text: feedback
                textFormat: Text.PlainText
                wrapMode: Text.Wrap
            }
            BusyIndicator {
                anchors.horizontalCenter: parent.horizontalCenter
                size: BusyIndicatorSize.Medium
                running: busy || detailBusy || saveBusy
                visible: running
            }
        }

        delegate: ListItem {
            width: view.width
            contentHeight: Theme.itemSizeLarge
            Image {
                id: coverArt
                x: Theme.horizontalPageMargin
                width: Theme.itemSizeMedium
                height: width
                anchors.verticalCenter: parent.verticalCenter
                source: artwork
                fillMode: Image.PreserveAspectFit
                asynchronous: true
            }
            Column {
                anchors.left: coverArt.right
                anchors.leftMargin: Theme.paddingMedium
                anchors.right: parent.right
                anchors.rightMargin: Theme.horizontalPageMargin
                anchors.verticalCenter: parent.verticalCenter
                Label {
                    width: parent.width
                    text: heading
                    textFormat: Text.PlainText
                    truncationMode: TruncationMode.Fade
                }
                Label {
                    width: parent.width
                    text: [chapterLabel, subheading, durationLabel, positionLabel].filter(Boolean).join(" · ")
                    textFormat: Text.PlainText
                    color: Theme.secondaryColor
                    font.pixelSize: Theme.fontSizeSmall
                    truncationMode: TruncationMode.Fade
                }
            }
            menu: ContextMenu {
                MenuItem {
                    text: qsTr("Play next")
                    visible: detail && isCollection
                    onClicked: app.listening.enqueue(JSON.parse(payload), true)
                }
                MenuItem {
                    text: qsTr("Add to Hutspot Solo queue")
                    visible: detail && isCollection
                    onClicked: app.listening.enqueue(JSON.parse(payload), false)
                }
            }
            onClicked: app.pushPage(Util.HutspotPage.SpokenAudio, {entry: JSON.parse(payload)})
        }

        footer: Item {
            width: view.width
            height: more ? Theme.itemSizeLarge : 0
            Button {
                anchors.centerIn: parent
                visible: more
                enabled: !busy
                text: qsTr("Load more")
                onClicked: loadMore()
            }
        }
        VerticalScrollDecorator {}
    }
    onStatusChanged: {
        if (status === PageStatus.Activating) {
            app.dockedPanel.registerListView(view)
            if (ready && detail) { refreshDetails(); if (isCollection && loadedEntries.length) rebuildRows() }
            else if (ready && savedMode) resetList()
        } else if (status === PageStatus.Deactivating) app.dockedPanel.unregisterListView(view)
    }
    Component.onCompleted: {
        ready = true
        resetList()
        if (detail) refreshDetails()
    }
}

