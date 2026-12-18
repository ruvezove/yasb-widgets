var DEFAULT_THRESHOLDS = {
    nvmeWarnTemp: 70, nvmeCritTemp: 80,
    ssdWarnTemp: 60, ssdCritTemp: 70,
    hddWarnTemp: 50, hddCritTemp: 55,
    lifeWarn: 20, lifeCrit: 10,
    spareMargin: 10,
    usedWarn: 90, usedCrit: 95,
}

var SETTING_DEFAULTS = {
    barVolume: "C", updateSeconds: 60, popupSeconds: 5, lhm: true, lhmPort: 8085,
    nvmeWarnTemp: 70, nvmeCritTemp: 80, ssdWarnTemp: 60, ssdCritTemp: 70, hddWarnTemp: 50, hddCritTemp: 55,
    lifeWarn: 20, lifeCrit: 10, spareMargin: 10, usedWarn: 90, usedCrit: 95,
}

var SETTING_RANGES = {
    updateSeconds: [10, 3600], popupSeconds: [1, 60], lhmPort: [1, 65535],
    nvmeWarnTemp: [30, 100], nvmeCritTemp: [30, 100], ssdWarnTemp: [30, 100], ssdCritTemp: [30, 100],
    hddWarnTemp: [30, 100], hddCritTemp: [30, 100], lifeWarn: [0, 100], lifeCrit: [0, 100], spareMargin: [0, 100],
    usedWarn: [1, 100], usedCrit: [1, 100],
}

function pickSetting(key, from, fallback) {
    var value = from[key]
    if (SETTING_RANGES[key] !== undefined) {
        if (typeof value !== "number" || !isFinite(value))
            return fallback[key]
        return Math.min(SETTING_RANGES[key][1], Math.max(SETTING_RANGES[key][0], Math.round(value)))
    }
    if (typeof SETTING_DEFAULTS[key] === "boolean")
        return typeof value === "boolean" ? value : fallback[key]
    return typeof value === "string" && /^[A-Za-z]:?$/.test(value.trim()) ? value.trim().charAt(0).toUpperCase()
        : fallback[key]
}

function isPlainObject(value) {
    return value !== null && typeof value === "object" && !Array.isArray(value)
}

function ownSettings(settings) {
    var own = {}
    for (var key in SETTING_DEFAULTS)
        own[key] = settings[key]
    own.updateSeconds = settings.updateInterval / 1000
    own.popupSeconds = settings.popupInterval / 1000
    var url = typeof settings.lhmUrl === "string" ? settings.lhmUrl : ""
    own.lhm = url !== ""
    var port = /^https?:\/\/[^\/:]+:(\d+)/.exec(url)
    own.lhmPort = port ? Number(port[1]) : SETTING_DEFAULTS.lhmPort
    return own
}

function resolveSettings(user, base) {
    var section = isPlainObject(user) ? user : {}
    var own = isPlainObject(base) ? base : {}
    var safe = {}
    var result = {}
    for (var key in SETTING_DEFAULTS) {
        safe[key] = pickSetting(key, own, SETTING_DEFAULTS)
        result[key] = pickSetting(key, section, safe)
    }
    ;["nvme", "ssd", "hdd"].forEach(function (kind) {
        result[kind + "CritTemp"] = Math.max(result[kind + "CritTemp"], result[kind + "WarnTemp"])
    })
    result.usedCrit = Math.max(result.usedCrit, result.usedWarn)
    result.lifeCrit = Math.min(result.lifeCrit, result.lifeWarn)
    return result
}

function lhmAddress(user, ownUrl, resolved) {
    var section = isPlainObject(user) ? user : {}
    if (section.lhm === undefined && section.lhmPort === undefined)
        return typeof ownUrl === "string" ? ownUrl : ""
    return resolved.lhm ? "http://localhost:" + resolved.lhmPort + "/data.json" : ""
}

function volumeChoices(disks, chosen, missingLabel) {
    var choices = []
    ;(Array.isArray(disks) ? disks : []).forEach(function (disk) {
        ;(disk.volumes || []).forEach(function (volume) {
            var letter = String(volume.letter).toUpperCase()
            if (letter !== "" && !choices.some(function (choice) { return choice.value === letter }))
                choices.push({ value: letter, label: volume.label ? letter + ": " + volume.label : letter + ":" })
        })
    })
    choices.sort(function (a, b) { return a.value < b.value ? -1 : a.value > b.value ? 1 : 0 })
    if (chosen && !choices.some(function (choice) { return choice.value === chosen }))
        choices.unshift({ value: chosen, label: chosen + ": (" + missingLabel + ")" })
    return choices
}

var SENSORS = {
    "Composite Temperature": "temperature",
    "Temperature": "temperature",
    "Warning Temperature": "warningTemperature",
    "Critical Temperature": "criticalTemperature",
    "Life": "life",
    "Available Spare": "availableSpare",
    "Available Spare Threshold": "spareThreshold",
    "Power On Hours": "powerOnHours",
    "Data Written": "dataWrittenGB",
}

var SENSOR_KEYS = ["temperature", "warningTemperature", "criticalTemperature", "life", "availableSpare",
    "spareThreshold", "powerOnHours", "dataWrittenGB"]

var RANK = { ok: 0, warning: 1, critical: 2 }

function worse(a, b) {
    return RANK[b] > RANK[a] ? b : a
}

function numberIn(text) {
    var match = String(text === undefined || text === null ? "" : text).match(/-?\d+(?:[.,]\d+)?/)
    return match ? parseFloat(match[0].replace(",", ".")) : null
}

function parseLhm(root) {
    var drives = []

    function collect(node, drive) {
        var children = node.Children || []
        for (var i = 0; i < children.length; i++) {
            var child = children[i]
            var key = child.SensorId ? SENSORS[child.Text] : undefined
            if (key && drive[key] === undefined) {
                var value = numberIn(child.Value)
                if (value !== null)
                    drive[key] = value
            }
            collect(child, drive)
        }
    }

    function visit(node) {
        var id = /^\/(nvme|ssd|hdd)\/(\d+)$/.exec(node.HardwareId || "")
        if (id) {
            var drive = { kind: id[1], index: Number(id[2]), model: String(node.Text || "").trim() }
            collect(node, drive)
            drives.push(drive)
            return
        }
        var children = node.Children || []
        for (var i = 0; i < children.length; i++)
            visit(children[i])
    }

    if (root && typeof root === "object")
        visit(root)
    return drives
}

function parseWindows(data) {
    return {
        disks: data && Array.isArray(data.disks) ? data.disks : [],
        volumes: data && Array.isArray(data.volumes) ? data.volumes : [],
    }
}

function normalized(model) {
    return String(model || "").trim().toLowerCase().replace(/\s+/g, " ")
}

function sameModel(a, b) {
    var x = normalized(a)
    var y = normalized(b)
    return x !== "" && y !== "" && (x === y || x.indexOf(y) >= 0 || y.indexOf(x) >= 0)
}

function kindOf(disk, match) {
    if (match)
        return match.kind
    if (disk.busType === "NVMe")
        return "nvme"
    if (disk.mediaType === "HDD")
        return "hdd"
    if (disk.mediaType === "SSD")
        return "ssd"
    return "other"
}

function join(windows, lhmDrives) {
    var unused = lhmDrives.slice()
    var disks = windows.disks.map(function (disk) {
        var match = null
        for (var i = 0; i < unused.length && !match; i++)
            if (unused[i].index === disk.number && sameModel(unused[i].model, disk.model))
                match = unused[i]
        for (var j = 0; j < unused.length && !match; j++)
            if (sameModel(unused[j].model, disk.model))
                match = unused[j]
        if (match)
            unused.splice(unused.indexOf(match), 1)
        var sensors = {}
        if (match)
            SENSOR_KEYS.forEach(function (key) {
                if (match[key] !== undefined)
                    sensors[key] = match[key]
            })
        var volumes = windows.volumes.filter(function (volume) { return volume.disk === disk.number })
            .sort(function (a, b) { return a.letter < b.letter ? -1 : a.letter > b.letter ? 1 : 0 })
        return {
            activity: activityText(disk.activity), number: disk.number, model: String(disk.model || "").replace(/^Removable drive \(/, "Съёмный диск ("), mediaType: disk.mediaType, busType: disk.busType,
            health: disk.health, size: disk.size, kind: kindOf(disk, match), detailed: match !== null,
            sensors: sensors, volumes: volumes,
            system: volumes.some(function (volume) { return String(volume.letter).toUpperCase() === "C" }),
        }
    })
    return disks.sort(function (a, b) {
        return a.system !== b.system ? (a.system ? -1 : 1) : a.number - b.number
    })
}

function withDefaults(thresholds) {
    var result = {}
    for (var key in DEFAULT_THRESHOLDS)
        result[key] = thresholds && typeof thresholds[key] === "number" ? thresholds[key] : DEFAULT_THRESHOLDS[key]
    return result
}

function temperatureLimits(disk, t) {
    var s = disk.sensors
    if (disk.kind === "nvme")
        return {
            warning: s.warningTemperature > 0 ? s.warningTemperature : t.nvmeWarnTemp,
            critical: s.criticalTemperature > 0 ? s.criticalTemperature : t.nvmeCritTemp,
        }
    if (disk.kind === "hdd")
        return { warning: t.hddWarnTemp, critical: t.hddCritTemp }
    return { warning: t.ssdWarnTemp, critical: t.ssdCritTemp }
}

function evaluateDisk(disk, t) {
    var state = "ok"
    var reasons = []
    function flag(level, text) {
        state = worse(state, level)
        reasons.push({ level: level, text: text })
    }
    var s = disk.sensors || {}
    if (disk.health === "Unhealthy")
        flag("critical", "Windows сообщает о неисправности диска")
    else if (disk.health === "Warning")
        flag("warning", "Windows сообщает о проблеме с диском")
    if (typeof s.temperature === "number") {
        var limits = temperatureLimits(disk, t)
        if (s.temperature >= limits.critical)
            flag("critical", "Температура " + Math.round(s.temperature) + " °C, порог " + limits.critical + " °C")
        else if (s.temperature >= limits.warning)
            flag("warning", "Температура " + Math.round(s.temperature) + " °C, порог " + limits.warning + " °C")
    }
    if (typeof s.life === "number") {
        if (s.life < t.lifeCrit)
            flag("critical", Math.round(s.life) + "% ресурса, ниже порога " + t.lifeCrit + "%")
        else if (s.life < t.lifeWarn)
            flag("warning", Math.round(s.life) + "% ресурса, ниже порога " + t.lifeWarn + "%")
    }
    if (typeof s.availableSpare === "number" && typeof s.spareThreshold === "number") {
        if (s.availableSpare <= s.spareThreshold)
            flag("critical", "Резерв " + s.availableSpare + "%, достигнут порог диска " + s.spareThreshold + "%")
        else if (s.availableSpare < s.spareThreshold + t.spareMargin)
            flag("warning", "Резерв " + s.availableSpare + "%, близко к порогу диска " + s.spareThreshold + "%")
    }
    reasons.sort(function (a, b) { return RANK[b.level] - RANK[a.level] })
    return { state: state, reasons: reasons }
}

function usedPercent(volume) {
    return volume.size > 0 ? Math.round((volume.size - volume.free) / volume.size * 100) : 0
}

function evaluateVolume(volume, t) {
    var used = volume.size > 0 ? (volume.size - volume.free) / volume.size * 100 : 0
    var level = used >= t.usedCrit ? "critical" : used >= t.usedWarn ? "warning" : "ok"
    var reasons = level === "ok" ? [] : [{ level: level, text: volume.letter + ": занято " + Math.round(used) + "%" }]
    return { state: level, reasons: reasons }
}

function evaluate(disks, thresholds) {
    var t = withDefaults(thresholds)
    var state = "ok"
    var evaluated = disks.map(function (disk) {
        var status = evaluateDisk(disk, t)
        state = worse(state, status.state)
        var volumes = disk.volumes.map(function (volume) {
            var volumeStatus = evaluateVolume(volume, t)
            state = worse(state, volumeStatus.state)
            return Object.assign({}, volume, { status: volumeStatus, usedPercent: usedPercent(volume) })
        })
        return Object.assign({}, disk, { status: status, volumes: volumes })
    })
    return { state: state, disks: evaluated }
}

function firstReason(report) {
    if (report.state === "ok")
        return ""
    for (var i = 0; i < report.disks.length; i++) {
        var disk = report.disks[i]
        var all = disk.status.reasons.concat.apply(disk.status.reasons,
            disk.volumes.map(function (volume) { return volume.status.reasons }))
        for (var j = 0; j < all.length; j++)
            if (all[j].level === report.state)
                return all[j].text
    }
    return ""
}

function findVolume(disks, letter) {
    var wanted = String(letter || "").toUpperCase()
    for (var i = 0; i < disks.length; i++)
        for (var j = 0; j < disks[i].volumes.length; j++)
            if (String(disks[i].volumes[j].letter).toUpperCase() === wanted)
                return disks[i].volumes[j]
    return null
}

function barLabel(volume) {
    return volume ? volume.letter + ": " + volume.usedPercent + "%" : ""
}

function activityText(value) {
    return String(value || "")
        .replace(/^Read \/ write in MiB\/s\s*\/\s*(\d+) samples$/gm, "Чтение / запись, МиБ/с · замеров: $1")
        .replace(/^Peak\s+/gm, "Пик: ")
        .replace(/^Average\s+/gm, "Среднее: ")
        .replace(/( {2})Connected(?=\r?$)/gm, "$1Подключён")
        .replace(/( {2})Disconnected(?=\r?$)/gm, "$1Отключён")
}

function formatBytes(bytes) {
    var units = ["Б", "КиБ", "МиБ", "ГиБ", "ТиБ", "ПиБ"]
    var value = Math.max(0, Number(bytes) || 0)
    var unit = 0
    while (value >= 1024 && unit < units.length - 1) {
        value /= 1024
        unit++
    }
    var shown = value >= 100 || unit === 0 ? Math.round(value) : Math.round(value * 10) / 10
    return shown + " " + units[unit]
}

function plural(count, forms) {
    var last = count % 10, lastTwo = count % 100
    var index = lastTwo >= 11 && lastTwo <= 14 ? 2 : last === 1 ? 0 : last >= 2 && last <= 4 ? 1 : 2
    return count + " " + forms[index]
}

function formatHours(hours) {
    var whole = Math.max(0, Math.floor(hours))
    if (whole < 24)
        return plural(whole, ["час", "часа", "часов"])
    var days = Math.floor(whole / 24)
    var years = Math.floor(days / 365)
    var rest = days % 365
    var parts = []
    if (years > 0)
        parts.push(plural(years, ["год", "года", "лет"]))
    if (rest > 0 || years === 0)
        parts.push(plural(rest, ["день", "дня", "дней"]))
    return parts.join(" ")
}

function formatWritten(gigabytes) {
    return gigabytes >= 1000 ? Math.round(gigabytes / 100) / 10 + " ТБ" : Math.round(gigabytes) + " ГБ"
}

function describeKind(disk) {
    if (disk.kind === "nvme")
        return "NVMe SSD"
    if (disk.kind === "hdd")
        return disk.busType ? disk.busType + " HDD" : "HDD"
    if (disk.kind === "ssd")
        return disk.busType ? disk.busType + " SSD" : "SSD"
    return disk.busType || disk.mediaType || ""
}

function volumeName(volume) {
    return volume.label ? volume.letter + ": " + volume.label : volume.letter + ":"
}

function volumeText(volume) {
    return volume.removable ? formatBytes(volume.size - volume.free) + " занято из " + formatBytes(volume.size)
        : formatBytes(volume.free) + " свободно из " + formatBytes(volume.size)
}

function stateLabel(state) {
    return state === "critical" ? "Критично" : state === "warning" ? "Warning" : "В норме"
}

function readings(disk) {
    var s = disk.sensors || {}
    var list = []
    if (typeof s.temperature === "number")
        list.push({ label: "Температура", value: Math.round(s.temperature) + " °C" })
    if (typeof s.life === "number")
        list.push({ label: "Ресурс", value: Math.round(s.life) + "%" })
    if (typeof s.availableSpare === "number")
        list.push({ label: "Резерв", value: Math.round(s.availableSpare) + "%" })
    if (typeof s.powerOnHours === "number")
        list.push({ label: "Наработка", value: formatHours(s.powerOnHours) })
    if (typeof s.dataWrittenGB === "number")
        list.push({ label: "Записано", value: formatWritten(s.dataWrittenGB) })
    return list
}

function luminance(color) {
    function channel(value) {
        return value <= 0.04045 ? value / 12.92 : Math.pow((value + 0.055) / 1.055, 2.4)
    }
    return 0.2126 * channel(color.r) + 0.7152 * channel(color.g) + 0.0722 * channel(color.b)
}

function contrast(first, second) {
    var a = luminance(first)
    var b = luminance(second)
    return (Math.max(a, b) + 0.05) / (Math.min(a, b) + 0.05)
}

function readable(color, background, minimum, fallback) {
    return contrast(color, background) >= minimum ? color : fallback
}

if (typeof module !== "undefined")
    module.exports = {
        DEFAULT_THRESHOLDS, parseLhm, parseWindows, join, evaluate, firstReason, findVolume, barLabel, formatBytes,
        formatHours, formatWritten, describeKind, volumeName, volumeText, stateLabel, readings, luminance, contrast,
        readable, SETTING_DEFAULTS, ownSettings, resolveSettings, lhmAddress, volumeChoices,
    }
