.pragma library

// Music stays on Search; spoken categories open their existing results page.
function spokenRequest(category, query) {
    var text = String(query || "").trim()
    var kind = ["", "audiobook", "show", "episode"][category]
    if (!text || !kind) return null
    return {kind: kind, savedMode: false, submittedQuery: text}
}
