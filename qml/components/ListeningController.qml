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
    property var lastPlayingSample: null
    property var lastPlayingEntry: null
    readonly property bool nearSpokenEnd: !!lastPlayingEntry && !!lastPlayingSample &&
        lastPlayingSample.duration > 0 && lastPlayingSample.duration - lastPlayingSample.position <= 10000
    property var activeEntry: null
    property var resumeGuard: null
    property var connectBook: null
    property var connectLast: null
    property var connectState: null
    property var connectSeek: null
    readonly property bool nearConnectEnd: !!connectLast && connectLast.duration > 0 &&
        connectLast.duration - connectLast.position <= 10000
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
        clearConnectBook()
        activeEntry = null
        lastSample = null
        clearCompletionAnchor()
        resumeGuard = null
        pendingQueue = account ? Listen.restoreQueue(allQueues()["user:" + account]) : []
        cancelSleep()
        serial++
        transitioning = false
        if (app.soloist && app.soloist.spokenCallback) app.soloist.finishSpoken(qsTr("Playback cancelled."))
    }
    // Explicit account disconnection removes all app-local listening data,
    // including old accounts whose IDs may no longer be available.
    function clearStoredListeningData() {
        cancelSleep()
        ++serial
        transitioning = false
        if (app.soloist && app.soloist.spokenCallback) app.soloist.finishSpoken(qsTr("Playback cancelled."))
        clearConnectBook()
        activeEntry = null
        lastSample = null
        clearCompletionAnchor()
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

    function clearCompletionAnchor() { lastPlayingSample = null; lastPlayingEntry = null }

    function saveCurrent() {
        if (lastSample && activeEntry && activeEntry.uri === lastSample.uri && !transitioning)
            save(activeEntry, lastSample.position, false, true)
        else flush()
    }
    function userSelection() {
        if (sleepEndUri) cancelSleep()
        saveCurrent()
        ++serial
        clearConnectBook()
        if (app.soloist && app.soloist.spokenCallback) app.soloist.finishSpoken(qsTr("Playback cancelled."))
        transitioning = false
        userPaused = false
        suppressedUntil = Date.now() + 8000
        lastSample = null
        clearCompletionAnchor()
        activeEntry = null
        resumeGuard = null
    }
    function userSeek() {
        resumeGuard = null
        // Re-establish the sample only after the receiver confirms the seek.
        // Do not suppress a genuinely finished chapter after a near-end seek.
        lastSample = null
        clearCompletionAnchor()
        connectLast = null
        if (transitioning) {
            ++serial
            transitioning = false
            clearConnectBook()
            if (app.soloist && app.soloist.spokenCallback) app.soloist.finishSpoken(qsTr("Playback cancelled."))
        }
    }
    function pauseRequested() {
        saveCurrent()
        userPaused = true
        clearCompletionAnchor()
        suppressedUntil = Date.now() + 8000
        // Cancel a pending chapter lookup rather than start after a pause.
        connectLast = null
        connectSeek = null
        if (transitioning) {
            ++serial
            transitioning = false
            clearConnectBook()
            if (app.soloist && app.soloist.spokenCallback) app.soloist.finishSpoken(qsTr("Playback paused."))
        }
    }
    function resumeRequested() {
        userPaused = false
        suppressedUntil = Date.now() + 3000
    }

    function parentOf(entry) {
        return {itemId: entry.parentId, kind: entry.parentKind, playbackUri: entry.parentPlaybackUri || "", title: entry.parentTitle || entry.subtitle,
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
            var chapter = Spoken.forCategory(data.items[0], "chapter", account)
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
                var raw = Spoken.forCategory(data.items[i], "chapter", account)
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
                if (record && !record.completed) { ready(null, Listen.withParent(record.entry, book, record.entry.chapterIndex)); return }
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

    function playSpoken(entry, resume, callback, navigation) {
        if (transitioning || app.soloist.spokenCallback) { callback(qsTr("Playback is busy.")); return }
        if (!Listen.isSpoken(entry) || entry.playable === false) { callback(qsTr("Item unavailable.")); return }
        if (sleepEndUri) cancelSleep()
        saveCurrent()
        clearConnectBook()
        ++serial
        var token = serial
        transitioning = true
        userPaused = false
        lastSample = null
        clearCompletionAnchor()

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
                    suppressedUntil = 0
                    if (app.soloist.snapshot) observe(app.soloist.snapshot)
                }
                callback(error || null)
            }, Spoken.chapterBookUri(item), navigation)
        }
        // Refresh immediately before playing. In particular, a valid Spotify
        // resume_position_ms of 0 must not be overwritten by a local bookmark.
        if (resume) freshResume(entry, begin)
        else begin(entry)
    }


    // Connect receivers are separate from the locally managed Soloist. A
    // chapter started here (or a known chapter transferred to this receiver)
    // is followed on the confirmed device only, never on a different device.
    function clearConnectBook() {
        connectBook = null
        connectLast = null
        connectState = null
        connectSeek = null
    }

    function armConnectBook(entry, deviceId) {
        clearConnectBook()
        if (!entry || entry.parentKind !== "audiobook" || !deviceId || deviceId === "-1") return
        connectBook = {entry:entry, deviceId:deviceId, confirmed:false, started:Date.now()}
        userPaused = false
        suppressedUntil = 0
    }

    function connectReceiverMatches(id) {
        return !app.accountDisconnected && !app.controller.localSelected && !app.soloist.activationBusy && !!id &&
            (!app.deviceId.value || app.deviceId.value === "-1" || app.deviceId.value === id)
    }

    function rememberConnectSeek(uri, position) {
        if (transitioning && connectBook) { ++serial; transitioning = false; clearConnectBook(); return }
        connectLast = null
        connectSeek = connectBook && Listen.sameSpokenItem(connectBook.entry.uri, uri) ?
            {uri:uri, position:position, until:Date.now()+12000} : null
    }

    function observeConnect(state) {
        if (app.controller.localSelected || app.accountDisconnected) { clearConnectBook(); return }
        var now = Date.now()
        var item = state && state.item
        var device = state && state.device
        // A no-content response alone cannot prove completion. Verify that
        // our receiver is still active before interpreting a near-end gap.
        if (!state && connectBook && connectLast && !transitioning &&
                connectLast.duration-connectLast.position <= 10000 &&
                !userPaused && now >= suppressedUntil) {
            var sessionId = connectBook.deviceId
            var token = serial
            Spotify.getMyDevices(function(error,data) {
                if (token !== serial || !connectBook || connectBook.deviceId !== sessionId ||
                        !connectReceiverMatches(sessionId) || error || !data || !Array.isArray(data.devices)) return
                for (var i=0; i<data.devices.length; i++)
                    if (data.devices[i].id === sessionId && data.devices[i].is_active) {
                        observeConnect({device:data.devices[i],item:null,is_playing:false,progress_ms:0})
                        return
                    }
                clearConnectBook()
            })
            return
        }
        if (!device || !device.is_active || !connectReceiverMatches(device.id)) {
            clearConnectBook()
            return
        }
        var previousState = connectState
        connectState = state
        if (transitioning) return
        if (connectBook && connectBook.deviceId !== device.id) clearConnectBook()
        if (!connectBook) {
            if (now < suppressedUntil || userPaused || !item || !item.uri) return
            var known = records[item.uri] && records[item.uri].entry
            if (!known && item.uri.indexOf("spotify:episode:") === 0) {
                var alias = "spotify:chapter:" + item.uri.split(":").pop()
                known = records[alias] && records[alias].entry
            }
            if (!known && item.uri.indexOf("spotify:chapter:") === 0) {
                var episode = "spotify:episode:" + item.uri.split(":").pop()
                known = records[episode] && records[episode].entry
            }
            if (!known || known.parentKind !== "audiobook") return
            armConnectBook(known, device.id)
            connectState = state
        }
        var session = connectBook
        var entry = session.entry
        var sample = Listen.connectSample(state, entry.duration, now)
        if (!sample) return
        var same = Listen.sameSpokenItem(sample.uri, entry.uri)
        if (same) {
            sample.uri = entry.uri
            sample.duration = Number(item.duration_ms) || entry.duration
            if (!session.confirmed) {
                connectBook = {entry:entry, deviceId:device.id, confirmed:true, started:session.started}
                session = connectBook
            }
        } else if (!session.confirmed) {
            if (now - session.started > 15000) clearConnectBook()
            return
        }
        if (connectSeek) {
            if (same && Math.abs(sample.position-connectSeek.position) <= 3000) connectSeek = null
            else if (now >= connectSeek.until) { clearConnectBook(); return }
            else return
        }
        // Repeat-one intentionally keeps the current item. A user pause,
        // manual skip, or receiver transfer must not schedule another chapter.
        var previous = connectLast
        var finished = Listen.automaticBoundary(previous,sample,now,
            userPaused || now < suppressedUntil || sample.repeat === "track" ||
            (previous && previous.repeat === "track"))
        if (finished) {
            save(entry, previous.duration, true, true)
            connectLast = null
            advanceConnectChapter(entry, device.id, sample)
        } else if (same) {
            save(entry,sample.position,false,sample.status === "paused" && (!previousState || previousState.is_playing))
            connectLast = sample.status === "playing" ? sample : null
            if (sample.status === "playing") userPaused = false
        } else clearConnectBook()
    }

    function advanceConnectChapter(entry, deviceId, boundary) {
        if (transitioning || !connectReceiverMatches(deviceId)) return
        var token = ++serial
        transitioning = true
        function allowed() {
            return token === serial && !userPaused && connectBook &&
                connectBook.deviceId === deviceId && connectReceiverMatches(deviceId) &&
                connectState && connectState.device && connectState.device.is_active &&
                connectState.device.id === deviceId
        }
        function finish(error) {
            if (token !== serial) return
            transitioning = false
            if (error) app.showErrorMessage(null,error)
            clearConnectBook()
        }
        locateBookChapter(entry,token,function(error,resolved) {
            if (!allowed()) { finish(null); return }
            if (error || !resolved) { finish(error || qsTr("Couldn't find the next chapter.")); return }
            fetchChapter(parentOf(resolved),resolved.chapterIndex+1,function(err,next) {
                if (!allowed()) { finish(null); return }
                if (err || !next) { finish(err); return }
                var actual = connectState.item && connectState.item.uri || ""
                if (Listen.sameSpokenItem(actual,next.uri) && connectState.is_playing) {
                    transitioning = false
                    armConnectBook(next,deviceId)
                    return
                }
                // The native queue may have started a podcast automatically
                // at the observed boundary. Do not override a later selection.
                if (!Listen.boundaryAllowsItem(boundary,actual,entry.uri,Number(connectState.progress_ms)||0,Date.now())) { finish(null); return }
                freshResume(next,function(fresh) {
                    if (!allowed()) { finish(null); return }
                    var current = connectState.item && connectState.item.uri || ""
                    if (Listen.sameSpokenItem(current,next.uri) && connectState.is_playing) {
                        transitioning = false
                        armConnectBook(next,deviceId)
                        return
                    }
                    if (!Listen.boundaryAllowsItem(boundary,current,entry.uri,Number(connectState.progress_ms)||0,Date.now()) || fresh.playable === false) { finish(null); return }
                    var options = Spoken.playbackOptions(fresh,deviceId,true)
                    if (!options) { finish(qsTr("This chapter is not available.")); return }
                    Spotify.play(options,function(playError) {
                        if (token !== serial) return
                        if (playError) { finish(qsTr("Couldn't play the next audiobook chapter on the selected Connect device.")); return }
                        if (!allowed()) { finish(null); return }
                        transitioning = false
                        armConnectBook(fresh,deviceId)
                        save(fresh,fresh.resume || 0,false,true)
                        app.controller.delayedRefreshPlaybackState()
                    })
                })
            })
        })
    }

    function snapshotEntry(state) {
        var uri = state.item && state.item.uri
        if (!uri || !/^spotify:(episode|chapter):/.test(uri)) return null
        if (activeEntry && Listen.sameSpokenItem(activeEntry.uri, uri) && activeEntry.parentId) return activeEntry
        var otherUri = /^spotify:episode:/.test(uri) ? uri.replace("spotify:episode:","spotify:chapter:") :
            uri.replace("spotify:chapter:","spotify:episode:")
        var saved = records[uri] || records[otherUri]
        var selected = app.controller.selectedSpokenEntry
        if (selected && Listen.sameSpokenItem(selected.uri, uri) && Listen.isSpoken(selected) &&
                (selected.parentId || !saved || !saved.entry)) return selected
        if (saved && saved.entry && saved.entry.parentId) return saved.entry
        var converted = Local.convert(state, null, null, null)
        if (!converted || !converted.item) return null
        var entry = Spoken.normalize(converted.item, converted.item.type === "chapter" || /^spotify:chapter:/.test(uri) ? "chapter" : "episode")
        if (entry && /^spotify:chapter:/.test(uri)) entry.kind = "chapter"
        // A real audiobook parent from the receiver can help restore chapter metadata.
        var parent = state.item.decorations && state.item.decorations.parent
        var p = parent && parent.entity
        var book = p && /^spotify:audiobook:/.test(p.uri || "") ? p :
            state.context && /^spotify:audiobook:/.test(state.context.uri || "") ? state.context : null
        var known = activeEntry || lastPlayingEntry || selected
        var knownUri = Spoken.chapterBookUri(known)
        if (entry && knownUri && Spoken.matchesBookContext(state, knownUri)) {
            entry.kind = "chapter"
            entry.parentKind = "audiobook"
            entry.parentId = known.parentId
            entry.parentPlaybackUri = knownUri
            entry.parentTitle = known.parentTitle
            entry.parentImage = known.parentImage
        } else if (entry && book) {
            entry.kind = "chapter"
            entry.parentKind = "audiobook"
            entry.parentId = book.uri.split(":").pop()
            entry.parentTitle = Local.entityName(book)
        } else if (entry && p && /^spotify:show:/.test(p.uri || "")) {
            entry.parentKind = "show"
            entry.parentId = p.uri.split(":").pop()
            entry.parentTitle = Local.entityName(p)
        }
        return entry || (saved && saved.entry) || null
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
        var sample = {uri: entry ? entry.uri : uri, status: Listen.terminalStatus(state, duration),
            duration: duration, position: Local.positionAt(state, duration, now), time: now}
        var pending = app.controller.pendingLocalSeek
        if (pending && pending.uri === uri &&
                Local.reconcileSeek(pending, uri, sample.position, now, state.position).pending) {
            lastSample = null
            clearCompletionAnchor()
            return
        }
        var older = lastPlayingSample || lastSample
        var prior = lastSample
        if (prior && prior.uri === sample.uri && prior.status === "paused" && sample.status === "playing")
            userPaused = false
        var oldEntry = lastPlayingEntry || activeEntry
        var bookBoundary = oldEntry && (oldEntry.kind === "chapter" || oldEntry.parentKind === "audiobook")
        var finished = bookBoundary ? Listen.automaticBoundary(older, sample, now, userPaused || now < suppressedUntil) :
            Listen.ended(older, sample, now, userPaused || now < suppressedUntil)
        if (bookBoundary && older && (older.uri !== sample.uri || sample.status !== "playing" && (!prior || prior.status !== sample.status)))
            console.log("Hutspot chapter: transition=" + sample.status + "; remaining-ms=" +
                Math.max(0,older.duration-older.position) + "; sample-age-ms=" + (now-older.time) +
                "; natural=" + !!finished + "; paused=" + userPaused)
        if (finished && oldEntry && older.uri === oldEntry.uri) save(oldEntry, older.duration, true, true)
        lastSample = sample
        activeEntry = entry
        if (finished) clearCompletionAnchor()
        else if (sample.status === "playing" && sample.uri) {
            lastPlayingSample = sample
            lastPlayingEntry = entry
        } else if (sample.status !== "buffering" &&
                (!older || now - older.time > 12000 || sample.status === "paused" && sample.uri === older.uri &&
                 sample.position < older.duration - 2000 && sample.position > 250))
            clearCompletionAnchor()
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
        // Complete the audiobook before consuming separately queued items.
        if (finished && bookBoundary) {
            lastSample = null
            console.log("Hutspot chapter: natural boundary; queued items waiting=" + pendingQueue.length)
            nextChapter(oldEntry, false, sample)
            return
        }
        if (finished && pendingQueue.length) {
            lastSample = null
            if (advanceQueue()) return
        }
        if (finished && oldEntry && oldEntry.parentKind === "show" &&
                app.podcastAutoNext && app.podcastAutoNext.value) {
            lastSample = null
            nextPodcastEpisode(oldEntry, sample)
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
        if (app.controller.currentItem && !Listen.sameSpokenItem(app.controller.currentItem.uri, entry.uri)) return false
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
                playSpoken(item, true, function(err) { if (err) app.showErrorMessage(null, err) },
                    entry.parentKind === "audiobook" ? {fromUri:entry.uri, direction:direction} : null)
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

    function locateBookChapter(entry, token, callback) {
        function scan(book, offset) {
            if (token !== serial) return
            Spotify.getSpokenChildren("audiobook",book.itemId,{limit:50,offset:offset},function(error,data) {
                if (token !== serial) return
                if (error || !data || !Array.isArray(data.items)) { callback(qsTr("Couldn't locate this audiobook chapter."),null); return }
                for (var i=0; i<data.items.length; ++i) {
                    var row=Spoken.forCategory(data.items[i],"chapter",account)
                    if (row && row.itemId === entry.itemId) { callback(null,Listen.withParent(row,book,offset+i)); return }
                }
                if (data.next && data.items.length && offset < 2000) scan(book,offset+data.items.length)
                else callback(qsTr("Couldn't locate this audiobook chapter."),null)
            })
        }
        if (entry.parentKind === "audiobook" && entry.parentId) {
            if (entry.chapterIndex >= 0) callback(null,entry)
            else scan(parentOf(entry),0)
            return
        }
        if (!app.hasValidToken || !entry.itemId) { callback(qsTr("Couldn't find the audiobook for this chapter."),null); return }
        Spotify.getSpokenDetails("chapter",entry.itemId,function(error,raw) {
            if (token !== serial) return
            var fresh = !error && Spoken.forCategory(raw,"chapter",account)
            if (!fresh || fresh.itemId !== entry.itemId || !fresh.parentId || fresh.parentKind !== "audiobook") {
                callback(qsTr("Couldn't find the audiobook for this chapter."),null); return
            }
            fresh.uri = entry.uri
            if (fresh.chapterIndex >= 0) callback(null,fresh)
            else scan(parentOf(fresh),0)
        })
    }

    function nextChapter(entry, explicit, transitionSample) {
        if (!entry || (entry.kind !== "chapter" && entry.parentKind !== "audiobook") || transitioning) return false
        if (explicit) saveCurrent()
        var token = ++serial
        transitioning = true
        function ready(error, next, resolved) {
            if (token !== serial) return
            transitioning = false
            if (error) app.showErrorMessage(null, error)
            else if (next && !userPaused && app.controller.localSelected) {
                var current = app.soloist.snapshot
                if (!explicit && current && current.item && Listen.sameSpokenItem(current.item.uri, next.uri) && current.status === "playing") {
                    activeEntry = next
                    app.controller.selectLocalPlayback(next)
                    observe(current)
                } else if (!explicit && current && current.is_active && current.item &&
                            !Listen.sameSpokenItem(current.item.uri, entry.uri) && (current.status === "playing" || current.status === "buffering") &&
                            !Listen.boundaryAllowsItem(transitionSample,current.item.uri,entry.uri,
                                Local.positionAt(current,0,Date.now()),Date.now())) {
                    return
                } else playSpoken(next, true, function(err) { if (err) app.showErrorMessage(null, err) })
            }
            else if (!next) {
                if (!explicit) {
                    var completed = Listen.copy(resolved || entry)
                    completed.bookFinished = true
                    save(completed, completed.duration, true, true)
                    console.log("Hutspot chapter: final chapter complete")
                    if (!userPaused && app.controller.localSelected && pendingQueue.length) advanceQueue()
                } else app.showErrorMessage(null, qsTr("This is the final chapter."))
            }
        }
        locateBookChapter(entry,token,function(error,resolved) {
            if (token !== serial) return
            if (error || !resolved) { ready(error || qsTr("Couldn't find the next chapter."),null,entry); return }
            if (!explicit) save(resolved,resolved.duration,true,true)
            fetchChapter(parentOf(resolved),resolved.chapterIndex+1,function(err,next) { ready(err,next,resolved) })
        })
        return true
    }

    function nextPodcastEpisode(entry, sample) {
        if (!entry || !entry.parentId || !app.hasValidToken || transitioning ||
                sample && (sample.status === "playing" || sample.status === "buffering")) return false
        var token = ++serial
        transitioning = true
        var direction = app.podcastNextOrder && Number(app.podcastNextOrder.value) === 1 ? 1 : -1
        function allowed() {
            return token === serial && !userPaused && app.controller.localSelected &&
                app.podcastAutoNext && app.podcastAutoNext.value
        }
        function done(error, next) {
            if (token !== serial) return
            transitioning = false
            var current = app.soloist.snapshot
            if (!allowed()) return
            if (error) { app.showErrorMessage(null,error); return }
            if (!next) return
            if (current && current.is_active && current.item &&
                    current.item.uri !== entry.uri && (current.status === "playing" || current.status === "buffering")) return
            playSpoken(next,true,function(err){ if (err) app.showErrorMessage(null,err) })
        }
        function fetch(index,remaining) {
            if (!allowed()) { done(null,null); return }
            if (index < 0 || remaining <= 0) { done(null,null); return }
            Spotify.getSpokenChildren("show",entry.parentId,{limit:1,offset:index},function(error,data) {
                if (token !== serial) return
                if (error || !data || !Array.isArray(data.items)) { done(qsTr("Couldn't load podcast episodes."),null); return }
                if (!data.items.length) { done(null,null); return }
                var item = Spoken.forCategory(data.items[0],"episode",account)
                if (item) item = resumeEntry(Listen.withParent(item,parentOf(entry),index))
                if (!item || !item.playable || item.completed) fetch(index+direction,remaining-1)
                else done(null,item)
            })
        }
        findEpisodeIndex(entry,0,token,function(error,index) {
            if (error) done(error,null)
            else fetch(index+direction,20)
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
        onServiceRunningChanged: if (!app.soloist.serviceRunning) { root.saveCurrent(); root.lastSample = null; root.clearCompletionAnchor(); root.activeEntry = null; if (root.sleepEndUri) root.cancelSleep() }
    }
    Connections {
        target: app.controller
        onLocalSelectedChanged: if (!app.controller.localSelected) { root.clearCompletionAnchor(); if (root.sleepEndUri) root.cancelSleep() } else root.clearConnectBook()
    }
    Connections {
        target: Qt.application
        onActiveChanged: if (!Qt.application.active) root.saveCurrent()
    }
    Component.onDestruction: flush()
}
