.pragma library

// Music stays on Search; spoken categories open their existing results page.
function spokenRequest(category, query) {
    var text = String(query || "").trim()
    var kind = ["", "audiobook", "show", "episode"][category]
    if (!text || !kind) return null
    return {kind: kind, savedMode: false, submittedQuery: text}
}

// Search filtering is local to the loaded pages. Token matching includes
// titles, performers, albums and playlist owners without extra API requests.
function musicText(row) {
    var item = row.item || {};
    var artists = item.artists || (item.album && item.album.artists) || [];
    var names = Array.isArray(artists) ? artists.map(function(a){return a && a.name || "";}).join(" ") : "";
    return [row.name, item.name, names, item.album && item.album.name,
        item.owner && (item.owner.display_name || item.owner.id),
        Array.isArray(item.genres) ? item.genres.join(" ") : ""].filter(Boolean).join(" ").toLowerCase();
}
function filterMusicRows(rows, query, sortOrder) {
    var words = String(query || "").toLowerCase().trim().split(/\s+/).filter(Boolean);
    var result = rows.filter(function(row) {
        var text = musicText(row);
        return words.every(function(word){return text.indexOf(word) >= 0;});
    });
    if (sortOrder === 1 || sortOrder === 2) result.sort(function(a,b) {
        return (sortOrder === 1 ? 1 : -1) * String(a.name || "").toLowerCase().localeCompare(String(b.name || "").toLowerCase());
    });
    return result;
}
