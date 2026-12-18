.pragma library

function unit(value) {
    return Number.isFinite(value) ? Math.min(1, Math.max(0, value)) : 0
}

function empty() {
    return { at: -1, bass: 0, level: 0, hit: 0 }
}

function sample(old, bins, now, playing) {
    if (!playing || !bins || bins.length < 4 || !Number.isFinite(now))
        return empty()

    const a = unit(bins[0]), b = unit(bins[1]), c = unit(bins[2]), d = unit(bins[3])
    const magnitude = Math.max(a, b, c, d)
    if (magnitude < 0.009)
        return empty()

    const previous = old || empty()
    const delta = previous.at < 0 ? 50 : Math.max(1, Math.min(120, now - previous.at))
    const bass = 0.67 * a + 0.33 * b
    const attack = unit((bass - previous.bass - 0.055) * 1.65)
    const base = previous.bass + (bass - previous.bass) * (1 - Math.exp(-delta / 230))
    return {
        at: now,
        bass: base,
        level: previous.level + (magnitude - previous.level) * (1 - Math.exp(-delta / 140)),
        hit: Math.max(attack, previous.hit * Math.exp(-delta / 210))
    }
}

// Work on a 32-pixel square sampled from the current loaded cover, not on audio frames.
function coverTint(pixels, width, height) {
    if (!pixels || pixels.length < width * height * 4 || width < 4 || height < 4)
        return null

    const bins = Array.from({ length: 18 }, () => ({ weight: 0, count: 0, x: 0, y: 0, s: 0, v: 0 }))
    const insetX = Math.floor(width * 0.14)
    const insetY = Math.floor(height * 0.14)
    let area = 0
    for (let j = insetY; j < height - insetY; ++j) {
        for (let i = insetX; i < width - insetX; ++i) {
            const offset = (j * width + i) * 4
            if (pixels[offset + 3] < 160) continue
            ++area
            const r = pixels[offset] / 255, g = pixels[offset + 1] / 255, b = pixels[offset + 2] / 255
            const value = Math.max(r, g, b)
            const chroma = value - Math.min(r, g, b)
            if (value < 0.19 || chroma < 0.105 || chroma / value < 0.24) continue
            const sat = chroma / value
            let hue = (r === value ? (g - b) / chroma : g === value ? 2 + (b - r) / chroma : 4 + (r - g) / chroma) / 6
            if (hue < 0) hue += 1
            const bin = bins[Math.round(hue * bins.length) % bins.length]
            const weight = sat * Math.sqrt(value)
            const angle = hue * 2 * Math.PI
            bin.weight += weight
            ++bin.count
            bin.x += Math.cos(angle) * weight
            bin.y += Math.sin(angle) * weight
            bin.s += sat * weight
            bin.v += value * weight
        }
    }

    const count = bins.length
    let best = null
    for (let i = 0; i < count; ++i) {
        const a = bins[(i + count - 1) % count], b = bins[i], c = bins[(i + 1) % count]
        const weight = b.weight + 0.55 * (a.weight + c.weight)
        if (weight <= 0 || (best !== null && weight <= best.weight)) continue
        best = { weight, a, b, c }
    }
    if (area < 24 || best === null || best.a.count + best.b.count + best.c.count < Math.max(12, area * 0.09))
        return null

    const { a, b, c, weight } = best
    const mean = key => (b[key] + 0.55 * (a[key] + c[key])) / weight
    const hue = (Math.atan2(mean("y"), mean("x")) / (2 * Math.PI) + 1) % 1
    const saturation = Math.min(0.85, Math.max(0.40, mean("s")))
    const value = Math.min(0.94, Math.max(0.62, mean("v")))
    const at = offset => {
        const k = (offset + hue * 6) % 6
        return value - value * saturation * Math.max(0, Math.min(k, 4 - k, 1))
    }
    return [at(5), at(3), at(1)]
}
