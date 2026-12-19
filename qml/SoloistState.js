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
    return visual && Array.isArray(visual.cover) ? visual.cover.filter(function(x) { return x && x.url }).map(function(x) { return {url: x.url} }) : []
}

function entityId(uri) {
    return typeof uri === "string" ? uri.split(":").pop() : ""
}

function selectLocal(backend, running, selectedName, activeName, explicitlyLocal) {
    return !!(backend && running && (explicitlyLocal || selectedName === deviceName ||
        (!selectedName && activeName === deviceName)))
}

// Keep a newly requested seek visible while the receiver applies it.  The
// receiver's reported position is authoritative after confirmation or timeout.
function reconcileSeek(pending, uri, reported, now) {
    var position = Math.max(0, Number(reported) || 0)
    if (!pending || !uri || pending.uri !== uri)
        return {position: position, pending: null}
    if (Math.abs(position - pending.position) <= 2500 || now >= pending.until)
        return {position: position, pending: null}
    return {position: pending.position, pending: pending}
}

// Adapt the official local playback snapshot to the existing Hutspot UI model.
function convert(state, knownDevice, previousItem, selectedEntry) {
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
        item.type = (seed && seed.kind) || (previous && previous.type) ||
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
        if (Array.isArray(d.creators) && d.creators.length && (!item.artists || !item.artists.length))
            item.artists = d.creators.map(function(c) { return {name: entityName(c.entity), id: entityId(c.entity && c.entity.uri)} })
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
    var position = state.position || {}
    var progress = Math.max(0, Math.floor(Number(position.position_ms) || 0))
    if (item.duration_ms) progress = Math.min(progress, item.duration_ms)
    var context = state.context && state.context.uri ?
        {uri: state.context.uri, type: state.context.entity_type || "", name: entityName(state.context)} : null
    return {device: device, item: item, context: context, timestamp: 0,
        progress_ms: progress, is_playing: state.status === "playing" || state.status === "buffering",
        repeat_state: state.options && state.options.repeat || "off",
        shuffle_state: !!(state.options && state.options.shuffle)}
}
