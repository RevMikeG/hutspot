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
            result.parentKind = source.parentKind
            result.parentTitle = source.parentTitle
            result.parentImage = source.parentImage
            result.chapterNumber = source.chapterNumber
            result.chapterIndex = source.chapterIndex
            result.kind = source.kind || result.kind
        }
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
        updated.parentKind = entry.parentKind
        updated.parentTitle = entry.parentTitle
        updated.parentImage = entry.parentImage
        updated.chapterIndex = entry.chapterIndex
        updated.chapterNumber = entry.chapterNumber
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
            !previous.uri || !previous.duration) return false
    if (!current || now - previous.time > 8500) return false
    var remaining = previous.duration - previous.position
    if (remaining > 5500) return false
    if (current.uri !== previous.uri) return remaining <= 3500 || (now - previous.time >= remaining - 450)
    if (current.status === "idle") return true
    if (current.status === "paused" && (current.position >= previous.duration - 250 ||
            (current.position < 250 && now - previous.time >= remaining - 250)))
        return true
    return false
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
