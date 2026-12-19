.pragma library

// Music stays on Search; spoken categories open their existing results page.
function spokenRequest(category, query) {
    var text = String(query || "").trim()
    if (!text || (category !== 1 && category !== 2)) return null
    return {kind: category === 1 ? "audiobook" : "show",
            savedMode: false, submittedQuery: text}
}
