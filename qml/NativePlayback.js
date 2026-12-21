.pragma library

var noTrack = "/org/mpris/MediaPlayer2/TrackList/NoTrack"

function validItem(item) {
    return !!item && /^spotify:(track|episode|chapter):[A-Za-z0-9]+$/.test(item.uri || "")
}

function trackPath(item) {
    if (!validItem(item)) return noTrack
    var parts = item.uri.split(":")
    return "/org/mpris/MediaPlayer2/TrackList/" + parts[1] + "_" + parts[2]
}

function bestArtwork(images) {
    var url = "", area = -1
    if (!Array.isArray(images)) return ""
    for (var i = 0; i < images.length; i++) {
        var image = images[i]
        if (!image || !/^https?:\/\//i.test(image.url || "")) continue
        var size = Number(image.width) * Number(image.height)
        if (!isFinite(size) || size <= 0) size = 0
        if (size > area) { url = image.url; area = size }
    }
    return url
}

function metadata(item) {
    if (!validItem(item)) return {trackId:noTrack,title:"",artists:[],album:"",art:"",duration:0,spoken:false}
    var spoken = item.type === "episode" || item.type === "chapter" ||
        /^spotify:(episode|chapter):/.test(item.uri)
    var parent = item.show || item.audiobook || item.album || {}
    var artists = spoken ? [parent.name || parent.publisher || ""].filter(Boolean) :
        (Array.isArray(item.artists) ? item.artists : []).map(function(a) { return a && a.name || "" }).filter(Boolean)
    var images = item.images && item.images.length ? item.images : parent.images || []
    var art = bestArtwork(images) || bestArtwork(parent.images)
    var duration = Number(item.duration_ms)
    return {trackId:trackPath(item),title:item.name || "",artists:artists,album:parent.name || "",
        art:art,duration:isFinite(duration) && duration > 0 ? Math.floor(duration) : 0,spoken:spoken}
}

// A local selected receiver must have a real, active local snapshot. Never
// let stale Connect metadata claim audio focus or receive headset commands.
function target(state) {
    if (!validItem(state.item)) return ""
    if (state.localSelected) {
        var s = state.snapshot
        if (!state.localTransport || !s || !s.is_active || s.status === "idle" ||
                !s.item || s.item.uri !== state.item.uri) return ""
        return "local"
    }
    var d = state.device
    if (!state.webReady || !d || !d.is_active || d.is_restricted || !d.id || d.id === "-1") return ""
    if (state.selectedId && state.selectedId !== "-1" && state.selectedId !== d.id) return ""
    if (state.selectedName && state.selectedName !== d.name) return ""
    return state.legacyLocal ? "legacy" : "remote"
}

function recoveredReceiver(devices, selectedId, selectedName) {
    if (!Array.isArray(devices) || !selectedName) return null
    var matches = devices.filter(function(d) {
        return d && d.id && d.id !== "-1" && !d.is_restricted && d.name === selectedName
    })
    for (var i = 0; i < matches.length; i++)
        if (matches[i].id === selectedId) return matches[i]
    return matches.length === 1 && (matches[0].is_active || selectedName === "Jolla (Soloist)") ? matches[0] : null
}

function nativeTarget(target, enabled, remoteEnabled) {
    return enabled && (target !== "remote" || remoteEnabled) ? target : ""
}

function route(name, mask, initial) {
    // OHM Route Manager: OUTPUT is bit 0, ACTIVE is bit 27.
    // ActiveRoutes is already filtered; live signals also report availability.
    name = String(name || "").toLowerCase()
    mask = Number(mask)
    if (!(mask & 1) || (!initial && !(mask & (1 << 27)))) return -1
    if ((mask & 4) && name === "speaker") return 0
    if ((mask & 8) && !(mask & 4) && (name === "headphone" || name === "headphones" || name === "headset" || name === "usb")) return 1
    if ((mask & 16) && !(mask & 64) && (name === "bluetootha2dp" || name === "bluetooth")) return 2
    return -1
}
function shouldPauseOnRoute(previous, next, target, playing, enabled) {
    return !!(enabled && playing && (target === "local" || target === "legacy") &&
        (previous === 1 || previous === 2) && next === 0)
}

// Some headsets generate both a global media-key event and an MPRIS request.
// Suppress only overlapping commands delivered through different channels.
function commandGroup(action) {
    return action === "play" || action === "pause" || action === "toggle" || action === "stop" ? "transport" : action
}
function duplicateCommand(last, action, source, target, uri, now) {
    return !!(last && last.source !== source && last.target === target && last.uri === uri &&
        last.group === commandGroup(action) && now >= last.time && now - last.time < 450)
}
function absoluteSeekAllowed(item, trackId, position) {
    return validItem(item) && trackId === trackPath(item) &&
        typeof position === "number" && isFinite(position) && position >= 0 &&
        Number(item.duration_ms) > 0 && position <= Number(item.duration_ms)
}
function percentVolume(volume) {
    if (typeof volume !== "number" || !isFinite(volume)) return -1
    return Math.round(Math.max(0, Math.min(1, volume)) * 100)
}
function progressFraction(position, duration) {
    return Number(duration) > 0 ? Math.max(0, Math.min(1, (Number(position) || 0) / duration)) : 0
}
function pollInterval(visible, playing, seeking, sleeping, hasSession) {
    if (visible || playing || seeking || sleeping) return 1500
    return hasSession ? 6000 : 12000
}
