.pragma library

function filter(entries, query) {
    const needle = query.trim().toLowerCase()
    if (!needle) return entries
    return entries.filter(item => ((item.driveLabel || "Local") + " " + item.name).toLowerCase().includes(needle))
}

function readHistory(text) {
    try {
        const result = JSON.parse(text)
        if (result && typeof result === "object" && !Array.isArray(result)) return result
    } catch (e) {}
    return {}
}

function record(text, key, now) {
    const result = readHistory(text)
    const previous = result[key]?.count
    const count = Number.isSafeInteger(previous) && previous > 0 ? previous : 0
    result[key] = {count: Math.min(count + 1, Number.MAX_SAFE_INTEGER), last: now}
    return JSON.stringify(result)
}

function byName(a, b) {
    return a.name.localeCompare(b.name)
}

function sortGroup(entries, mode, history, keyFor) {
    if (mode === "name") return entries.slice().sort(byName)
    const metric = mode === "recent" ? "last" : "count"
    return entries.map(item => {
        const value = history[keyFor(item)]?.[metric]
        return {item, value: Number.isFinite(value) && value > 0 ? value : 0}
    }).sort((a, b) => b.value - a.value || byName(a.item, b.item)).map(entry => entry.item)
}
