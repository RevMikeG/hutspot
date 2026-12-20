/** App-wide listening progress, sequencing and sleep timer. License: MIT */
import QtQuick 2.0
import Sailfish.Silica 1.0
import org.nemomobile.configuration 1.0
import "../ListeningState.js" as Listen
import "../SpokenAudio.js" as Spoken
import "../SoloistState.js" as Local
import "../Spotify.js" as Spotify

Item {
    id: root
    property string account: app.id || ""
    property var records: ({})
    property var pendingQueue: []
    property var lastSample: null
    property var activeEntry: null
    property var resumeGuard: null
    property bool transitioning: false
    property bool userPaused: false
    property double suppressedUntil: 0
    property double lastWrite: 0
    property int serial: 0
    property double sleepDeadline: 0
    property int sleepSeconds: 0
    property string sleepTarget: ""
    property string sleepEndUri: ""
    readonly property bool sleepActive: sleepDeadline > 0 || sleepEndUri !== ""
    readonly property bool canSleepAtEnd: !transitioning && !app.soloist.spokenCallback && app.controller.localSelected &&
        !!app.controller.localSnapshot && !!app.controller.currentItem &&
        /^spotify:(episode|chapter):/.test(app.controller.currentItem.uri || "") &&
        Number(app.controller.currentItem.duration_ms) > 0

    ConfigurationValue {
        id: queueConfig
        key: "/hutspot/listening-queue-v1"
        defaultValue: "{}"
    }
    function allQueues() {
        try { return JSON.parse(String(queueConfig.value)) || {} } catch(e) { return {} }
    }
    function persistQueue() {
        if (!account) return
        var all = allQueues()
        all["user:" + account] = pendingQueue
        queueConfig.value = JSON.stringify(all)
        queueConfig.sync()
    }

    ConfigurationValue {
        id: progressConfig
        key: "/hutspot/listening-progress-v1"
        defaultValue: "{}"
    }
    function allRecords() {
        try { return JSON.parse(String(progressConfig.value)) || {} } catch(e) { return {} }
    }
    function loadAccount() {
        records = account ? (allRecords()["user:" + account] || {}) : {}
        activeEntry = null
        lastSample = null
        resumeGuard = null
        pendingQueue = account ? Listen.restoreQueue(allQueues()["user:" + account]) : []
        cancelSleep()
        serial++
        transitioning = false
    }
    // Explicit account disconnection removes all app-local listening data,
    // including old accounts whose IDs may no longer be available.
    function clearStoredListeningData() {
        cancelSleep()
        ++serial
        transitioning = false
        activeEntry = null
        lastSample = null
        resumeGuard = null
        records = {}
        pendingQueue = []
        progressConfig.value = "{}"
        progressConfig.sync()
        queueConfig.value = "{}"
        queueConfig.sync()
    }
    onAccountChanged: loadAccount()
    Component.onCompleted: loadAccount()

    function flush() {
        if (!account) return
        var all = allRecords()
        all["user:" + account] = records
        progressConfig.value = JSON.stringify(all)
        progressConfig.sync()
        lastWrite = Date.now()
    }
    function save(entry, position, completed, immediate) {
        if (!account || !Listen.isSpoken(entry)) return
        if (!completed && resumeGuard && resumeGuard.uri === entry.uri) {
            if (position < resumeGuard.position - 3500) return
            resumeGuard = null
        }
        var previous = records[entry.uri]
        if (previous && previous.completed && !completed &&
                ((entry.duration && position >= entry.duration - 250) || (position < 1500 && !immediate))) return
        records = Listen.record(records, entry, position, completed, Date.now())
        if (immediate || Date.now() - lastWrite > 5000) flush()
    }
    function resumeEntry(entry) { return Listen.resume(entry, records) }
    function resumeBookRecord(id) { return Listen.lastForBook(records, id) }
    function recentEntries() { return Listen.recent(records) }

    function saveCurrent() {
        if (lastSample && activeEntry && activeEntry.uri === lastSample.uri && !transitioning)
            save(activeEntry, lastSample.position, false, true)
        else flush()
    }
    function userSelection() {
        if (sleepEndUri) cancelSleep()
        saveCurrent()
        ++serial
        if (app.soloist.spokenCallback) app.soloist.finishSpoken(qsTr("Playback cancelled."))
        transitioning = false
        userPaused = false
        suppressedUntil = Date.now() + 8000
        lastSample = null
        activeEntry = null
        resumeGuard = null
    }
    function userSeek() {
        resumeGuard = null
        // Re-establish the sample only after the receiver confirms the seek.
        // Do not suppress a genuinely finished chapter after a near-end seek.
        lastSample = null
    }
    function pauseRequested() {
        saveCurrent()
        userPaused = true
        suppressedUntil = Date.now() + 8000
        // Cancel a pending chapter lookup rather than start after a pause.
        if (transitioning) { ++serial; transitioning = false }
    }
    function resumeRequested() {
        userPaused = false
        suppressedUntil = Date.now() + 3000
    }

    function parentOf(entry) {
        return {itemId: entry.parentId, kind: entry.parentKind, title: entry.parentTitle || entry.subtitle,
                imageUrl: entry.parentImage || entry.imageUrl}
    }

    function fetchChapter(book, index, callback) {
        if (!book || !book.itemId || index < 0 || !app.hasValidToken) {
            callback(qsTr("Couldn't find the next audiobook chapter."), null)
            return
        }
        Spotify.getSpokenChildren("audiobook", book.itemId, {limit: 1, offset: index}, function(error, data) {
            if (error || !data || !Array.isArray(data.items)) { callback(qsTr("Couldn't load audiobook chapters."), null); return }
            if (!data.items.length) { callback(null, null); return }
            var chapter = Spoken.normalize(data.items[0], "chapter")
            if (!chapter || !chapter.playable) { callback(qsTr("This chapter is not available."), null); return }
            callback(null, Listen.withParent(chapter, book, index))
        })
    }
    // Consult the current chapter list before using any locally remembered
    // chapter. A partially played Spotify chapter wins over an older local
    // bookmark, even if the listener skipped some earlier chapters.
    function firstUnfinished(book, offset, first, anyMetadata, callback) {
        Spotify.getSpokenChildren("audiobook", book.itemId, {limit: 20, offset: offset}, function(error, data) {
            if (error || !data || !Array.isArray(data.items)) { callback(qsTr("Couldn't load audiobook chapters."), null, anyMetadata); return }
            for (var i = 0; i < data.items.length; ++i) {
                var raw = Spoken.normalize(data.items[i], "chapter")
                if (!raw) continue
                var entry = Listen.withParent(raw, book, offset + i)
                if (entry.resumeKnown) anyMetadata = true
                // A real partial resume_point identifies the chapter currently
                // in progress. Ignore locally cached positions during this scan.
                if (entry.resumeKnown && !entry.completed && entry.resume > 0) {
                    if (!entry.playable) callback(qsTr("This chapter is not available."), null, true)
                    else callback(null, entry, true)
                    return
                }
                if ((!entry.resumeKnown || !entry.completed) && (!first || (!first.resumeKnown && entry.resumeKnown))) first = entry
            }
            if (data.next && data.items.length && offset < 2000)
                firstUnfinished(book, offset + data.items.length, first, anyMetadata, callback)
            else callback(null, first, anyMetadata)
        })
    }

    function playBook(book, callback) {
        if (transitioning) { callback(qsTr("Playback is busy.")); return }
        userSelection()
        transitioning = true
        var token = serial
        function ready(error, entry) {
            if (token !== serial) { callback(qsTr("Playback cancelled.")); return }
            transitioning = false
            if (error) callback(error)
            else if (!entry) callback(qsTr("All chapters are finished. Choose a chapter to listen again."))
            else if (entry.playable === false) callback(qsTr("This chapter is not available."))
            else playSpoken(entry, true, callback)
        }
        firstUnfinished(book, 0, null, false, function(error, entry, anyMetadata) {
            if (token !== serial) { callback(qsTr("Playback cancelled.")); return }
            // Spotify metadata is authoritative. Use the last local chapter
            // ONLY if Spotify did not provide resume metadata in the list.
            if (!anyMetadata) {
                var record = resumeBookRecord(book.itemId)
                if (record && !record.completed) { ready(null, record.entry); return }
                if (record && record.entry.chapterIndex >= 0) {
                    fetchChapter(book, record.entry.chapterIndex + 1, ready)
                    return
                }
            }
            ready(error, entry)
        })
    }

    function freshResume(entry, callback) {
        if (!app.hasValidToken || !entry.itemId) { callback(resumeEntry(entry)); return }
        Spotify.getSpokenDetails(entry.kind, entry.itemId, function(error, raw) {
            var fresh = !error && raw ? Spoken.normalize(raw, entry.kind) : null
            callback(resumeEntry(Listen.refreshed(entry, fresh)))
        })
    }

    function playSpoken(entry, resume, callback) {
        if (transitioning || app.soloist.spokenCallback) { callback(qsTr("Playback is busy.")); return }
        if (!Listen.isSpoken(entry) || entry.playable === false) { callback(qsTr("Item unavailable.")); return }
        if (sleepEndUri) cancelSleep()
        saveCurrent()
        ++serial
        var token = serial
        transitioning = true
        userPaused = false
        lastSample = null

        function begin(item) {
            if (token !== serial) { callback(qsTr("Playback cancelled.")); return }
            if (item.playable === false) { transitioning = false; callback(qsTr("Item unavailable.")); return }
            var position = resume ? item.resume : 0
            resumeGuard = position > 3500 ? {uri:item.uri, position:position} : null
            app.soloist.playSpoken(item.uri, position || 0, function(error) {
                if (token !== serial) { callback(qsTr("Playback cancelled.")); return }
                transitioning = false
                if (!error) {
                    resumeGuard = null
                    activeEntry = item
                    app.controller.selectLocalPlayback(item)
                    save(item, position || 0, false, true)
                    suppressedUntil = Date.now() + 2000
                    if (app.soloist.snapshot) observe(app.soloist.snapshot)
                }
                callback(error || null)
            })
        }
        // Refresh immediately before playing. In particular, a valid Spotify
        // resume_position_ms of 0 must not be overwritten by a local bookmark.
        if (resume) freshResume(entry, begin)
        else begin(entry)
    }

    function snapshotEntry(state) {
        var uri = state.item && state.item.uri
        if (!uri || !/^spotify:(episode|chapter):/.test(uri)) return null
        if (activeEntry && activeEntry.uri === uri) return activeEntry
        var saved = records[uri]
        if (saved && saved.entry) return saved.entry
        var selected = app.controller.selectedSpokenEntry
        if (selected && selected.uri === uri && Listen.isSpoken(selected)) return selected
        var converted = Local.convert(state, null, null, null)
        if (!converted || !converted.item) return null
        var entry = Spoken.normalize(converted.item, converted.item.type === "chapter" ? "chapter" : "episode")
        // A real audiobook parent from the receiver can help restore chapter metadata.
        var parent = state.item.decorations && state.item.decorations.parent
        var p = parent && parent.entity
        if (entry && p && /^spotify:audiobook:/.test(p.uri || "")) {
            entry.kind = "chapter"
            entry.parentKind = "audiobook"
            entry.parentId = p.uri.split(":").pop()
            entry.parentTitle = Local.entityName(p)
        }
        return entry
    }

    function observe(state) {
        if (!state || transitioning || app.soloist.spokenCallback || !app.controller.localSelected) return
        var now = Date.now()
        var uri = state.item && state.item.uri || ""
        var duration = state.item && state.item.decorations && state.item.decorations.playback &&
            Number(state.item.decorations.playback.duration_ms) || 0
        var entry = snapshotEntry(state)
        if (!duration && entry) duration = entry.duration
        if (!duration && app.controller.playbackState.item && app.controller.playbackState.item.uri === uri)
            duration = Number(app.controller.playbackState.item.duration_ms) || 0
        var sample = {uri: uri, status: state.is_active ? state.status : "idle",
            duration: duration, position: Local.positionAt(state, duration, now), time: now}
        var pending = app.controller.pendingLocalSeek
        if (pending && pending.uri === uri &&
                Local.reconcileSeek(pending, uri, sample.position, now, state.position).pending) {
            lastSample = null
            return
        }
        var older = lastSample
        if (older && older.uri === sample.uri && older.status === "paused" && sample.status === "playing")
            userPaused = false
        var finished = Listen.ended(older, sample, now, userPaused || now < suppressedUntil)
        var oldEntry = activeEntry
        if (finished && oldEntry && older.uri === oldEntry.uri) save(oldEntry, older.duration, true, true)
        lastSample = sample
        activeEntry = entry
        if (entry && state.is_active && (state.status === "playing" || state.status === "paused") &&
            !(finished && older.uri === sample.uri)) {
            var seek = app.controller.pendingLocalSeek
            if (!seek || seek.uri !== uri || Math.abs(seek.position - sample.position) < 3000)
                save(entry, sample.position, false, state.status === "paused" && (!older || older.status !== "paused"))
        }
        // Stop at the confirmed boundary before any managed queue or book
        // advancement. A manual change or receiver transfer disarms this timer.
        if (sleepEndUri) {
            if (finished && older.uri === sleepEndUri) {
                cancelSleep()
                lastSample = null
                app.controller.pause()
                return
            }
            if (uri && uri !== sleepEndUri) cancelSleep()
        }
        // If the receiver already started another audiobook chapter, never
        // restart it. Only intervene for a natural transition and a pending
        // Hutspot item, or when a stand-alone audiobook chapter ended.
        if (finished && pendingQueue.length) {
            lastSample = null
            if (advanceQueue()) return
        }
        if (finished && oldEntry && oldEntry.parentKind === "audiobook" && oldEntry.chapterIndex >= 0) {
            lastSample = null
            nextChapter(oldEntry, false, sample)
        }
    }

    // Podcast episode navigation follows Spotify's displayed show order.
    // Search/direct selections may not know their index; locate by id first.
    function findEpisodeIndex(entry, offset, token, callback) {
        Spotify.getSpokenChildren("show", entry.parentId, {limit:50, offset:offset}, function(error, data) {
            if (token !== serial) return
            if (error || !data || !Array.isArray(data.items)) { callback(qsTr("Couldn't load podcast episodes."), -1); return }
            for (var i = 0; i < data.items.length; ++i) {
                if (data.items[i] && data.items[i].id === entry.itemId) { callback(null, offset + i); return }
            }
            if (data.next && data.items.length && offset < 2000)
                findEpisodeIndex(entry, offset + data.items.length, token, callback)
            else callback(qsTr("Couldn't locate this episode in its show."), -1)
        })
    }
    function navigateSpoken(direction) {
        var entry = activeEntry
        if (!app.controller.localSelected || !entry || !entry.parentId ||
                (entry.parentKind !== "audiobook" && entry.parentKind !== "show")) return false
        if (app.controller.currentItem && app.controller.currentItem.uri !== entry.uri) return false
        if (transitioning || app.soloist.spokenCallback) return true
        if (!app.hasValidToken) { app.showErrorMessage(null, qsTr("Sign in to navigate spoken audio.")); return true }
        if (entry.parentKind === "audiobook" && !(entry.chapterIndex >= 0)) return false
        userSelection()
        var token = serial
        transitioning = true
        function ready(error, item) {
            if (token !== serial) return
            transitioning = false
            if (error) app.showErrorMessage(null, error)
            else if (!item) app.showErrorMessage(null, qsTr("There is no further item in this direction."))
            else if (!userPaused && app.controller.localSelected)
                playSpoken(item, true, function(err) { if (err) app.showErrorMessage(null, err) })
        }
        function fetch(index) {
            if (token !== serial) return
            var target = index + direction
            if (target < 0) { ready(null, null); return }
            if (entry.parentKind === "audiobook") { fetchChapter(parentOf(entry), target, ready); return }
            Spotify.getSpokenChildren("show", entry.parentId, {limit:1, offset:target}, function(error, data) {
                if (error || !data || !Array.isArray(data.items)) { ready(qsTr("Couldn't load podcast episodes."), null); return }
                if (!data.items.length) { ready(null, null); return }
                var episode = Spoken.normalize(data.items[0], "episode")
                if (!episode || !episode.playable) { ready(qsTr("Episode unavailable."), null); return }
                ready(null, Listen.withParent(episode, parentOf(entry), target))
            })
        }
        function locate() {
            findEpisodeIndex(entry, 0, token, function(error, index) {
                if (error) ready(error, null)
                else fetch(index)
            })
        }
        if (entry.parentKind === "audiobook") fetch(entry.chapterIndex)
        else if (entry.chapterIndex >= 0) {
            // New podcast releases can shift cached list offsets. Verify that
            // the selected episode is still at its remembered position.
            Spotify.getSpokenChildren("show", entry.parentId,
                    {limit:1, offset:entry.chapterIndex}, function(error, data) {
                if (token !== serial) return
                if (!error && data && data.items && data.items[0] && data.items[0].id === entry.itemId)
                    fetch(entry.chapterIndex)
                else locate()
            })
        } else locate()
        return true
    }

    function nextChapter(entry, explicit, transitionSample) {
        if (!entry || entry.parentKind !== "audiobook" || entry.chapterIndex < 0 || transitioning) return false
        if (explicit) saveCurrent()
        var token = ++serial
        transitioning = true
        fetchChapter(parentOf(entry), entry.chapterIndex + 1, function(error, next) {
            if (token !== serial) return
            transitioning = false
            if (error) app.showErrorMessage(null, error)
            else if (next && !userPaused && app.controller.localSelected) {
                var current = app.soloist.snapshot
                if (!explicit && current && current.item && current.item.uri === next.uri && current.status === "playing") {
                    activeEntry = next
                    app.controller.selectLocalPlayback(next)
                    observe(current)
                } else if (!explicit && transitionSample && transitionSample.status === "playing" &&
                            current && current.item && current.item.uri !== transitionSample.uri) {
                    // A further external change happened while fetching chapter metadata.
                    return
                } else playSpoken(next, true, function(err) { if (err) app.showErrorMessage(null, err) })
            }
            else if (!next) {
                if (!explicit) {
                    var completed = Listen.copy(entry)
                    completed.bookFinished = true
                    save(completed, entry.duration, true, true)
                } else app.showErrorMessage(null, qsTr("This is the final chapter."))
            }
        })
        return true
    }

    function enqueue(entry, front) {
        var old = pendingQueue
        pendingQueue = Listen.queueAdd(old, entry, front)
        if (old === pendingQueue) app.showErrorMessage(null, qsTr("This item cannot be queued, or the queue is full."))
        else { persistQueue(); app.showErrorMessage(null, front ? qsTr("Added to play next") : qsTr("Added to Hutspot Solo queue")) }
    }
    function removeQueue(index) {
        if (index < 0 || index >= pendingQueue.length) return
        var list = pendingQueue.slice()
        list.splice(index, 1)
        pendingQueue = list
        persistQueue()
    }
    function moveQueue(from, to) { pendingQueue = Listen.queueMove(pendingQueue, from, to); persistQueue() }
    function clearQueue() { pendingQueue = []; persistQueue() }

    function advanceQueue() {
        if (!pendingQueue.length || transitioning || !app.useSoloist || !app.soloist.serviceRunning) return false
        var item = pendingQueue[0]
        // Consume only after playback has been accepted/confirmed. Errors leave
        // the item in the queue for the user to retry or remove.
        function done(error) {
            if (error) app.showErrorMessage(null, error)
            else {
                var i = pendingQueue.indexOf(item)
                if (i !== -1) removeQueue(i)
            }
        }
        if (Listen.isSpoken(item)) playSpoken(item, true, done)
        else {
            userSelection()
            var token = serial
            transitioning = true
            app.soloist.control(["play", item.uri], function(error) {
                if (token !== serial) return
                transitioning = false
                if (!error) {
                    app.controller.selectLocalPlayback(null)
                    app.controller.delayedRefreshPlaybackState()
                }
                done(error)
            })
        }
        return true
    }

    function nextRequested() {
        if (transitioning || app.soloist.spokenCallback) return true
        userPaused = false
        if (advanceQueue()) return true
        if (navigateSpoken(1)) return true
        userSelection()
        return false
    }

    function startSleep(minutes) {
        cancelSleep()
        sleepDeadline = Date.now() + minutes * 60000
        sleepSeconds = minutes * 60
        sleepTarget = app.controller.localSelected ? "local" : app.controller.getDeviceId()
    }
    function startSleepAtEnd() {
        if (!canSleepAtEnd) return
        cancelSleep()
        sleepEndUri = app.controller.currentItem.uri
        sleepTarget = "local"
    }
    function cancelSleep() { sleepDeadline = 0; sleepSeconds = 0; sleepTarget = ""; sleepEndUri = "" }
    Timer {
        interval: 1000
        repeat: true
        running: root.sleepDeadline > 0
        onTriggered: {
            root.sleepSeconds = Math.max(0, Math.ceil((root.sleepDeadline - Date.now()) / 1000))
            if (root.sleepSeconds <= 0) {
                var target = app.controller.localSelected ? "local" : app.controller.getDeviceId()
                var same = target && target === root.sleepTarget
                root.cancelSleep()
                if (same) app.controller.pause()
            }
        }
    }
    Connections {
        target: app.soloist
        onSnapshotChanged: if (app.soloist.snapshot) root.observe(app.soloist.snapshot)
        onServiceRunningChanged: if (!app.soloist.serviceRunning) { root.saveCurrent(); root.lastSample = null; root.activeEntry = null; if (root.sleepEndUri) root.cancelSleep() }
    }
    Connections {
        target: app.controller
        onLocalSelectedChanged: if (!app.controller.localSelected && root.sleepEndUri) root.cancelSleep()
    }
    Connections {
        target: Qt.application
        onActiveChanged: if (!Qt.application.active) root.saveCurrent()
    }
    Component.onDestruction: flush()
}
