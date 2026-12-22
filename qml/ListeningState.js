.pragma library

function copy(value) {
    return JSON.parse(JSON.stringify(value))
}

function isSpoken(entry) {
    return !!entry && (entry.kind === "episode" || entry.kind === "chapter") &&
        /^spotify:(episode|chapter):[A-Za-z0-9]+$/.test(entry.uri || "")
}

function withParent(entry, parent, index) {
    if (!entry || !parent) return entry
    var result = copy(entry)
    result.parentId = parent.itemId
    result.parentPlaybackUri = parent.kind === "audiobook" ? parent.playbackUri || (entry.parentId === parent.itemId ? entry.parentPlaybackUri : "") || "" : ""
    result.parentKind = parent.kind
    result.parentTitle = parent.title
    result.parentImage = parent.imageUrl
    result.chapterIndex = index
    if (parent.kind === "audiobook") {
        result.kind = "chapter"
        if (!result.chapterNumber) result.chapterNumber = index + 1
    }
    return result
}

// Spotify's resume_point is authoritative when present, including zero
// and fully_played. Local positions are only a fallback for missing metadata.
function resume(entry, records) {
    if (!entry) return null
    var result = copy(entry)
    var saved = records && records[entry.uri]
    if (saved) {
        var source = saved.entry || {}
        // Search/detail responses can omit the audiobook parent and order.
        if (source.parentId && (!result.parentId || (result.parentId === source.parentId &&
                result.chapterIndex < 0 && source.chapterIndex >= 0))) {
            result.parentId = source.parentId
            result.parentPlaybackUri = source.parentPlaybackUri || ""
            result.parentKind = source.parentKind
            result.parentTitle = source.parentTitle
            result.parentImage = source.parentImage
            result.chapterNumber = source.chapterNumber
            result.chapterIndex = source.chapterIndex
            result.kind = source.kind || result.kind
        }
        if (!result.parentPlaybackUri && source.parentId === result.parentId)
            result.parentPlaybackUri = source.parentPlaybackUri || ""
        if (!result.resumeKnown) {
            result.resume = saved.completed ? 0 : Math.max(0, Number(saved.position) || 0)
            result.completed = !!saved.completed
            result.resumeSource = "local"
            if (result.duration && result.resume >= result.duration) result.resume = 0
        }
    }
    return result
}

function refreshed(entry, fresh) {
    if (!fresh || fresh.itemId !== entry.itemId ||
            (fresh.kind !== entry.kind && !(entry.kind === "chapter" && fresh.kind === "episode"))) return entry
    // Some detail responses omit URI or encode chapter URIs differently.
    // Preserve the selected playable URI for the same verified item identity.
    if (fresh.uri && fresh.uri !== entry.uri &&
            !(entry.kind === "chapter" && /^spotify:(episode|chapter):/.test(fresh.uri) &&
              fresh.uri.split(":").pop() === entry.itemId)) return entry
    var updated = copy(fresh)
    if (entry.uri) updated.uri = entry.uri
    if (entry.kind === "chapter") updated.kind = "chapter"
    if (entry.parentId && (!updated.parentId || entry.parentKind === "audiobook" ||
            (updated.parentId === entry.parentId && entry.chapterIndex >= 0))) {
        updated.parentId = entry.parentId
        updated.parentPlaybackUri = entry.parentPlaybackUri || (fresh.parentId === entry.parentId ? fresh.parentPlaybackUri : "") || ""
        updated.parentKind = entry.parentKind
        updated.parentTitle = entry.parentTitle
        updated.parentImage = entry.parentImage
        if (entry.chapterIndex >= 0) {
            updated.chapterIndex = entry.chapterIndex
            updated.chapterNumber = entry.chapterNumber
        } else if (entry.parentId !== fresh.parentId) {
            updated.chapterIndex = -1
            updated.chapterNumber = 0
        }
        if (entry.kind === "chapter") updated.kind = "chapter"
    }
    // An endpoint can omit resume_point even when a list response supplied
    // it. Retain the previously supplied Spotify metadata in that case.
    if (!updated.resumeKnown && entry.resumeKnown) {
        updated.resumeKnown = true
        updated.resumeSource = "spotify"
        updated.resume = entry.resume
        updated.completed = entry.completed
    }
    return updated
}

function record(records, entry, position, completed, now) {
    if (!isSpoken(entry)) return records
    var result = copy(records || {})
    var duration = Math.max(0, Number(entry.duration) || 0)
    position = Math.max(0, Math.floor(Number(position) || 0))
    if (duration) position = Math.min(duration, position)
    var data = copy(entry)
    data.resume = completed ? 0 : position
    data.resumeKnown = false // this value came from a receiver snapshot, not Spotify metadata
    data.resumeSource = "local"
    data.completed = !!completed
    result[entry.uri] = {entry: data, position: position, completed: !!completed, updated: now}
    var keys = Object.keys(result).sort(function(a,b) { return result[b].updated - result[a].updated })
    for (var i = 200; i < keys.length; i++) delete result[keys[i]]
    return result
}

function lastForBook(records, bookId) {
    var list = Object.keys(records || {}).map(function(k) { return records[k] })
        .filter(function(r) { return r.entry && r.entry.parentKind === "audiobook" && r.entry.parentId === bookId })
    list.sort(function(a,b) { return b.updated - a.updated })
    return list.length ? list[0] : null
}

function recent(records) {
    var seen = {}
    return Object.keys(records || {}).map(function(k) { return records[k] })
        .sort(function(a,b) { return b.updated - a.updated })
        .filter(function(r) {
            if (!r.entry) return false
            var key = r.entry.parentKind === "audiobook" ? "book:" + r.entry.parentId : r.entry.uri
            if (seen[key]) return false
            seen[key] = true
            // A finished chapter still represents an unfinished book until
            // the next chapter has been looked up.
            return !r.completed && r.position > 0 || (r.entry.parentKind === "audiobook" && !r.entry.bookFinished)
        })
}

// Aggregate only confirmed chapter progress. Unknown resume positions do not
// imply that a chapter is unplayed, and a partial catalogue is not a book total.
function bookProgress(entries, records, total, allLoaded, live) {
    var seen = {}, loaded = 0, known = 0, finished = 0, duration = 0, listened = 0
    var durationsKnown = true, spotify = 0, local = 0
    for (var i = 0; i < entries.length; i++) {
        var raw = entries[i]
        if (!raw || raw.kind !== "chapter" || !raw.itemId || seen[raw.itemId]) continue
        seen[raw.itemId] = true
        loaded++
        var e = resume(raw, records)
        var length = Math.max(0, Number(e.duration) || 0)
        if (!length) durationsKnown = false
        duration += length
        // The currently playing receiver is authoritative for the live item.
        var active = live && live.uri === e.uri && typeof live.position === "number"
        var knownPosition = active || e.resumeSource === "spotify" || e.resumeSource === "local"
        if (!knownPosition) continue
        known++
        if (active || e.resumeSource === "local") local++
        else spotify++
        var completed = !active && e.completed === true
        if (completed) finished++
        listened += completed ? length : Math.max(0, Math.min(length, active ? live.position : Number(e.resume) || 0))
    }
    total = Math.max(0, Number(total) || 0)
    var completeCatalogue = !!allLoaded && loaded > 0 && (!total || loaded === total)
    var fullDuration = completeCatalogue && durationsKnown && duration > 0
    return {loaded:loaded,total:total || (completeCatalogue ? loaded : 0),known:known,finished:finished,
        duration:duration,listened:listened,fullDuration:fullDuration,exact:fullDuration && known === loaded,
        percent:fullDuration ? Math.floor(100 * listened / duration) : -1,
        remaining:fullDuration ? Math.max(0,duration-listened) : -1,spotify:spotify,local:local}
}

// Filter and sort only the episodes loaded from Spotify. Never infer an
// unplayed status from absent resume metadata.
function episodeRows(entries, records, query, status, order) {
    var q = String(query || "").trim().toLowerCase()
    var rows = entries.map(function(entry) { return resume(entry, records) }).filter(function(e) {
        if (!e || e.kind !== "episode") return false
        if (q && [e.title,e.subtitle,e.description].join(" ").toLowerCase().indexOf(q) < 0) return false
        var known = e.resumeSource === "spotify" || e.resumeSource === "local"
        if (status === 1) return known && !e.completed && e.resume > 0
        if (status === 2) return known && !e.completed && !(e.resume > 0)
        if (status === 3) return known && !!e.completed
        if (status === 4) return !known
        return true
    })
    if (order === 1 || order === 2) rows.sort(function(a,b) {
        if (!a.releaseDate && !b.releaseDate) return 0
        if (!a.releaseDate) return 1
        if (!b.releaseDate) return -1
        return (order === 1 ? -1 : 1) * a.releaseDate.localeCompare(b.releaseDate)
    })
    return rows
}

// Select a discovered book bookmark from explicit Spotify resume metadata.
// A completed chapter can identify the next known unfinished chapter, but
// never guess a position for chapters whose metadata is missing.
function cloudBookEntry(chapters) {
    var completed = false, next = null
    for (var i = 0; i < chapters.length; i++) {
        var e = chapters[i]
        if (!e || !e.resumeKnown) continue
        if (!e.completed && e.resume > 0 && e.playable) return e
        if (e.completed) { completed = true; next = null }
        else if (completed && !next && e.playable) next = e
    }
    return next
}

function position(state, duration, now) {
    if (!state || !state.position) return 0
    var p = state.position
    var value = Math.max(0, Number(p.position_ms) || 0)
    // The official position anchor includes its wall-clock timestamp and speed.
    var age = now - Number(p.timestamp_ms)
    if (state.status === "playing" && p.speed > 0 && age >= 0 && age < 86400000)
        value += age * Number(p.speed)
    return Math.floor(duration > 0 ? Math.min(duration, value) : value)
}

// Detect natural completion only after a real receiver transition, not when
// a visual slider reaches the end or the user pauses/skips manually.
function ended(previous, current, now, suppressed) {
    if (suppressed || !previous || previous.status !== "playing" ||
            !previous.uri || !(previous.duration > 0) || !current) return false
    var age = now - previous.time
    if (age < 0 || age > 12000) return false
    var remaining = Math.max(0, previous.duration - previous.position)
    if (remaining > 10000 || current.status === "buffering") return false
    if (current.uri !== previous.uri || current.status === "idle" || current.status === "ended")
        return remaining <= 2000 || age >= remaining - 750
    if (current.status === "paused") {
        if (current.position >= previous.duration - 500) return true
        if (age >= remaining - 500 && (current.position < 250 ||
                current.position >= previous.duration - 500)) return true
    }
    return false
}

// Explicit stopped anchor, not the interpolated visual playhead.
function terminalStatus(state, duration) {
    if (!state || !state.is_active) return "idle"
    var position = state.position
    if (state.status === "playing" && duration > 0 && position &&
            position.speed === 0 && Number(position.position_ms) >= duration - 250)
        return "ended"
    return state.status
}

function queueItem(raw) {
    if (!raw || !/^spotify:(track|episode|chapter):[A-Za-z0-9]+$/.test(raw.uri || "")) return null
    var kind = raw.kind || raw.type || raw.uri.split(":")[1]
    return {
        uri: raw.uri, kind: kind, itemId: raw.itemId || raw.id || raw.uri.split(":").pop(),
        title: raw.title || raw.name || raw.uri, subtitle: raw.subtitle ||
            (Array.isArray(raw.artists) ? raw.artists : []).map(function(a) { return a.name || "" }).join(", "),
        imageUrl: raw.imageUrl || (raw.album && raw.album.images && raw.album.images.length ? raw.album.images[0].url : ""),
        playable: raw.playable !== false && raw.is_playable !== false,
        duration: Number(raw.duration || raw.duration_ms) || 0,
        resume: Number(raw.resume) || 0, resumeKnown: !!raw.resumeKnown, resumeSource: raw.resumeSource || "none",
        completed: !!raw.completed,
        parentId: raw.parentId || "", parentKind: raw.parentKind || "",
        parentTitle: raw.parentTitle || "", parentImage: raw.parentImage || "",
        chapterNumber: Number(raw.chapterNumber) || 0,
        chapterIndex: typeof raw.chapterIndex === "number" ? raw.chapterIndex : -1,
        externalUrl: raw.externalUrl || ""
    }
}

function queueAdd(queue, entry, front) {
    var item = queueItem(entry)
    if (!item || !item.playable || queue.length >= 100) return queue
    var result = queue.slice()
    if (front) result.unshift(item)
    else result.push(item)
    return result
}

function queueMove(queue, from, to) {
    if (from < 0 || to < 0 || from >= queue.length || to >= queue.length) return queue
    var result = queue.slice()
    result.splice(to, 0, result.splice(from, 1)[0])
    return result
}

// Persist only valid supported entries, retaining intentional duplicates and order.
function restoreQueue(raw) {
    if (!Array.isArray(raw)) return []
    var result = []
    for (var i = 0; i < raw.length && result.length < 100; ++i)
        result = queueAdd(result, raw[i], false)
    return result
}

// Spotify may represent audiobook chapters as episodes on a Connect receiver.
function sameSpokenItem(a, b) {
    if (!a || !b) return false
    if (a === b) return true
    return /^spotify:(chapter|episode):/.test(a) && /^spotify:(chapter|episode):/.test(b) &&
        a.split(":").pop() === b.split(":").pop()
}

// A receiver can autoplay an unrelated item at the end of a chapter. Only
// replace a newly started item if its transition fits the observed boundary.
function automaticBoundary(previous, current, now, suppressed) {
    if (suppressed || !previous || !current || previous.status !== "playing" ||
            !previous.uri || !(previous.duration > 0)) return false
    var age = now - previous.time
    var remaining = Math.max(0, previous.duration - previous.position)
    if (age < 0 || age > 15000 || remaining > 12000 || current.status === "buffering") return false
    if (sameSpokenItem(previous.uri, current.uri) || !current.uri ||
            current.status === "idle" || current.status === "ended")
        return ended(previous,current,now,suppressed)
    if (current.status !== "playing") return false
    // Receiver-queued podcasts can resume well into a saved item. Detect
    // the actual end of the outgoing chapter, not the new item's playhead.
    return age >= remaining - 2000 && age <= remaining + 10000
}

function connectSample(state, duration, now) {
    if (!state || !state.device || !state.device.is_active || !state.device.id) return null
    var item = state.item || {}
    return {uri:item.uri || "", status:!item.uri ? "idle" : state.is_playing ? "playing" : "paused",
        duration:Number(item.duration_ms) || duration || 0,
        position:Math.max(0, Number(state.progress_ms) || 0), time:now, repeat:state.repeat_state || "off"}
}

// A receiver may report idle first and then start its own queued audio
// during the chapter lookup. Only accept a just-started item in that gap.
function boundaryAllowsItem(boundary, uri, oldUri, position, now) {
    if (!boundary) return false
    if (uri === boundary.uri || sameSpokenItem(uri,boundary.uri) ||
            sameSpokenItem(uri,oldUri) || !uri) return true
    var terminal = !boundary.uri || sameSpokenItem(boundary.uri,oldUri)
    var age = now-boundary.time
    return terminal && age >= 0 && age <= 4000
}
