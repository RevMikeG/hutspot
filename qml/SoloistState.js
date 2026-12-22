.pragma library

var deviceName = "Jolla (Soloist)"

function validSnapshot(s) {
    return !!(s && s.type === "playback_state" &&
        typeof s.is_active === "boolean" &&
        ["idle", "playing", "paused", "buffering"].indexOf(s.status) !== -1)
}

function boundedVolume(value) {
    return Math.max(0, Math.min(100, Math.round(Number(value) || 0)))
}

function entityName(entity) {
    return entity && entity.decorations && entity.decorations.identity &&
           entity.decorations.identity.name || ""
}

function imageList(entity) {
    var visual = entity && entity.decorations && entity.decorations.visual_identity
    return visual && Array.isArray(visual.cover) ? visual.cover.filter(function(x) { return x && x.url }).map(function(x) { var image = {url: x.url}; if (Number(x.width) > 0 && Number(x.height) > 0) { image.width = Number(x.width); image.height = Number(x.height) } return image }) : []
}

function entityId(uri) {
    return typeof uri === "string" ? uri.split(":").pop() : ""
}

function selectLocal(backend, running, selectedName, activeName, explicitlyLocal) {
    return !!(backend && running && (explicitlyLocal || selectedName === deviceName ||
        (!selectedName && activeName === deviceName)))
}

function clampPosition(value, duration) {
    var n = Number(value)
    n = isFinite(n) ? Math.max(0, Math.floor(n)) : 0
    var length = Number(duration)
    return isFinite(length) && length > 0 ? Math.min(n, length) : n
}

// Soloist reports a wall-clock position anchor, not a ticking counter.
// Keep fractional playback speed and never extrapolate a paused/buffering item.
function positionAt(state, duration, now) {
    if (!state || !state.position) return 0
    var p = state.position
    var value = clampPosition(p.position_ms, 0)
    var timestamp = Number(p.timestamp_ms)
    var speed = Number(p.speed)
    var elapsed = Number(now) - timestamp
    if (state.status === "playing" && isFinite(speed) && speed > 0 &&
            timestamp > 0 && elapsed >= 0 && elapsed < 86400000)
        value += elapsed * speed
    return clampPosition(value, duration)
}

// Older or incomplete snapshots can lack the timestamp. Use a local receipt
// anchor only in that case, preserving it across identical polls.
function withPositionAnchor(state, previous, now) {
    if (!state || !state.position) return state
    var p = state.position
    var timestamp = Number(p.timestamp_ms)
    if (timestamp > 0 && Math.abs(now - timestamp) < 86400000) {
        if (typeof p.speed !== "number" || !isFinite(p.speed))
            p.speed = state.status === "playing" ? 1 : 0
        return state
    }
    var raw = clampPosition(p.position_ms, 0)
    var speed = typeof p.speed === "number" && isFinite(p.speed) ?
        p.speed : (state.status === "playing" ? 1 : 0)
    var prior = previous && previous.position
    var same = prior && previous._localPositionAnchor &&
        previous.status === state.status &&
        previous.item && state.item && previous.item.uri === state.item.uri &&
        clampPosition(prior.position_ms, 0) === raw && prior.speed === speed
    state.position = {position_ms: raw, timestamp_ms: same ? prior.timestamp_ms : now, speed: speed}
    state._localPositionAnchor = true
    return state
}

// Convert a tap or drag within a slider's actual track area into milliseconds.
function positionForPoint(x, width, left, right, duration) {
    var span = Math.max(1, width - left - right)
    return clampPosition(Math.round(Math.max(0, Math.min(1, (x - left) / span)) * duration), duration)
}

// Keep a newly requested seek visible until a same-item receiver snapshot
// confirms the new position. An acknowledgement alone is not confirmation.
function reconcileSeek(pending, uri, reported, now, anchor) {
    var position = clampPosition(reported, 0)
    if (!pending || !uri || pending.uri !== uri)
        return {position: position, pending: null}
    if (pending.acknowledged !== false) {
        var rawMatch = anchor && Math.abs(Number(anchor.position_ms) - pending.position) <= 2500
        var recentAnchor = !anchor || !pending.issuedAt ||
            Number(anchor.timestamp_ms) >= pending.issuedAt - 1000
        if ((rawMatch && recentAnchor) || (recentAnchor && Math.abs(position - pending.position) <= 2500))
            return {position: position, pending: null}
    }
    if (now >= pending.until)
        return {position: position, pending: null, timedOut: true}
    return {position: pending.position, pending: pending}
}

// Adapt the official local playback snapshot to the existing Hutspot UI model.
function convert(state, knownDevice, previousItem, selectedEntry, now) {
    if (!validSnapshot(state) || !state.is_active) return null
    var raw = state.item || {}
    var d = raw.decorations || {}
    var parent = d.parent && d.parent.entity || {}
    var playback = d.playback || {}
    var item = {id: -1, uri: "", type: "", name: "", artists: [], images: [],
                duration_ms: 0, album: {name: "", id: "", images: []}}
    if (raw.uri) {
        var seed = selectedEntry && selectedEntry.uri === raw.uri ? selectedEntry : null
        var previous = previousItem && previousItem.uri === raw.uri ? previousItem : null
        if (previous) {
            for (var key in previous) if (previous.hasOwnProperty(key)) item[key] = previous[key]
        }
        item.id = entityId(raw.uri)
        item.uri = raw.uri
        item.name = entityName(raw) || (seed && seed.title) || item.name || ""
        item.type = /^spotify:track:/.test(raw.uri) ? "track" : (seed && seed.kind) || (previous && previous.type) ||
            (raw.entity_type === "episode" ? "episode" : raw.entity_type || "track")
        if (item.type === "chapter" || item.type === "episode") {
            item.show = {name: entityName(parent) || (seed && seed.subtitle) || (item.show && item.show.name) || ""}
        }
        item.duration_ms = Math.max(0, Number(playback.duration_ms) || (seed && seed.duration) || item.duration_ms || 0)
        var images = imageList(raw)
        if (!images.length) images = imageList(parent)
        if (!images.length && seed && seed.imageUrl) images = [{url: seed.imageUrl}]
        if (images.length) item.images = images
        if (!item.album || !item.album.name) item.album = {name: entityName(parent), id: entityId(parent.uri), images: imageList(parent)}
        if (Array.isArray(d.creators) && !namedArtists(item.artists).length)
            item.artists = namedArtists(d.creators.map(function(c) {
                var entity = c && c.entity
                return {name:entityName(entity),id:entityId(entity && entity.uri)}
            }))
    }
    var device = {}
    if (knownDevice && knownDevice.name === deviceName) {
        for (var k in knownDevice) if (knownDevice.hasOwnProperty(k)) device[k] = knownDevice[k]
    }
    device.id = device.id || "-1"
    device.name = deviceName
    device.type = device.type || "Smartphone"
    device.is_active = true
    device.is_restricted = false
    device.volume_percent = typeof state.volume === "number" ? boundedVolume(state.volume) :
        (typeof device.volume_percent === "number" ? device.volume_percent : 0)
    var progress = positionAt(state, item.duration_ms, typeof now === "number" ? now : Date.now())
    var context = state.context && state.context.uri ?
        {uri: state.context.uri, type: state.context.entity_type || "", name: entityName(state.context)} : null
    return {device: device, item: item, context: context, timestamp: Number(state.position && state.position.timestamp_ms) || 0,
        progress_ms: progress, is_playing: state.status === "playing" || state.status === "buffering",
        repeat_state: state.options && state.options.repeat || "off",
        shuffle_state: !!(state.options && state.options.shuffle)}
}


// Verify a differently named Connect identity by matching the actual active
// playback session, not by its display name or device type.
function matchingActiveReceiver(local, web, receivedAt, now) {
    if (!validSnapshot(local) || !local.is_active || !web || !web.device ||
            web.device.is_active !== true || !web.device.id || web.device.id === "-1" ||
            !local.item || !web.item || !local.item.uri || !web.item.uri ||
            receivedAt <= 0 || now-receivedAt < 0 || now-receivedAt > 6000) return false
    var a = local.item.uri, b = web.item.uri
    if (a !== b && !(/^spotify:(episode|chapter):/.test(a) && /^spotify:(episode|chapter):/.test(b) &&
            a.split(":").pop() === b.split(":").pop())) return false
    if (local.status !== "playing" && local.status !== "paused") return false
    if ((local.status === "playing") !== !!web.is_playing ||
            typeof web.progress_ms !== "number" || !local.position) return false
    return Math.abs(positionAt(local,Number(web.item.duration_ms)||0,now)-web.progress_ms) <= 8000
}

// Soloist's creator entity decorations are optional. Use already available
// Spotify track metadata for the *same* URI, never for a previous track.
function namedArtists(artists) {
    return Array.isArray(artists) ? artists.filter(function(a) {
        return a && typeof a.name === "string" && a.name.trim() !== ""
    }) : []
}
function mergeTrackMetadata(item, details) {
    if (!item || !details || !/^spotify:track:[A-Za-z0-9]+$/.test(item.uri || "") ||
            (details.uri !== item.uri && (!details.linked_from || details.linked_from.uri !== item.uri)))
        return item
    var copy = {}, album = {}, key
    for (key in item) if (item.hasOwnProperty(key)) copy[key] = item[key]
    if (namedArtists(details.artists).length) copy.artists = namedArtists(details.artists)
    if (!copy.name && details.name) copy.name = details.name
    if (!Number(copy.duration_ms) && Number(details.duration_ms) > 0) copy.duration_ms = details.duration_ms
    if (details.album) {
        for (key in details.album) if (details.album.hasOwnProperty(key)) album[key] = details.album[key]
        // Prefer the observed album when meaningful, but don't discard the
        // catalogue's date, ID or images in favour of empty local fields.
        var observed = copy.album || {}
        for (key in observed) if (observed.hasOwnProperty(key) &&
                observed[key] && (!Array.isArray(observed[key]) || observed[key].length))
            album[key] = observed[key]
        copy.album = album
    }
    return copy
}
