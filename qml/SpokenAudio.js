.pragma library

// Convert search results and saved library wrappers to the same plain data model.
function validId(value) {
    return typeof value === "string" && /^[A-Za-z0-9]+$/.test(value)
}

function names(list) {
    if (!Array.isArray(list)) return ""
    return list.map(function (item) { return item && item.name || "" }).filter(Boolean).join(", ")
}

function normalize(raw, fallbackKind) {
    if (!raw) return null
    var item = raw.audiobook || raw.show || raw.episode || raw.chapter || raw
    // A full episode may contain a nested show: only unwrap saved-item wrappers.
    if (raw.id) item = raw
    if (!validId(item.id)) return null
    var kind = item.type || fallbackKind
    if (["audiobook", "show", "episode", "chapter"].indexOf(kind) < 0) kind = fallbackKind
    if (["audiobook", "show", "episode", "chapter"].indexOf(kind) < 0) return null
    var parentKind = item.show || item.audiobook || {}
    var duration = Math.max(0, Number(item.duration_ms) || 0)
    var point = item.resume_point || {}
    // A reported zero or fully-played state is meaningful; distinguish it
    // from absent metadata (e.g. missing user-read-playback-position scope).
    var resumeKnown = (typeof point.resume_position_ms === "number" && isFinite(point.resume_position_ms) &&
        point.resume_position_ms >= 0) || point.fully_played === true
    var resume = point.fully_played ? 0 : Math.max(0, Number(point.resume_position_ms) || 0)
    if (duration && resume >= duration) resume = 0
    var image = item.images && item.images[0] || parentKind.images && parentKind.images[0]
    var uri = typeof item.uri === "string" && /^spotify:(audiobook|show|episode|chapter):[A-Za-z0-9]+$/.test(item.uri) ? item.uri : ""
    var link = item.external_urls && item.external_urls.spotify
    if (typeof link !== "string" || !/^https:\/\/open\.spotify\.com\//.test(link))
        link = "https://open.spotify.com/" + kind + "/" + item.id
    return {
        itemId: item.id, kind: kind, title: item.name || "",
        subtitle: names(item.authors) || item.publisher || parentKind.name || "",
        description: item.description || "",
        imageUrl: image && image.url || "", uri: uri, externalUrl: link,
        duration: duration, resume: resume, resumeKnown: resumeKnown, resumeSource: resumeKnown ? "spotify" : "none",
        completed: point.fully_played === true,
        playable: item.is_playable !== false && !(item.restrictions && item.restrictions.reason),
        chapterNumber: Number(item.chapter_number) || 0,
        parentPlaybackUri: item.audiobook ? bookPlaybackUri(parentKind.id, parentKind.uri, parentKind.external_urls && parentKind.external_urls.spotify) : "",
        parentId: parentKind.id || "", parentKind: item.audiobook ? "audiobook" : item.show ? "show" : "",
        parentTitle: parentKind.name || "", parentImage: parentKind.images && parentKind.images[0] ? parentKind.images[0].url : "",
        chapterIndex: item.chapter_number > 0 ? Number(item.chapter_number) - 1 : -1,
        totalChapters: Math.max(0, Number(item.total_chapters) || 0),
        releaseDate: typeof item.release_date === "string" ? item.release_date : ""
    }
}

// The audiobook-specific endpoints establish the catalogue kind. Some
// audiobook objects use a show type or show URI in their underlying metadata.
// A verified book must remain a book in both the library and detail pages.
var bookAccount = ""
var knownBooks = {}
var bookIndexExpires = 0
function resetBookIndex(account) {
    if (account !== bookAccount) {
        bookAccount = account
        knownBooks = {}
        bookIndexExpires = 0
    }
}
function invalidateBookIndex() { bookIndexExpires = 0 }

function bookEvidence(item) {
    if (!item) return false
    var media = String(item.media_type || "").toLowerCase().replace(/[^a-z]/g, "")
    var url = item.external_urls && item.external_urls.spotify || ""
    return item.type === "audiobook" || item.type === "chapter" ||
        /^spotify:(audiobook|chapter):/.test(item.uri || "") ||
        /^https:\/\/open\.spotify\.com\/audiobook\//.test(url) ||
        /\/audiobooks\//.test(item.href || "") ||
        media === "audiobook" || media === "book" || !!item.audiobook ||
        typeof item.total_chapters === "number" || typeof item.chapter_number === "number" ||
        (Array.isArray(item.authors) && item.authors.length > 0) ||
        (Array.isArray(item.narrators) && item.narrators.length > 0)
}

function forCategory(raw, kind, account) {
    if (!raw) return null
    resetBookIndex(account || "")
    var item = raw.id ? raw : raw.audiobook || raw.show || raw.episode || raw.chapter || raw
    var row = normalize(raw, kind)
    if (!row) return null
    if (kind === "audiobook") {
        // Only callers reading the audiobook catalogue/library/details use
        // this category. Do not discard legitimate books over show aliases.
        // Reject unrelated playable items even if the fallback kind is a book.
        if (item.type && item.type !== "audiobook" && item.type !== "show") return null
        if (item.uri && !/^spotify:(audiobook|show):[A-Za-z0-9]+$/.test(item.uri)) return null
        row.kind = "audiobook"
        row.playbackUri = bookPlaybackUri(row.itemId, item.uri, item.external_urls && item.external_urls.spotify)
        row.uri = "spotify:audiobook:" + row.itemId
        row.externalUrl = "https://open.spotify.com/audiobook/" + row.itemId
        if (account) {
            knownBooks["book:" + row.itemId] = true
            if (/^spotify:(audiobook|show):[A-Za-z0-9]+$/.test(item.uri || ""))
                knownBooks["book:" + item.uri.split(":").pop()] = true
        }
        return row
    }
    if (kind === "chapter") {
        // Only callers reading the audiobook chapter endpoint pass "chapter".
        if (row.kind !== "chapter" && row.kind !== "episode") return null
        if (row.uri && !/^spotify:(chapter|episode):/.test(row.uri)) return null
        row.kind = "chapter"
    } else {
        if (row.kind !== kind || (row.uri && row.uri.split(":")[1] !== kind)) return null
        if ((kind === "show" || kind === "episode") &&
                (bookEvidence(item) || bookEvidence(item.show) || !!raw.audiobook ||
                 knownBooks["book:" + row.itemId] ||
                 (row.uri && knownBooks["book:" + row.uri.split(":").pop()]) ||
                 (row.parentId && knownBooks["book:" + row.parentId]))) return null
    }
    return row
}

// Use the same verified ID index for all library pages. Requests remain
// serial, cancellable and bounded; an incomplete index is never cached as
// complete. Preserve known book identities even if an index refresh fails.
function indexSavedBooks(account, fetch, current, done) {
    resetBookIndex(account || "")
    if (!account || Date.now() < bookIndexExpires) { done(); return }
    function page(offset, count) {
        fetch({limit:10, offset:offset}, function(error, data) {
            if (!current() || account !== bookAccount) return
            if (error || !data || !Array.isArray(data.items)) { done(error || null); return }
            for (var i = 0; i < data.items.length; ++i) forCategory(data.items[i], "audiobook", account)
            if (data.next && data.items.length && count < 50) {
                page(offset + data.items.length, count + 1)
            } else {
                if (!data.next) bookIndexExpires = Date.now() + 300000
                done()
            }
        })
    }
    page(0, 1)
}
function skipSeconds(value, fallback) {
    var choices = [5, 10, 15, 30, 45, 60]
    var n = Number(value)
    return choices.indexOf(n) >= 0 ? n : fallback
}

// Distinguish a permission problem from a successful response that simply
// omitted the resume point. This reports only safe diagnostics, not tokens.
function resumeMetadataStatus(error, raw, kind) {
    if (error) return "http:" + (Number(error.status) || 0)
    var entry = normalize(raw, kind)
    if (!entry) return "invalid"
    if (entry.resumeKnown) return "available"
    var item = raw.id ? raw : raw.episode || raw.chapter || raw
    return item.resume_point == null ? "absent" : "invalid"
}

function collection(kind) {
    return kind === "audiobook" || kind === "show"
}

function durationText(ms) {
    var total = Math.floor(Math.max(0, ms) / 1000)
    var seconds = total % 60
    var minutes = Math.floor(total / 60) % 60
    var hours = Math.floor(total / 3600)
    return (hours ? hours + ":" + (minutes < 10 ? "0" : "") : "") +
        minutes + ":" + (seconds < 10 ? "0" : "") + seconds
}

function playbackOptions(entry, deviceId, resume) {
    if (!entry || collection(entry.kind) || !entry.playable ||
        !/^spotify:(episode|chapter):[A-Za-z0-9]+$/.test(entry.uri)) return null
    var options = { uris: [entry.uri], position_ms: resume ? entry.resume : 0 }
    if (deviceId && String(deviceId) !== "-1") options.device_id = String(deviceId)
    return options
}


// Device identifiers can change between Spotify Connect sessions. Only use
// the requested device (or the active one if no preference was supplied).
function resolveDevice(devices, selectedId, selectedName) {
    if (!Array.isArray(devices)) return null
    var valid = devices.filter(function(d) { return d && d.id && d.id !== "-1" && !d.is_restricted })
    var preferred = selectedId && String(selectedId) !== "-1"
    if (preferred) {
        for (var i = 0; i < valid.length; ++i)
            if (String(valid[i].id) === String(selectedId)) return valid[i]
    }
    if (selectedName) {
        var named = valid.filter(function(d) { return d.name === selectedName })
        if (named.length === 1) return named[0]
    }
    if (preferred || selectedName) return null
    var active = valid.filter(function(d) { return d.is_active === true })
    return active.length === 1 ? active[0] : null
}

// Spotify may represent an audiobook chapter by either playable URI type.
function matchesSoloistItem(state, uri) {
    if (!state || state.type !== "playback_state" || !state.item || state.is_active !== true ||
            !/^spotify:(episode|chapter):[A-Za-z0-9]+$/.test(uri || "")) return false
    var actual = state.item.uri || ""
    return actual === uri || (/^spotify:(episode|chapter):[A-Za-z0-9]+$/.test(actual) &&
        actual.split(":").pop() === uri.split(":").pop())
}

// A Soloist play acknowledgement is not proof that the item has loaded.
function isSoloistPlaying(state, uri) {
    return matchesSoloistItem(state,uri) && state.status === "playing"
}


// The catalogue/library identity remains an audiobook. Soloist accepts the
// show URI for opening its native collection (including audiobook aliases).
function bookPlaybackUri(id, uri, link) {
    if (/^spotify:show:[A-Za-z0-9]+$/.test(uri || "")) return uri
    var match = String(link || "").match(/^https:\/\/open\.spotify\.com\/show\/([A-Za-z0-9]+)(?:[?/#]|$)/)
    if (match) return "spotify:show:" + match[1]
    return validId(id) ? "spotify:show:" + id : ""
}

function chapterBookUri(entry) {
    if (!entry || entry.parentKind !== "audiobook" || !validId(entry.parentId)) return ""
    return bookPlaybackUri(entry.parentId, entry.parentPlaybackUri)
}

function matchesBookContext(state, uri) {
    if (!state || state.type !== "playback_state" || !state.is_active ||
            !/^spotify:show:[A-Za-z0-9]+$/.test(uri || "")) return false
    var context = state.context && state.context.uri || ""
    return context === uri || context === uri.replace("spotify:show:", "spotify:audiobook:")
}

// Only walk a contiguous native collection queue containing the requested
// chapter. Never step through manual queue entries or Spotify autoplay.
function sameChapterUri(a, b) {
    return /^spotify:(chapter|episode):[A-Za-z0-9]+$/.test(a || "") &&
        /^spotify:(chapter|episode):[A-Za-z0-9]+$/.test(b || "") &&
        a.split(":").pop() === b.split(":").pop()
}

function nativeChapterPath(queue, targetUri, currentUri) {
    if (!queue || queue.type !== "queue_changed" || !Array.isArray(queue.upcoming)) return []
    var path = [], seen = {}
    if (sameChapterUri(currentUri, currentUri)) seen[currentUri.split(":").pop()] = true
    for (var i = 0; i < Math.min(queue.upcoming.length, 80); ++i) {
        var row = queue.upcoming[i]
        var uri = row && row.item && row.item.uri
        if (!row || row.source !== "context" || !sameChapterUri(uri, uri)) return []
        var id = uri.split(":").pop()
        if (seen[id]) return []
        seen[id] = true
        path.push(uri)
        if (sameChapterUri(uri, targetUri)) return path
    }
    return []
}
