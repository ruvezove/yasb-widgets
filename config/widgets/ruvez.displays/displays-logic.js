var LAYOUTS = ["extend", "clone", "single", "other"]
var DEFAULT_FIRST = "extend"
var DEFAULT_SECOND = "only:main"

function isObject(value) {
    return value !== null && typeof value === "object" && !Array.isArray(value)
}

var ROTATIONS = [0, 90, 180, 270]

function positiveInt(value) {
    return typeof value === "number" && isFinite(value) && value > 0 && Math.floor(value) === value
}

function byHighest(a, b) {
    return b - a
}

function parseDisplay(monitor) {
    if (monitor.active !== true || !isObject(monitor.mode) || !Array.isArray(monitor.modes))
        return null
    var mode = monitor.mode
    if (!positiveInt(mode.width) || !positiveInt(mode.height) || !positiveInt(mode.rate))
        return null
    var modes = []
    monitor.modes.forEach(function (entry) {
        if (!isObject(entry) || !positiveInt(entry.width) || !positiveInt(entry.height) || !Array.isArray(entry.rates))
            return
        var rates = entry.rates.filter(function (rate) { return positiveInt(rate) }).sort(byHighest)
        if (rates.length > 0)
            modes.push({ width: entry.width, height: entry.height, rates: rates })
    })
    var native = isObject(monitor.native) && positiveInt(monitor.native.width) && positiveInt(monitor.native.height)
        ? { width: monitor.native.width, height: monitor.native.height } : null
    var hdr = isObject(monitor.hdr) ? monitor.hdr : {}
    return {
        width: mode.width,
        height: mode.height,
        rate: mode.rate,
        hz: typeof mode.hz === "number" && isFinite(mode.hz) && mode.hz > 0 ? mode.hz : mode.rate,
        rotation: ROTATIONS.indexOf(monitor.rotation) >= 0 ? monitor.rotation : 0,
        hdrSupported: hdr.supported === true,
        hdrOn: hdr.on === true,
        modes: modes,
        native: native,
    }
}

function parsePending(value) {
    if (!isObject(value) || typeof value.id !== "string" || value.id === ""
            || typeof value.deadline !== "number" || !isFinite(value.deadline))
        return null
    return { id: value.id, label: typeof value.label === "string" ? value.label : "", deadline: value.deadline }
}

function parsePosition(value) {
    if (!isObject(value) || typeof value.x !== "number" || typeof value.y !== "number" || !isFinite(value.x)
        || !isFinite(value.y))
        return null
    return { x: value.x, y: value.y }
}

function parseState(text) {
    var parsed
    try {
        parsed = JSON.parse(text)
    } catch (error) {
        return { ok: false, state: null, error: "The helper's output isn't JSON" }
    }
    if (!isObject(parsed))
        return { ok: false, state: null, error: "The helper's output isn't an object" }
    if (typeof parsed.error === "string")
        return { ok: false, state: null, error: parsed.error }
    if (LAYOUTS.indexOf(parsed.layout) < 0 || !Array.isArray(parsed.monitors))
        return { ok: false, state: null, error: "The helper's output has no layout or monitors" }
    var monitors = []
    for (var i = 0; i < parsed.monitors.length; i++) {
        var monitor = parsed.monitors[i]
        if (!isObject(monitor) || typeof monitor.id !== "string" || monitor.id === "")
            return { ok: false, state: null, error: "Монитор " + (i + 1) + " in the helper's output has no id" }
        monitors.push({
            id: monitor.id,
            name: typeof monitor.name === "string" && monitor.name !== "" ? monitor.name : "Монитор " + (i + 1),
            connection: typeof monitor.connection === "string" ? monitor.connection : "",
            active: monitor.active === true,
            main: monitor.main === true,
            hmonitor: typeof monitor.hmonitor === "number" && isFinite(monitor.hmonitor) ? monitor.hmonitor : 0,
            position: parsePosition(monitor.position),
            alias: "",
            display: parseDisplay(monitor),
        })
    }
    return { ok: true, state: { layout: parsed.layout, monitors: monitors, pending: parsePending(parsed.pending) },
        error: "" }
}

function errorText(errorOutput, fallback) {
    var lines = String(errorOutput === undefined || errorOutput === null ? "" : errorOutput).split(/\r?\n/)
    for (var i = 0; i < lines.length; i++) {
        var line = lines[i].trim()
        if (line === "")
            continue
        try {
            var parsed = JSON.parse(line)
            if (isObject(parsed) && typeof parsed.error === "string")
                return parsed.error
        } catch (error) {
        }
    }
    return fallback
}

function displayError(errorOutput, fallback) {
    var detail = errorText(errorOutput, "")
    if (/already waiting for Keep/.test(detail)) return "Сначала подтвердите предыдущие изменения"
    if (/safety timer didn't start/.test(detail)) return "Таймер отмены не запустился. Настройки не изменены"
    if (/Another program has the display settings file open/.test(detail)) return "Файл настроек занят. Попробуйте ещё раз"
    if (/No change is waiting for Keep/.test(detail)) return "Нет изменений для подтверждения"
    if (/No connected monitor|names no monitor/.test(detail)) return "Монитор не подключён"
    if (/doesn't support HDR/.test(detail)) return "Монитор не поддерживает HDR"
    if (/has no .* (mode|Hz at)/.test(detail)) return "Монитор не поддерживает выбранное разрешение или частоту"
    if (/No monitor is on| is off$/.test(detail)) return "Экран выключен"
    return fallback || "Ошибка настроек экрана"
}

function byPosition(state) {
    return monitorsOf(state).filter(function (monitor) { return monitor.active && monitor.position !== null })
        .sort(function (a, b) { return a.position.x - b.position.x || a.position.y - b.position.y })
}

function rememberOrder(state, remembered) {
    var order = Array.isArray(remembered)
        ? remembered.filter(function (id) { return typeof id === "string" && id !== "" }) : []
    var placed = byPosition(state).map(function (monitor) { return monitor.id })
    if (placed.length < 2)
        return order
    var known = placed.every(function (id) { return order.indexOf(id) >= 0 })
    if (!known)
        return placed.concat(order.filter(function (id) { return placed.indexOf(id) < 0 }))
    var result = order.slice()
    var next = 0
    for (var i = 0; i < result.length; i++) {
        if (placed.indexOf(result[i]) >= 0)
            result[i] = placed[next++]
    }
    return result
}

function parseOrder(text) {
    try {
        var parsed = JSON.parse(text)
        return Array.isArray(parsed) ? parsed.filter(function (id) { return typeof id === "string" && id !== "" }) : []
    } catch (error) {
        return []
    }
}

function parseAliases(text) {
    try {
        var parsed = JSON.parse(text)
        if (!isObject(parsed) || Array.isArray(parsed))
            return {}
        var result = {}
        for (var id in parsed) {
            if (typeof parsed[id] === "string" && parsed[id].trim() !== "")
                result[id] = parsed[id].trim()
        }
        return result
    } catch (error) {
        return {}
    }
}

function setAlias(aliases, id, name) {
    var result = {}
    if (isObject(aliases)) {
        for (var key in aliases)
            result[key] = aliases[key]
    }
    var trimmed = typeof name === "string" ? name.trim() : ""
    if (trimmed === "")
        delete result[id]
    else
        result[id] = trimmed
    return result
}

function arrange(state, order) {
    if (!isObject(state))
        return state
    var ids = Array.isArray(order) ? order : []
    var list = monitorsOf(state)
    var placed = byPosition(state).map(function (monitor) { return monitor.id })
    function rank(monitor) {
        var known = ids.indexOf(monitor.id)
        if (known >= 0)
            return known
        var position = placed.indexOf(monitor.id)
        return ids.length + (position >= 0 ? position : placed.length + list.indexOf(monitor))
    }
    var sorted = list.slice().sort(function (a, b) { return rank(a) - rank(b) })
    return { layout: state.layout, monitors: sorted, pending: state.pending }
}

function withAliases(state, aliases) {
    if (!isObject(state) || !isObject(aliases))
        return state
    var monitors = monitorsOf(state).map(function (monitor) {
        var alias = aliases[monitor.id]
        var copy = {}
        for (var key in monitor)
            copy[key] = monitor[key]
        copy.alias = typeof alias === "string" ? alias.trim() : ""
        return copy
    })
    return { layout: state.layout, monitors: monitors, pending: state.pending }
}

function monitorsOf(state) {
    return isObject(state) && Array.isArray(state.monitors) ? state.monitors : []
}

function activeMonitors(state) {
    return monitorsOf(state).filter(function (monitor) { return monitor.active })
}

function indexOf(state, id) {
    var list = monitorsOf(state)
    for (var i = 0; i < list.length; i++) {
        if (list[i].id === id)
            return i
    }
    return -1
}

function find(state, id) {
    var index = indexOf(state, id)
    return index >= 0 ? monitorsOf(state)[index] : null
}

function displayOf(state, id) {
    var monitor = find(state, id)
    return monitor && isObject(monitor.display) ? monitor.display : null
}

function mainMonitor(state) {
    var list = monitorsOf(state)
    for (var i = 0; i < list.length; i++) {
        if (list[i].main)
            return list[i]
    }
    var on = activeMonitors(state)
    return on.length > 0 ? on[0] : null
}

function displayName(state, monitor) {
    if (typeof monitor.alias === "string" && monitor.alias !== "")
        return monitor.alias
    var same = monitorsOf(state).filter(function (other) { return other.name === monitor.name }).length
    return same > 1 ? monitor.name + " (" + (indexOf(state, monitor.id) + 1) + ")" : monitor.name
}

function cardTip(state, monitor) {
    return "Монитор " + (indexOf(state, monitor.id) + 1) + " слева в настройках экрана Windows,"
        + " где номер может отличаться.\nПКМ: переименовать"
}

function subtitle(state, monitor) {
    var parts = ["Монитор " + (indexOf(state, monitor.id) + 1)]
    if (monitor.connection !== "")
        parts.push(({ Internal: "Встроенный", Wireless: "Беспроводной" })[monitor.connection] || monitor.connection)
    if (!monitor.active)
        parts.push("Выключен")
    else if (monitor.main)
        parts.push("Основной экран")
    return parts.join(" · ")
}

function current(state) {
    var list = monitorsOf(state)
    var on = activeMonitors(state)
    if (on.length === 0)
        return ""
    if (state.layout === "single" && on.length === 1)
        return "only:" + on[0].id
    if (on.length === list.length && (state.layout === "extend" || state.layout === "clone"))
        return state.layout
    return ""
}

function tiles(state) {
    var list = monitorsOf(state)
    if (list.length < 2)
        return []
    var result = [
        { value: "extend", label: "Расширение", title: "Расширение", screens: list.map(function () { return true }) },
        { value: "clone", label: "Дублирование", title: "Дублирование", screens: [true] },
    ]
    list.forEach(function (monitor) {
        var short = typeof monitor.alias === "string" && monitor.alias !== "" ? monitor.alias
            : String(indexOf(state, monitor.id) + 1)
        result.push({
            value: "only:" + monitor.id,
            label: "Только " + short,
            title: "Только " + displayName(state, monitor),
            monitor: monitor.id,
            screens: list.map(function (other) { return other.id === monitor.id }),
        })
    })
    return result
}

function label(state, value) {
    if (value === "extend")
        return "Расширение"
    if (value === "clone")
        return "Дублирование"
    if (value === "only:main")
        return "Только основной экран"
    if (typeof value === "string" && value.indexOf("only:") === 0) {
        var monitor = find(state, value.slice(5))
        return monitor ? "Только " + displayName(state, monitor) : "Монитор не подключён"
    }
    return "Свой режим"
}

function layoutName(state) {
    if (!isObject(state))
        return "Экраны"
    var on = activeMonitors(state)
    if (state.layout === "extend")
        return "Расширение"
    if (state.layout === "clone")
        return "Дублирование"
    if (state.layout === "single" && on.length === 1)
        return "Только " + displayName(state, on[0])
    return "Свой режим"
}

function resolve(state, value) {
    if (value === "extend" || value === "clone")
        return value
    if (value === "only:main") {
        var main = mainMonitor(state)
        return main ? "only:" + main.id : ""
    }
    if (typeof value === "string" && value.indexOf("only:") === 0)
        return find(state, value.slice(5)) ? value : ""
    return ""
}

function swapPair(state, first, second) {
    var a = resolve(state, typeof first === "string" ? first : DEFAULT_FIRST)
    var b = resolve(state, typeof second === "string" ? second : DEFAULT_SECOND)
    if (a !== "" && b !== "")
        return { first: a, second: b, fellBack: false }
    return { first: resolve(state, DEFAULT_FIRST), second: resolve(state, DEFAULT_SECOND), fellBack: true }
}

function swapTarget(state, first, second) {
    if (monitorsOf(state).length < 2)
        return { layout: "", fellBack: false }
    var pair = swapPair(state, first, second)
    var now = current(state)
    var target = now === pair.first ? pair.second : pair.first
    return { layout: target === now ? "" : target, fellBack: pair.fellBack }
}

function prefsItems(state) {
    var choices = [
        { value: "extend", label: "Расширение" },
        { value: "clone", label: "Дублирование" },
        { value: "only:main", label: "Только основной экран" },
    ]
    monitorsOf(state).forEach(function (monitor) {
        choices.push({ value: "only:" + monitor.id, label: "Только " + displayName(state, monitor) })
    })
    return [
        { label: "Режимы переключения по ПКМ", key: "swapFirst", type: "choice", default: DEFAULT_FIRST,
          choices: choices },
        { label: "и", key: "swapSecond", type: "choice", default: DEFAULT_SECOND, choices: choices },
    ]
}

function customLayout(state, id, on) {
    var ids = monitorsOf(state)
        .filter(function (monitor) { return monitor.id === id ? on : monitor.active })
        .map(function (monitor) { return monitor.id })
    return ids.length === 0 ? "" : "custom:" + ids.join(",")
}

function iconFor(state, icons, error) {
    if (typeof error === "string" && error !== "")
        return icons.unknown
    if (!isObject(state))
        return icons.unknown
    if (state.layout === "extend")
        return icons.extend
    if (state.layout === "clone")
        return icons.clone
    if (state.layout === "single")
        return icons.single
    return icons.unknown
}

function tooltip(state, swap) {
    var text = layoutName(state)
    if (swap.layout !== "")
        text += ". ПКМ: " + label(state, swap.layout)
    if (swap.fellBack)
        text += ". Выбранный монитор отключён. ПКМ переключает между расширением и основным экраном."
    return text
}

function switchError(state, layout) {
    if (typeof layout === "string" && layout.indexOf("custom:") === 0)
        return "Windows не удалось включить или выключить монитор"
    return "Windows не удалось переключить режим: " + label(state, layout)
}

function resolutionLabel(width, height) {
    return width + " × " + height
}

function modeTable(display) {
    if (!isObject(display) || !Array.isArray(display.modes))
        return []
    var native = isObject(display.native) ? display.native : null
    return display.modes.slice()
        .sort(function (a, b) { return b.width * b.height - a.width * a.height || b.width - a.width })
        .map(function (entry) {
            var recommended = native !== null && entry.width === native.width && entry.height === native.height
            return {
                value: entry.width + "x" + entry.height,
                width: entry.width,
                height: entry.height,
                rates: entry.rates,
                label: resolutionLabel(entry.width, entry.height) + (recommended ? " (рекомендуется)" : ""),
                recommended: recommended,
            }
        })
}

function rateLabel(rate, rates) {
    if (Array.isArray(rates) && rates.indexOf(rate + 1) >= 0)
        return Math.round((rate + 1) / 1.001 * 100) / 100 + " Гц"
    return rate + " Гц"
}

function rateFor(entry, currentRate) {
    if (!isObject(entry) || !Array.isArray(entry.rates) || entry.rates.length === 0)
        return 0
    return entry.rates.indexOf(currentRate) >= 0 ? currentRate : entry.rates[0]
}

function modeLabel(width, height, rate, rates) {
    return resolutionLabel(width, height) + " · " + rateLabel(rate, rates)
}

function orientations() {
    return [
        { value: 0, label: "Альбомная" },
        { value: 90, label: "Книжная" },
        { value: 180, label: "Альбомная (перевёрнутая)" },
        { value: 270, label: "Книжная (перевёрнутая)" },
    ]
}

function orientationLabel(degrees) {
    var list = orientations()
    for (var i = 0; i < list.length; i++) {
        if (list[i].value === degrees)
            return list[i].label
    }
    return list[0].label
}

function controlsFor(monitor) {
    var display = isObject(monitor) ? monitor.display : null
    var on = isObject(display) && monitor.active === true
    return { settings: on, hdr: on && display.hdrSupported === true, makeMain: on && monitor.main !== true }
}

function pendingState(pending, now) {
    if (!isObject(pending) || typeof pending.deadline !== "number")
        return { active: false, seconds: 0, expired: false }
    return {
        active: true,
        seconds: Math.max(0, Math.ceil((pending.deadline - now) / 1000)),
        expired: now >= pending.deadline,
    }
}

function iconShape(state, error) {
    if ((typeof error === "string" && error !== "") || !isObject(state))
        return "other"
    return state.layout === "extend" || state.layout === "clone" || state.layout === "single" ? state.layout : "other"
}

function refusalIsQuiet(errorOutput) {
    return String(errorOutput === undefined || errorOutput === null ? "" : errorOutput)
        .indexOf("No change is waiting for Keep") !== -1
}

function settingError(label) {
    return "Windows не удалось применить настройку: " + label
}

if (typeof module !== "undefined")
    module.exports = { parseState, errorText, displayError, refusalIsQuiet, monitorsOf, activeMonitors, displayName, rememberOrder,
        arrange, withAliases, parseAliases, setAlias, cardTip, parseOrder,
        subtitle, current, tiles, label, layoutName, swapPair, swapTarget, prefsItems, customLayout, iconFor, tooltip, switchError,
        resolutionLabel, modeTable, rateLabel, rateFor, modeLabel, orientations, orientationLabel, controlsFor,
        pendingState, iconShape, settingError, displayOf }
