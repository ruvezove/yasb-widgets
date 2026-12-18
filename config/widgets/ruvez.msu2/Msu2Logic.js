.pragma library

function windowsFile(url) {
    const match = /^file:\/\/([^/]*)(\/.*)$/i.exec(String(url))
    if (!match) return ""
    try {
        const path = decodeURIComponent(match[2])
        if (!match[1] || match[1].toLowerCase() === "localhost")
            return /^\/[a-z]:\//i.test(path) ? path.slice(1).replace(/\//g, "\\") : ""
        return "\\\\" + match[1] + path.replace(/\//g, "\\")
    } catch (e) {
        return ""
    }
}

function lastLine(output) {
    return String(output ?? "").trim().split(/\r?\n/).pop().trim()
}

function connected(output) {
    return /^Connected on \S/.test(lastLine(output))
}

function endStatus(output, code) {
    const line = lastLine(output)
    if (line === "Disconnected") return {message: line, retry: 30000}
    if (line === "Choose a photo") return {message: line, retry: 0}
    if (connected(line)) return {message: "Reconnecting…", retry: code === 0 ? 100 : 3000}
    return {message: line || "Reconnecting…", retry: 3000}
}

function dimensions(pixels, orientation) {
    const longSide = pixels === 180 ? 180 : 160
    const shortSide = longSide === 180 ? 60 : 80
    return orientation % 2 === 1 ? {width: shortSide, height: longSide} : {width: longSide, height: shortSide}
}

function sentRate(output) {
    const value = String(output ?? "").trim()
    return /^\d+(\.\d+)?$/.test(value) ? value : ""
}

function previewFile(revision) {
    const match = /^([0-3]):[0-9a-f]{32}$/.exec(revision)
    if (!match) return ""
    return match[1] === "0" ? "MSU2.png" : "MSU2.preview-" + match[1] + ".png"
}

function rgbHex(color) {
    return [color.r, color.g, color.b].map(value =>
        Math.round(Math.min(1, Math.max(0, value)) * 255).toString(16).padStart(2, "0")
    ).join("")
}

function spectrumInfo(data, session, expectedBands) {
    try {
        const info = JSON.parse(data)
        if (!info || !session || info.session !== session || !Number.isFinite(info.sampleRate)
            || info.sampleRate <= 0 || !Array.isArray(info.bands) || info.bands.length !== expectedBands
            || expectedBands < 4 || expectedBands > 24)
            return null
        const nyquist = info.sampleRate / 2
        let previous = 0
        for (const band of info.bands) {
            if (!band || !Number.isFinite(band.low) || !Number.isFinite(band.high)
                || band.low < 0 || band.low + 0.001 < previous || band.high <= band.low
                || band.high > nyquist + 0.001)
                return null
            previous = band.high
        }
        return info
    } catch (e) {
        return null
    }
}

function frequencyLabel(hz) {
    return hz >= 1000 ? Number((hz / 1000).toFixed(2)) + " кГц" : Math.round(hz) + " Гц"
}

function bandAt(position, pixelWidth, count) {
    if (!Number.isFinite(position) || !Number.isFinite(pixelWidth) || !Number.isInteger(count)
        || count < 4 || count > 24 || position < 6 || position >= pixelWidth - 6)
        return -1
    const graphWidth = pixelWidth - 12
    for (let i = 0; i < count; i++)
        if (position < 6 + Math.floor(graphWidth * (i + 1) / count))
            return i
    return -1
}


function presenceReading(output, code) {
    const reading = lastLine(output)
    return code !== 0 ? null : reading === "present" ? true : reading === "missing" ? false : null
}

function localizedStatus(status) {
    const line = lastLine(status)
    const port = /^Connected on (COM[0-9]+)$/i.exec(line)
    if (port) return "Подключён к " + port[1]
    switch (line) {
    case "Choose a photo": return "Выберите фото"
    case "Disconnected": return "Мини-экран не подключён"
    case "Connecting:": return "Подключение…"
    case "Reconnecting:": return "Повторное подключение…"
    case "Paused": return "Пауза"
    case "Display timed out": return "Мини-экран не ответил вовремя"
    case "No MSU reply":
    case "No display response": return "Мини-экран не отвечает"
    case "Port busy or file inaccessible": return "Порт занят или нет доступа к файлу"
    default: return line ? "Не удалось вывести изображение" : "Ожидание…"
    }
}