.pragma library

function rect(q) {
    return !!q && [q.left,q.top,q.right,q.bottom].every(Number.isFinite)
        && q.right > q.left && q.bottom > q.top
}

function findScreen(screens, state) {
    if (!screens || !state || !rect(state.monitor) ||
            typeof state.screen !== "string" || !state.screen.length) return null
    const gdi = state.screen.toLowerCase()
    const label = state.friendlyScreen ?? state.model
    const friendly = typeof label === "string" ? label.trim().toLowerCase() : ""
    function sized(item) {
        const dpr = Number(item?.devicePixelRatio)
        return Number.isFinite(dpr) && dpr >= .65 && dpr <= 4.5 &&
            Math.abs(item.width * dpr - (state.monitor.right - state.monitor.left)) <= 4 &&
            Math.abs(item.height * dpr - (state.monitor.bottom - state.monitor.top)) <= 4
    }
    const candidates = Array.from(screens).filter(sized)
    const exact = candidates.filter(item => String(item?.name ?? "").toLowerCase() === gdi)
    if (exact.length) return exact.length === 1 ? exact[0] : null
    if (!friendly.length) return null
    const forPanel = candidates.filter(item => String(item?.name ?? "").trim().toLowerCase() === friendly
        && String(item?.model ?? "").trim().toLowerCase() === friendly)
    // Qt on Windows reports the EDID panel name instead of GDI on some builds.
    // A duplicate panel label cannot identify a unique native monitor safely.
    return forPanel.length === 1 ? forPanel[0] : null
}

// Win32 coordinates are physical; use this screen's Qt logical origin, not a global DPR.
function strip(state, screen, width, height, edge = "bottom", offset = 5) {
    if (!state || state.status !== "ok" || state.fullscreen !== false || !screen
            || !rect(state.monitor) || !rect(state.workArea)
            || typeof state.taskbarAutoHide !== "boolean" || typeof state.reducedMotion !== "boolean")
        return null
    const m = state.monitor, a = state.workArea, t = state.taskbar
    const sw = Number(screen.width), sh = Number(screen.height)
    const sx = (m.right - m.left) / sw, sy = (m.bottom - m.top) / sh
    if (!Number.isFinite(screen.virtualX) || !Number.isFinite(screen.virtualY) ||
            !Number.isFinite(sx) || !Number.isFinite(sy) || sx < .65 || sy < .65
            || sx > 4.5 || sy > 4.5 || Math.abs(sx - sy) > .1)
        return null
    let left = Math.max(m.left, a.left), top = Math.max(m.top, a.top)
    let right = Math.min(m.right, a.right), bottom = Math.min(m.bottom, a.bottom)
    if (state.taskbarAutoHide && !rect(t)) return null
    if (rect(t)) {
        const horizontal = t.right - t.left > t.bottom - t.top
        const overlapsX = t.left < m.right && t.right > m.left
        const overlapsY = t.top < m.bottom && t.bottom > m.top
        if (horizontal && overlapsX && t.top >= (m.top + m.bottom) / 2 &&
                t.top <= m.bottom + 2 * sy) {
            const gap = state.taskbarAutoHide ? Math.max(40 * sy, t.bottom - t.top) : 0
            bottom = Math.min(bottom, t.top, m.bottom - gap)
        } else if (horizontal && overlapsX && t.top < (m.top + m.bottom) / 2 &&
                t.bottom >= m.top - 2 * sy) {
            const gap = state.taskbarAutoHide ? Math.max(40 * sy, t.bottom - t.top) : 0
            top = Math.max(top, t.bottom, m.top + gap)
        } else if (!horizontal && overlapsY && overlapsX) {
            const gap = state.taskbarAutoHide ? Math.max(40 * sx, t.right - t.left) : 0
            if (t.left >= (m.left + m.right) / 2)
                right = Math.min(right, t.left, m.right - gap)
            else
                left = Math.max(left, t.right, m.left + gap)
        } else if (state.taskbarAutoHide && !overlapsY && !overlapsX) {
            // A missing or off-screen auto-hide edge is ambiguous.
            return null
        }
    }
    const w = (right - left) / sx, h = (bottom - top) / sy
    if (w < width + 18 || h < height + 25) return null
    if ((edge === "left" || edge === "right") ? offset + width > w : offset + height > h) return null
    let x = (left - m.left) / sx + (w - width) / 2
    let y = (top - m.top) / sy + (h - height) / 2
    if (edge === "left") x = (left - m.left) / sx + offset
    if (edge === "right") x = (right - m.left) / sx - width - offset
    if (edge === "top") y = (top - m.top) / sy + offset
    if (edge === "bottom") y = (bottom - m.top) / sy - height - offset
    return {x: Math.round(screen.virtualX + x), y: Math.floor(screen.virtualY + y)}
}

function side(state, screen, direction) {
    if ((direction !== 1 && direction !== -1) || state?.backSupported !== true ||
            !strip(state,screen,136,18)) return null
    const m=state.monitor, a=state.workArea
    const scale=(m.right-m.left)/screen.width
    const edge=direction===1 ? a.left : a.right
    const t=state.taskbar
    if (state.taskbarAutoHide && !rect(t)) return null
    if (rect(t) && (t.bottom-t.top) >= (t.right-t.left) &&
            t.top < m.bottom && t.bottom > m.top &&
            (direction===1 ? t.left<=edge+20*scale && t.right>edge : t.right>=edge-20*scale && t.left<edge))
        return null
    // Existing docked bars at either edge retain priority.
    if (Math.abs(edge-(direction===1 ? m.left : m.right))>2) return null
    const height=Math.min(96,Math.floor((a.bottom-a.top)/scale)-32)
    if (height<48) return null
    return {
        x:Math.round(screen.virtualX+(edge-m.left)/scale)+(direction===1 ? 4 : -20),
        y:Math.round(screen.virtualY+((a.top-m.top)+(a.bottom-a.top)/2)/scale-height/2),
        height:height
    }
}
 // Qt exposes output dimensions in DIP here, not the physicalSize of QScreen.
 // The uniquely matched internal panel's physical size was verified through EDID.
 function swipeDistance(state, screen, edge) {
     const panel = String(state?.friendlyScreen ?? "").toUpperCase()
     const measured = panel === "TL134ADXP03" ? [288,180] : null
     const dx = measured && screen ? Number(screen.width) / measured[0] : 4.3
     const dy = measured && screen ? Number(screen.height) / measured[1] : 4.3
     const vertical = edge === "left" || edge === "right"
     const threshold = density => Math.round(8 * Math.max(2.7, Math.min(6, Number.isFinite(density) ? density : 4.3)))
     return {inward: threshold(vertical ? dx : dy), along: threshold(vertical ? dy : dx)}
 }
 // The visual strip stays in place. The explicit opt-in extends the small native input window.
 function inputArea(state, screen, edge, width, height, offset, extra) {
     const base = strip(state, screen, width, height, edge, offset)
     if (!base) return null
     const vertical = edge === "left" || edge === "right"
     const inward = Math.max(0, Math.min(24, extra))
     const outward = Math.min(offset, inward)
     const w = width + (vertical ? inward + outward : 0)
     const h = height + (vertical ? 0 : inward + outward)
     if (!inward) return {x:base.x,y:base.y,width:width,height:height,visualX:0,visualY:0}
     const expanded=strip(state,screen,w,h,edge,offset-outward)
     if (!expanded) return {x:base.x,y:base.y,width:width,height:height,visualX:0,visualY:0}
     return {x:expanded.x,y:expanded.y,width:w,height:h,visualX:base.x-expanded.x,visualY:base.y-expanded.y}
 }
 // Two opt-in seam targets per side with a dead band around the main dock.
 function backSegments(state,screen,direction,occupied) {
     if ((direction !== 1 && direction !== -1) || state?.backSupported !== true) return []
     const width=12, edge=direction===1?"left":"right", corner=24
     const topRef=strip(state,screen,width,44,"top",corner)
     const bottomRef=strip(state,screen,width,44,"bottom",corner)
     const sideRef=strip(state,screen,width,44,edge,0)
     if (!topRef || !bottomRef || !sideRef) return []
     const seam=Math.round(screen.virtualX+(direction===1 ? 0 : screen.width-width))
     // Another docked bar or vertical taskbar owns the true seam.
     if (Math.abs(sideRef.x-seam)>1) return []
     const top=topRef.y, bottom=bottomRef.y+44
     const middle=Math.round((top+bottom)/2), margin=14
     const collides=occupied && occupied.x<seam+width+margin && occupied.x+occupied.width+margin>seam
     const before=Math.max(top, Math.min(middle-56, collides ? occupied.y-margin : middle-56))
     const after=Math.min(bottom, Math.max(middle+56, collides ? occupied.y+occupied.height+margin : middle+56))
     const upHeight=Math.min(76,before-top), downHeight=Math.min(76,bottom-after)
     return [
         upHeight>=44 ? {x:seam,y:before-upHeight,width:width,height:upHeight} : null,
         downHeight>=44 ? {x:seam,y:after,width:width,height:downHeight} : null
     ]
 }
 // Keep the tiny gesture bands inside the work area and below normal caption buttons.
 function cornerArea(state, screen, left, occupied) {
     const width=64, height=14
     const top = strip(state,screen,width,height,"top",52)
     const side = strip(state,screen,width,height,left ? "left" : "right",24)
     if (!top || !side) return null
     const target={x:side.x,y:top.y,width:width,height:height}
     if (occupied && target.x<occupied.x+occupied.width+6 && target.x+width+6>occupied.x &&
         target.y<occupied.y+occupied.height+6 && target.y+height+6>occupied.y) return null
     return target
 }