.pragma library

const groupOrder = ["Web", "Terminal", "Recent", "AppsLocal", "AppsExternal", "StartMenu", "Folders", "Commands"]
const groupLabels = {
    Web: "Сайт", Terminal: "Командная строка", Recent: "Недавние",
    AppsLocal: "Ярлыки из «Приложений»", AppsExternal: "Ярлыки с носителей",
    StartMenu: "Ярлыки Windows", Folders: "Папки и диски", Commands: "Действия YASB"
}

function webAddress(query) {
    const value = String(query || "").trim()
    if (!value || value.length > 2048 || /%(?![a-f0-9]{2})/i.test(value))
        return ""
    const match = /^(?:(https?):\/\/)?([a-z0-9](?:[a-z0-9.-]{0,251}[a-z0-9])?)(?::([0-9]{1,5}))?([/?#][^\s<>\"\\\x00-\x1f\x7f]*)?$/i.exec(value)
    if (!match || (match[3] && (+match[3] < 1 || +match[3] > 65535)))
        return ""
    const labels = match[2].toLowerCase().split(".")
    if (!labels.every(label => /^[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?$/i.test(label)))
        return ""
    const tld = labels[labels.length - 1]
    const numeric = /^[0-9.]+$/.test(match[2])
    if (numeric && (labels.length !== 4 || labels.some(x => !/^(?:0|[1-9]\d{0,2})$/.test(x) || +x > 255)))
        return ""
    if (!match[1] && (labels.length < 2 || !/^(?:[a-z]{2,63}|xn--[a-z0-9-]{2,59})$/.test(tld)
        || /^(?:exe|lnk|bat|cmd|ps1|msi|msc|dll|txt|pdf|zip|png|jpg|jpeg|docx|xlsx)$/.test(tld)))
        return ""
    return match[1] ? value : "https://" + value
}

function textKey(value) {
    return String(value || "").toLowerCase().replace(/ё/g, "е").trim()
}

function commandPromptQuery(value) {
    return /^(?:cmd|cmd\.exe)$/i.test(String(value || "").trim())
}

function commandPromptAction(value, rawQuery) {
    if (!value || value.kind !== "prompt" || !commandPromptQuery(rawQuery))
        return ""
    if (value.action === "command-prompt" && !value.elevated)
        return "Standard"
    if (value.action === "command-prompt-elevated" && value.elevated === true)
        return "Administrator"
    return ""
}

function terminalItems(query) {
    if (!commandPromptQuery(query)) return []
    return [
        {title:"Командная строка",detail:"Обычный запуск Windows",kind:"prompt",action:"command-prompt",group:"Terminal"},
        {title:"Командная строка от администратора",detail:"С подтверждением UAC",kind:"prompt",action:"command-prompt-elevated",elevated:true,group:"Terminal"}
    ]
}

function groupLabel(row) { return groupLabels[row.group] || groupLabels.Commands }

function catalogueKey(row) {
    if (row.kind === "shortcut" && row.targetId)
        return "app:" + textKey(row.targetId) + ":" + textKey(row.variant)
    return textKey(row.id || row.url || row.action || row.title)
}
function selectionKey(row) {
    return row ? (row.kind || "command") + ":" + catalogueKey(row) : ""
}

function selectionIndex(rows, key) {
    if (!rows.length) return -1
    return key ? rows.findIndex(row => selectionKey(row) === key) : 0
}

function mergeRows(items) {
    const map=Object.create(null)
    for (const row of (Array.isArray(items) ? items : [])) {
        if (!row || !row.title) continue
        const key=catalogueKey(row)
        const origin=row.group && groupOrder.includes(row.group) ? row.group : row.kind === "folder" ? "Folders" : "Commands"
        const existing=map[key]
        const values=Array.isArray(row.aliases) ? row.aliases.slice(0,24) : []
        const recent=Number.isInteger(row.recentRank) && row.recentRank>=0 ? row.recentRank : -1
        if (!existing) {
            map[key]=Object.assign({},row,{group:origin,aliases:values,ids:row.id?[row.id]:[],recentRank:recent})
        } else {
            const prefer=groupOrder.indexOf(origin)<groupOrder.indexOf(existing.group)
            const primary=prefer ? row : existing
            const primaryOrigin=prefer ? origin : existing.group
            const secondary=prefer ? existing : row
            const allAliases=existing.aliases.concat(values,[secondary.title,secondary.exe]).filter(Boolean)
            map[key]=Object.assign({},primary,{group:primaryOrigin,aliases:Array.from(new Set(allAliases)).slice(0,35),
                icon:primary.icon || secondary.icon || "",ids:existing.ids.concat(row.id?[row.id]:[]).slice(0,20),
                recentRank:recent>=0&&existing.recentRank>=0 ? Math.min(recent,existing.recentRank) : Math.max(recent,existing.recentRank)})
        }
    }
    return Object.keys(map).map(key=>map[key])
}

function itemScore(row, terms, normalized) {
    const title=textKey(row.title)
    const executable=textKey(row.exe)
    const alias=textKey(row.aliases.join(" "))
    const backend=textKey([row.detail,row.url].join(" "))
    if (!terms.every(term=>title.includes(term)||executable.includes(term)||alias.includes(term)||backend.includes(term))) return -1
    return title===normalized ? 100 : executable===normalized ? 95 : title.startsWith(normalized) ? 82
        : title.includes(normalized) ? 72 : executable.includes(normalized) ? 67 : alias.includes(normalized) ? 58 : 39
}

function search(query, items, history) {
    const normalized=textKey(query).replace(/^(?:иконка|значок)\s+/,"")
    const terms=normalized.split(/\s+/).filter(Boolean)
    const recentIds=Array.isArray(history)?history:[]
    const matchCmd=commandPromptQuery(query)
    const rows=mergeRows(items).filter(row=>!matchCmd || textKey(row.exe)!=="cmd.exe")
    const viable=[]
    for (const row of rows) {
        if (terms.length && itemScore(row,terms,normalized)<0) continue
        const user=row.ids.map(id=>recentIds.indexOf(id)).filter(i=>i>=0)
        const recentRank=user.length ? 1+Math.min(...user) : row.recentRank>=0 ? 100+row.recentRank : 0
        const score=terms.length ? itemScore(row,terms,normalized) : 0
        if (row.kind==="shortcut" && recentRank) row.group="Recent"
        row.groupLabel=groupLabel(row)
        viable.push({row:row,score:score,rank:recentRank || 10000})
    }
    viable.sort((a,b)=>groupOrder.indexOf(a.row.group)-groupOrder.indexOf(b.row.group)
        || (terms.length?b.score-a.score:0) || a.rank-b.rank || a.row.title.localeCompare(b.row.title))
    const prefixes=terminalItems(query)
    for (const row of prefixes) row.groupLabel=groupLabel(row)
    const url=webAddress(query)
    if (url) prefixes.unshift({title:"Открыть сайт",detail:url,url:url,kind:"web",group:"Web",groupLabel:groupLabels.Web})
    const body=viable.map(entry=>entry.row)
    return prefixes.concat(body).slice(0,90)
}

function parseHistory(raw) {
    try {
        const ids=JSON.parse(raw)
        return Array.isArray(ids) ? Array.from(new Set(ids.filter(id=>typeof id==="string" && /^(?:(?:AppsLocal|AppsExternal|StartMenu):)?[a-f0-9]{64}$/i.test(id)))).slice(0,24) : []
    } catch (_) { return [] }
}
function recordHistory(id, history) {
    if (typeof id!=="string" || !/^(?:(?:AppsLocal|AppsExternal|StartMenu):)?[a-f0-9]{64}$/i.test(id))
        return history
    return [id].concat(history.filter(value=>value!==id)).slice(0,24)
}

function directoryOf(url) {
    if (!/^file:\/\/\/[a-z]:\/(?!\/)/i.test(url || "") || /%(?:00|2f|5c)/i.test(url))
        return ""
    try { decodeURIComponent(url) } catch (_) { return "" }
    const separator=url.lastIndexOf("/")
    if (separator < 10 || separator === url.length-1)
        return ""
    return separator === 10 ? url.slice(0,11) : url.slice(0,separator)
}

function hotkey(ctrl, alt, shift, win, key) {
    if (key === "\\") key = "backslash";
    if ((!ctrl && !alt && !win) || !/^(?:[a-z0-9]|backslash|space|f(?:[1-9]|1[0-2]))$/.test(key))
        return "";
    return [ctrl && "ctrl", alt && "alt", shift && "shift", win && "win", key].filter(Boolean).join("+");
}

function hotkeyLabel(value) {
    return value.split("+").map(part => ({
        ctrl: "Ctrl", alt: "Alt", shift: "Shift", win: "Win", backslash: "\\", space: "Пробел"
    })[part] || part.toUpperCase()).join(" + ");
}
