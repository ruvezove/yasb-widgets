pragma ComponentBehavior: Bound
import QtQuick

Item {
    id: gestures
    signal requested(string action)
    property int inwardDirection: 0
    property bool cornerOnly: false
    property string dockEdge: "bottom"
    property int inwardTravel: 39
    property int alongTravel: 39
    property int lockedAxis: 0

    property int activeId: -1
    property bool hasPoint: false
    property bool blocked: false
    property bool fired: false
    property real startX: 0
    property real startY: 0
    property real deltaX: 0
    property real deltaY: 0
    property real maxRadius: 0
    property real began: 0
    property real upSince: 0
    property real dwellX: 0
    property real dwellY: 0
    property bool overviewReady: false
    property int overviewDwell: 150
    property int launcherDwell: 750

    readonly property bool tracking: enabled && hasPoint && !blocked && !fired
    readonly property bool goingUp: lockedAxis === 1 && deltaY <= -inwardTravel && -deltaY >= 1.15 * Math.abs(deltaX)

    function abort() {
        activeId = -1
        hasPoint = false
        blocked = false
        fired = false
        upSince = 0
        lockedAxis = 0
        overviewReady = false
    }

    function press(points: var, now: real) {
        if (!enabled || !points || !points.length) return
        if (hasPoint || points.length !== 1 || blocked) {
            blocked = true
            return
        }
        const p = points[0]
        activeId = p.pointId
        hasPoint = true
        startX = p.x
        startY = p.y
        began = now
        deltaX = 0
        deltaY = 0
        maxRadius = 0
        upSince = 0
        fired = false
        lockedAxis = 0
        overviewReady = false
    }

    function position(p: var, now: real) {
        if (!p || p.pointId !== activeId || !tracking) return
        deltaX = p.x - startX
        deltaY = p.y - startY
        const dx = deltaX, dy = deltaY
        if (dockEdge === "top") deltaY = -dy
        if (dockEdge === "left" || dockEdge === "right") { deltaX = dy; deltaY = dockEdge === "left" ? -dx : dx }
        maxRadius = Math.max(maxRadius, Math.hypot(deltaX,deltaY))
        if (inwardDirection !== 0 && lockedAxis === 0) {
            if (inwardDirection * deltaX >= inwardTravel && Math.abs(deltaX) >= 1.45 * Math.abs(deltaY))
                lockedAxis = 4
            else if (Math.abs(deltaY) > 24 && Math.abs(deltaY) >= 1.35 * Math.abs(deltaX))
                lockedAxis = 3
        }
        if (inwardDirection === 0 && lockedAxis === 0) {
            if (-deltaY >= inwardTravel && -deltaY >= 1.25 * Math.abs(deltaX)) lockedAxis = 1
            else if (Math.abs(deltaX) >= alongTravel && Math.abs(deltaX) >= 1.45 * Math.abs(deltaY))
                lockedAxis = deltaX < 0 ? -2 : 2
        }
        if (goingUp) {
            if (upSince === 0 || Math.hypot(deltaX - dwellX, deltaY - dwellY) > 5) {
                overviewReady = false
                upSince = now
                dwellX = deltaX
                dwellY = deltaY
            }
        } else {
            upSince = 0
            overviewReady = false
        }
    }

    function update(points: var, now: real) {
        if (points.length > 1) {
            blocked = true
            return
        }
        if (points.length === 1) position(points[0],now)
        else if (blocked) abort()
    }

    function tick(now: real) {
        if (!tracking) return
        if (inwardDirection !== 0 || cornerOnly) return
        overviewReady = goingUp && upSince > 0 && now - upSince >= overviewDwell
        const action = maxRadius < 8 && now - began >= Math.max(300, Math.min(1600, launcherDwell)) ? "launcher" : ""
        if (!action) return
        fired = true
        requested(action)
    }

    function release(points: var, now: real) {
        if (blocked) {
            // Stay cancelled until all fingers leave (touchUpdated follows this signal).
            activeId = -1
            hasPoint = false
            return
        }
        if (!hasPoint) return
        const p = Array.from(points).find(point => point.pointId === activeId)
        if (!p) return
        const previousDepth = -deltaY
        const priorDwell = upSince
        const previousAlong = deltaX
        position(p,now)
        // Releasing a finger can recoil by a few pixels; only honor an already valid move.
        const releaseDepth = -deltaY
        const liftRecoil = lockedAxis === 1 && previousDepth >= inwardTravel &&
            releaseDepth >= inwardTravel - 5 && previousDepth - releaseDepth <= 5 &&
            releaseDepth >= 1.15 * Math.abs(deltaX)
        const signedAlong = Math.sign(lockedAxis) * deltaX
        const previousSignedAlong = Math.sign(lockedAxis) * previousAlong
        const alongRecoil = Math.abs(lockedAxis) === 2 && previousSignedAlong >= alongTravel &&
            signedAlong >= alongTravel - 5 && previousSignedAlong - signedAlong <= 5
        let action = ""
        // Pixel gesture contract: a pause arms Overview; only release commits it.
        if (cornerOnly) {
            if (tracking && now-began <= 1800 && goingUp) action = "corner"
        } else if (tracking && inwardDirection === 0 && ((goingUp && upSince > 0 && now - upSince >= overviewDwell) || (liftRecoil && priorDwell > 0 && now - priorDwell >= overviewDwell))) {
            action = "tasks"
        } else if (tracking && now - began <= (inwardDirection === 0 ? 2500 : 850)) {
            if (inwardDirection !== 0) {
                if (lockedAxis === 4 && inwardDirection * deltaX >= inwardTravel - (inwardDirection * previousAlong >= inwardTravel && Math.abs(deltaX - previousAlong) <= 5 ? 5 : 0) && Math.abs(deltaX) >= 1.2 * Math.abs(deltaY))
                    action = "back"
            } else if (goingUp || liftRecoil) action = "desktop"
            else if (Math.abs(lockedAxis) === 2 && lockedAxis * deltaX > 0 && (Math.abs(deltaX) >= alongTravel || alongRecoil) && Math.abs(deltaX) >= 1.2 * Math.abs(deltaY))
                action = deltaX < 0 ? "previous" : "next"
        }
        abort()
        if (action) requested(action)
    }

    onEnabledChanged: if (!enabled) abort()
    onDockEdgeChanged: abort()
    onInwardTravelChanged: abort()
    onAlongTravelChanged: abort()
    onOverviewDwellChanged: abort()

    Timer {
        interval: 20
        repeat: true
        running: gestures.tracking && !gestures.cornerOnly
        onTriggered: gestures.tick(Date.now())
    }

    MultiPointTouchArea {
        anchors.fill: parent
        mouseEnabled: true
        minimumTouchPoints: 1
        maximumTouchPoints: 10
        onPressed: points => gestures.press(points,Date.now())
        onTouchUpdated: points => gestures.update(points,Date.now())
        onReleased: points => gestures.release(points,Date.now())
        onCanceled: points => gestures.abort()
        onGestureStarted: event => event.grab()
    }
}
