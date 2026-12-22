.pragma library

// Browsing metadata stays in RAM for five minutes, only for the active account.
// Never cache authentication, audio, or persisted Spotify content.
var cacheAccount = ""
var cache = {}
var ttl = 5 * 60 * 1000

function resetAccount(account) {
    if (cacheAccount !== account) { cacheAccount = account; cache = {} }
}
function invalidate(category) {
    if (category) delete cache[category]
    else cache = {}
}
function cached(account, category, now) {
    resetAccount(account)
    var hit = cache[category]
    if (!account || !hit || now >= hit.expires) { delete cache[category]; return null }
    return JSON.parse(JSON.stringify(hit.state))
}
function remember(account, category, state, now) {
    // An obsolete asynchronous request must not make its old account current.
    if (!account || account !== cacheAccount) return
    if (!state || !Array.isArray(state.rows) || state.rows.length > 400) { invalidate(category); return }
    cache[category] = {expires: now + ttl, state: JSON.parse(JSON.stringify(state))}
}

function names(artists) {
    return Array.isArray(artists) ? artists.map(function(a) { return a && a.name || "" }).filter(Boolean).join(", ") : ""
}
// Keep list artwork consistent across home, library and music search. Use the
// smallest available image at least as wide as the thumbnail, or the largest
// available image below that size. Spotify occasionally omits dimensions.
function artworkUrl(images, target) {
    if (!images) return ""
    var count = typeof images.length === "number" ? images.length : Number(images.count || 0)
    var best = null, fallback = null, first = ""
    for (var i = 0; i < count; ++i) {
        var image = typeof images.get === "function" ? images.get(i) : images[i]
        if (!image || !image.url) continue
        if (!first) first = image.url
        var width = Number(image.width || image.height || 0)
        if (width <= 0) continue
        if (width >= target && (!best || width < best.width)) best = {url:image.url,width:width}
        if (!fallback || width > fallback.width) fallback = {url:image.url,width:width}
    }
    return best ? best.url : fallback ? fallback.url : first
}
function previewRows(rows, limit) {
    var result = [], seen = {}
    for (var i = 0; i < rows.length && result.length < limit; ++i) {
        var r = rows[i]
        if (!r || !r.entry || !r.entry.id) continue
        var key = r.kind + ":" + r.entry.id
        if (seen[key]) continue
        seen[key] = true
        result.push(r)
    }
    return result
}
function musicRow(category, raw) {
    if (!raw) return null
    var item = category === "albums" ? raw.album : category === "tracks" || category === "recent" ? raw.track : raw
    var kind = category === "albums" ? "album" : category === "artists" ? "artist" : category === "playlists" ? "playlist" : "track"
    if (!item || !/^[a-zA-Z0-9]+$/.test(item.id || "") || (item.type && item.type !== kind)) return null
    var images = item.images || (item.album && item.album.images) || []
    var subtitle = kind === "playlist" ? (item.owner && (item.owner.display_name || item.owner.id) || "") :
        kind === "artist" ? "" : names(item.artists)
    return {key: kind + ":" + item.id + (category === "recent" ? ":" + (raw.played_at || "") : ""),
        kind:kind, entry:item, name:item.name || "", subtitle:subtitle,
        artwork:artworkUrl(images, 160), date:raw.played_at || raw.added_at || ""}
}
function spokenRow(entry, date) {
    if (!entry || !entry.itemId) return null
    return {key: entry.kind + ":" + entry.itemId, kind:entry.kind, entry:entry,
        name:entry.title || "", subtitle:entry.parentTitle || entry.subtitle || "",
        artwork:entry.imageUrl || entry.parentImage || "", date:date || ""}
}
function mergeRows(rows, incoming) {
    var seen = {}, out = rows.slice()
    for (var i = 0; i < out.length; ++i) seen[out[i].key] = true
    for (var j = 0; j < incoming.length; ++j)
        if (incoming[j] && !seen[incoming[j].key]) { seen[incoming[j].key] = true; out.push(incoming[j]) }
    return out
}
function displayRows(rows, query, order, newest) {
    var q = String(query || "").toLowerCase().trim()
    var result = rows.filter(function(r) {
        return !q || (r.name + " " + r.subtitle).toLowerCase().indexOf(q) >= 0
    })
    if (order === 1 || order === 2) result.sort(function(a,b) {
        return (order === 1 ? 1 : -1) * a.name.toLowerCase().localeCompare(b.name.toLowerCase())
    })
    else if (newest) result.sort(function(a,b) { return String(b.date).localeCompare(String(a.date)) })
    return result
}
// Use the upstream cursor only for cursor-based resources; offset advances by
// raw rows (not the count of valid, de-duplicated items).
function nextPage(category, data, previous) {
    if (!data || !Array.isArray(data.items) || !data.items.length || !data.next)
        return {more:false, cursor:"", offset:previous.offset}
    if (category === "artists" || category === "recent") {
        var cursor = data.cursors && data.cursors[category === "artists" ? "after" : "before"]
        if (cursor === undefined || cursor === null || String(cursor) === "" || String(cursor) === String(previous.cursor))
            return {more:false, cursor:"", offset:previous.offset}
        return {more:true, cursor:String(cursor), offset:previous.offset}
    }
    var offset = typeof data.offset === "number" ? data.offset : previous.offset
    var next = offset + data.items.length
    return {more:next > previous.offset, cursor:"", offset:Math.max(next,previous.offset)}
}
function recentEpisode(raw, now) {
    // Only exact publication dates are called recent; no guessing from month/year.
    if (!raw || raw.release_date_precision !== "day" || !/^\d{4}-\d{2}-\d{2}$/.test(raw.release_date || "")) return false
    var date = Date.parse(raw.release_date + "T00:00:00Z")
    return isFinite(date) && date <= now && now - date <= 30 * 86400000
}

// Read the full saved-track collection sequentially. A failed page must
// never turn "Play all" into playback of a silently truncated collection.
function collectLikedTracks(fetch, active, playable, done) {
    var tracks = [], seen = {}
    function page(offset) {
        if (!active()) return
        fetch({limit:50,offset:offset}, function(error, data) {
            if (!active()) return
            if (error || !data || !Array.isArray(data.items) ||
                    (typeof data.offset === "number" && data.offset !== offset)) { done(error || {status:-1},null); return }
            for (var i=0;i<data.items.length;++i) {
                var track = data.items[i] && data.items[i].track
                if (!track || !/^spotify:track:[A-Za-z0-9]+$/.test(track.uri || "") ||
                        track.is_local || !playable(track) || seen[track.uri]) continue
                seen[track.uri] = true
                tracks.push(track)
            }
            if (!data.next) { done(null,tracks); return }
            var next = nextPage("tracks",data,{offset:offset})
            if (!next.more || next.offset <= offset) { done({status:-1},null); return }
            page(next.offset)
        })
    }
    page(0)
}

// Use the receiver's documented explicit URI list, not an undocumented
// collection/context URI or a hidden Spotify playlist. Shuffle the list
// once, and play from a tapped song in the saved collection's default order.
function likedSequence(tracks, startUri, shuffled, random) {
    var out = tracks.slice()
    if (startUri) {
        var index = -1
        for (var i=0;i<out.length;++i) if (out[i].uri === startUri) { index=i; break }
        if (index < 0) return []
        out = out.slice(index)
    }
    if (shuffled) for (var n=out.length-1;n>0;--n) {
        var j=Math.floor(random()*(n+1)), temp=out[n]
        out[n]=out[j]; out[j]=temp
    }
    return out
}
