pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Templates as T

Window {
    id: ring
    required property var targetScreen
    required property var entries
    required property var theme
    property bool motion: false
    signal chosen(string action)
    signal returnRequested()
    property bool returnOnEscape: false
    property int inputGuardMs: 0
    Timer { id: inputGuard; interval: Math.max(1, ring.inputGuardMs) }
    property string preferredAction: ""
    property int selected: 0
    property real selectionAngle: -Math.PI / 2
    property real labelReveal: 1
    property bool initializingSelection: false
    property bool skippingUnavailable: false
    readonly property int selectionDuration: 200
    property real contourBlur: 0
    function stopContourBlur() {
        contourMotion.stop()
        contourBlur = 0
    }
    SequentialAnimation {
        id: contourMotion
        NumberAnimation {
            id: soften
            target: ring; property: "contourBlur"
            easing.type: Easing.OutSine
        }
        NumberAnimation {
            id: sharpen
            target: ring; property: "contourBlur"
            to: 0; easing.type: Easing.InOutSine
        }
    }
    function nodeAngle(index) { return -Math.PI / 2 + index * 2 * Math.PI / Math.max(1, entries.length) }
    function crossesUnavailable(from, distance) {
        if (Math.abs(distance) < 0.015) return false
        for (let i = 0; i < entries.length; ++i) {
            if (entries[i]?.enabled !== false) continue
            const delta = nodeAngle(i) - from
            const offset = Math.atan2(Math.sin(delta), Math.cos(delta))
            if (Math.sign(offset) === Math.sign(distance) && Math.abs(offset) > 0.015
                    && Math.abs(offset) < Math.abs(distance) - 0.015) return true
        }
        return false
    }
    function updateSelection() {
        const angle = nodeAngle(selected)
        selectionTravel.stop()
        labelTransition.stop()
        if (!motion || !visible || exiting || initializingSelection || swappingPage) {
            stopContourBlur()
            selectionAngle = angle
            labelReveal = 1
            return
        }
        const offset = angle - selectionAngle
        selectionTravel.from = selectionAngle
        const distance = Math.atan2(Math.sin(offset), Math.cos(offset))
        selectionTravel.to = selectionAngle + distance
        const skipped = skippingUnavailable
        contourMotion.stop()
        if (Math.abs(distance) > 0.01) {
            soften.from = contourBlur
            soften.to = skipped ? 1.18 : 1.0
            soften.duration = Math.round(selectionDuration * 0.42)
            sharpen.duration = selectionDuration - soften.duration
            contourMotion.start()
        } else {
            contourBlur = 0
        }
        selectionTravel.start()
        labelReveal = 0.5
        labelTransition.start()
    }
    onSelectedChanged: updateSelection()
    NumberAnimation {
        id: selectionTravel
        objectName: "launcher-contour-travel"
        target: ring
        property: "selectionAngle"
        duration: ring.selectionDuration
        easing.type: Easing.OutCubic
    }
    NumberAnimation {
        id: labelTransition
        target: ring
        property: "labelReveal"
        from: 0.5
        to: 1
        duration: 150
        easing.type: Easing.OutCubic
    }
    property bool committed: false
    property bool wasActive: false
    property real reveal: 0
    property bool exiting: false
    property int generation: 0
    property int rotationSensitivity: 1
    readonly property int sensitivity: Math.min(2, Math.max(0, rotationSensitivity))
    readonly property real rotationAngle: [1.10, 0.78, 0.53][sensitivity]
    readonly property int rotationStep: [14, 10, 7][sensitivity]
    readonly property int rotationTravel: [30, 22, 16][sensitivity]
    readonly property int diameter: Math.min(width, height) <= 430 ? 44 : 64
    readonly property real radius: Math.max(76, Math.min(185, (Math.min(width,height) - 128) / 2))
    readonly property color focusInk: theme["ruvezFocusRing"] ?? theme.colors.text
    readonly property color captionInk: theme["ruvezRadialText"] ?? theme.colors.text
    readonly property font captionFont: Qt.font({family: theme.popup.font.family,
        pixelSize: diameter === 44 ? 13 : 16, weight: Font.Medium})
    screen: targetScreen
    x: targetScreen?.virtualX ?? 0
    y: targetScreen?.virtualY ?? 0
    width: targetScreen?.width ?? 0
    height: targetScreen?.height ?? 0
    title: "Быстрые виджеты"
    transientParent: null
    flags: Qt.Tool | Qt.WindowStaysOnTopHint | Qt.FramelessWindowHint | Qt.NoDropShadowWindowHint
    color: "transparent"
    visible: false

    function animateTo(goal, milliseconds) {
        transition.stop()
        if (!motion || Math.abs(reveal - goal) < 0.002) {
            reveal = goal
            if (goal === 0 && exiting) hide()
            return
        }
        transition.from = reveal
        transition.to = goal
        transition.duration = milliseconds
        transition.easing.type = goal === 1 ? Easing.OutCubic : Easing.InCubic
        transition.start()
    }
    readonly property int touchHoldDuration: 450
    function touchActionAt(point) {
        for (let i = 0; i < nodes.count; ++i) {
            const item = nodes.itemAt(i)
            if (!item) continue
            const r = item.width / 2
            const dx = point.x - item.x - r, dy = point.y - item.y - r
            if (dx * dx + dy * dy <= r * r)
                return entries[i]?.enabled === false ? "" : entries[i]?.id ?? ""
        }
        const current = entries[selected]
        return current?.enabled !== false ? current?.id ?? "" : ""
    }

    property real pageReveal: 1
    property var pendingPage: null
    readonly property bool swappingPage: pendingPage !== null || pageFadeIn.running
    function resetPageSelection() {
        initializingSelection = true
        const saved = entries.findIndex(entry => entry.id === preferredAction && entry.enabled !== false)
        selected = saved >= 0 ? saved : 0
        if (entries[selected]?.enabled === false) step(1, false)
        updateSelection()
        initializingSelection = false
    }
    function finishPageSwap() {
        const apply = pendingPage
        if (!apply || exiting) return
        pendingPage = null
        apply()
        resetPageSelection()
        if (motion) pageFadeIn.restart()
        else pageReveal = 1
        committed = false
        if (!motion) focusSelected()
        if (inputGuardMs > 0) inputGuard.restart()
    }
    function swapContent(apply) {
        if (!visible || exiting || swappingPage) return
        committed = true
        stopContourBlur()
        inputGuard.stop()
        touch.reset()
        pendingPage = apply
        if (motion) pageFadeOut.restart()
        else finishPageSwap()
    }
    function cancelPageSwap() {
        pendingPage = null
        pageFadeOut.stop()
        pageFadeIn.stop()
    }
    NumberAnimation {
        id: pageFadeOut
        target: ring; property: "pageReveal"; to: 0
        duration: 90; easing.type: Easing.InQuad
        onFinished: ring.finishPageSwap()
    }
    NumberAnimation {
        id: pageFadeIn
        target: ring; property: "pageReveal"; to: 1
        duration: 125; easing.type: Easing.OutCubic
        onFinished: ring.focusSelected()
    }
    function open() {
        if (!targetScreen || width <= 0 || height <= 0) return
        if (visible && !exiting) return
        ++generation
        committed = false
        wasActive = false
        exiting = false
        cancelPageSwap()
        pageReveal = 1
        resetPageSelection()
        show()
        requestActivate()
        focusSelected()
        if (inputGuardMs > 0) inputGuard.restart()
        animateTo(1, 165)
    }
    function dismiss() {
        if (!visible || exiting) return
        ++generation
        stopContourBlur()
        inputGuard.stop()
        cancelPageSwap()
        exiting = true
        animateTo(0, 135)
    }
    NumberAnimation {
        id: transition
        target: ring
        property: "reveal"
        onFinished: if (ring.exiting && ring.reveal <= 0) ring.hide()
    }
    onMotionChanged: {
        if (!motion) {
            pageFadeOut.stop()
            pageFadeIn.stop()
            finishPageSwap()
            pageReveal = 1
            updateSelection()
        }
        if (visible && !motion && transition.running)
            animateTo(exiting ? 0 : 1, 0)
    }

    function selectFromPointer(index) {
        if (swappingPage || selected === index) return
        const delta = nodeAngle(index) - selectionAngle
        skippingUnavailable = crossesUnavailable(selectionAngle, Math.atan2(Math.sin(delta), Math.cos(delta)))
        selected = index
        skippingUnavailable = false
    }
    function focusSelected() {
        const node = nodes.itemAt(selected)?.buttonItem
        if (node) node.forceActiveFocus(Qt.TabFocusReason)
    }
    function step(delta, focus) {
        if (!entries.length) return
        for (let i=1; i<=entries.length; ++i) {
            const n = (selected + delta * i + entries.length * 2) % entries.length
            if (entries[n]?.enabled !== false) {
                skippingUnavailable = i > 1
                selected = n
                skippingUnavailable = false
                if (focus) focusSelected()
                return
            }
        }
    }
    function choose(i) {
        const entry = entries[i]
        if (!visible || exiting || committed || swappingPage || inputGuard.running || !entry || entry.enabled === false) return
        committed = true
        chosen(entry.id)
    }
    function restoreAvailableSelection() {
        if (visible && (!entries[selected] || entries[selected].enabled === false)) step(1, true)
    }
    onEntriesChanged: if (visible) Qt.callLater(ring.restoreAvailableSelection)
    onVisibleChanged: if (!visible) {
        transition.stop()
        cancelPageSwap()
        pageReveal = 1
        selectionTravel.stop()
        labelTransition.stop()
        stopContourBlur()
        reveal = 0
        exiting = false
        wasActive = false
    }
    onActiveChanged: if (active) wasActive = true
    else if (wasActive && visible && !exiting) {
        const cycle = generation
        Qt.callLater(() => {
            if (ring.generation === cycle && ring.visible && !ring.active && !ring.committed && !touch.tracking)
                ring.dismiss()
        })
    }
    onClosing: event => {
        event.accepted = false
        ring.dismiss()
    }
    Shortcut {
        sequence: "Escape"
        enabled: ring.visible && !ring.exiting && !ring.committed && !ring.swappingPage
        onActivated: {
            if (ring.returnOnEscape) {
                ring.committed = true
                ring.returnRequested()
            } else ring.dismiss()
        }
    }

    Rectangle {
        id: desktopTint
        objectName: "launcher-desktop-tint"
        anchors.fill: parent
        color: Qt.alpha(ring.theme.colors.background, 0.70)
        opacity: ring.reveal
    }

    MouseArea {
        anchors.fill: parent
        onClicked: event => {
            if (event.source === undefined || event.source === Qt.MouseEventNotSynthesized)
                ring.dismiss()
        }
    }

    Item {
        objectName: "launcher-page-content"
        anchors.fill: parent
        opacity: ring.reveal * ring.pageReveal
        enabled: !ring.swappingPage

        Text {
            objectName: "launcher-selected-label"
            anchors.centerIn: parent
            width: Math.min(210, 2 * (ring.radius - ring.diameter / 2 - 8))
            text: ring.entries[ring.selected]?.label ?? ""
            opacity: ring.labelReveal
            transform: Translate { y: ring.motion ? 4 * (1 - ring.labelReveal) : 0 }
            textFormat: Text.PlainText
            color: ring.captionInk
            font: ring.captionFont
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.Wrap
        }

        Repeater {
            id: nodes
            model: ring.entries.length
            delegate: Item {
                id: positioner
                required property int index
                readonly property var modelData: ring.entries[index]
                readonly property real angle: ring.nodeAngle(index)
                x: (parent.width - width)/2 + ring.radius * Math.cos(angle)
                y: (parent.height - ring.diameter)/2 + ring.radius * Math.sin(angle)
                width: ring.diameter
                height: width
                property alias buttonItem: node

                T.Button {
                    id: node
                    readonly property int index: positioner.index
                    readonly property var modelData: positioner.modelData
                    objectName: "launcher-round-" + modelData.id
                    anchors.fill: parent
                    padding: 0
                    background: null
                    text: modelData.label
                    enabled: modelData.enabled !== false
                    Accessible.name: enabled ? text : text + ", не подключён"
                    focusPolicy: enabled ? Qt.StrongFocus : Qt.NoFocus
                    hoverEnabled: enabled
                    onHoveredChanged: if (enabled && hovered && !touch.tracking) ring.selectFromPointer(index)
                    onActiveFocusChanged: if (enabled && activeFocus && !touch.tracking) ring.selected = index
                    onEnabledChanged: if (!enabled && ring.selected === index) Qt.callLater(ring.restoreAvailableSelection)
                    HoverHandler { enabled: node.enabled; cursorShape: Qt.PointingHandCursor }
                    onClicked: if (enabled) ring.choose(index)
                    Keys.priority: Keys.BeforeItem
                    Keys.onPressed: event => {
                        if (event.key === Qt.Key_Left || event.key === Qt.Key_Up || event.key === Qt.Key_Backtab ||
                            (event.key === Qt.Key_Tab && (event.modifiers & Qt.ShiftModifier))) {
                            event.accepted = true
                            ring.step(-1, true)
                        } else if (event.key === Qt.Key_Right || event.key === Qt.Key_Down || event.key === Qt.Key_Tab) {
                            event.accepted = true
                            ring.step(1, true)
                        } else if ([Qt.Key_Return,Qt.Key_Enter,Qt.Key_Space].includes(event.key)) {
                            event.accepted = true
                            if (!event.isAutoRepeat) ring.choose(ring.selected)
                        }
                    }
                    contentItem: Rectangle {
                        id: disc
                        objectName: "round-action-disc"
                        readonly property bool highlighted: node.enabled && ring.selected === node.index
                        radius: width / 2
                        color: node.enabled && node.down ? ring.theme.colors.controlPressed
                            : node.enabled && node.hovered ? ring.theme.colors.controlHover : ring.theme.colors.control
                        border.width: 1
                        border.color: node.enabled && node.hovered
                            ? ring.theme.colors.border : ring.theme.colors.controlBorder
                        Behavior on color {
                            enabled: ring.motion && node.enabled
                            ColorAnimation { duration: 150; easing.type: Easing.OutCubic }
                        }
                        Behavior on border.color {
                            enabled: ring.motion && node.enabled
                            ColorAnimation { duration: 150; easing.type: Easing.OutCubic }
                        }
                        opacity: node.enabled ? 1 : 0.48

                        Text {
                            objectName: "round-action-icon"
                            anchors.centerIn: parent
                            text: node.modelData.glyph
                            textFormat: Text.PlainText
                            color: parent.highlighted ? ring.focusInk : ring.theme.colors.text
                            Behavior on color {
                                enabled: ring.motion && ring.visible && !ring.initializingSelection && node.enabled
                                ColorAnimation { duration: 145; easing.type: Easing.OutCubic }
                            }
                            font.family: ring.theme.bar.iconFont.family
                            font.weight: ring.theme.bar.iconFont.weight
                            font.variableAxes: ring.theme.bar.iconFont.variableAxes
                            font.pixelSize: Math.round(ring.diameter * 0.43)
                        }
                    }
                }

                // Do not treat a disabled card as a backdrop click.
                MouseArea {
                    anchors.fill: parent
                    enabled: !node.enabled
                    visible: enabled
                    acceptedButtons: Qt.LeftButton | Qt.RightButton
                    cursorShape: Qt.ArrowCursor
                }
            }
        }
        Canvas {
            id: outline
            objectName: "launcher-selection-ring"
            readonly property real outlineRadius: (ring.diameter + 5) / 2 - 1
            readonly property color ink: ring.focusInk
            readonly property real softness: ring.contourBlur
            visible: !!ring.entries[ring.selected] && ring.entries[ring.selected].enabled !== false
            width: ring.diameter + 27
            height: width
            x: (parent.width - width) / 2 + ring.radius * Math.cos(ring.selectionAngle)
            y: (parent.height - height) / 2 + ring.radius * Math.sin(ring.selectionAngle)
            onInkChanged: requestPaint()
            onSoftnessChanged: requestPaint()
            onOutlineRadiusChanged: requestPaint()
            function stroke(ctx, thickness, alpha) {
                ctx.beginPath()
                ctx.arc(width / 2, height / 2, outlineRadius, 0, 2 * Math.PI)
                ctx.lineWidth = thickness
                ctx.strokeStyle = Qt.rgba(ink.r, ink.g, ink.b, ink.a * alpha)
                ctx.stroke()
            }
            onPaint: {
                const ctx = getContext("2d")
                ctx.clearRect(0, 0, width, height)
                // Feather only the same instantaneous contour. No delayed geometry remains.
                if (softness > 0.001) {
                    stroke(ctx, 2 + softness * 13, 0.050 * softness)
                    stroke(ctx, 2 + softness * 9, 0.115 * softness)
                    stroke(ctx, 2 + softness * 6, 0.205 * softness)
                    stroke(ctx, 2 + softness * 3, 0.34 * softness)
                }
                stroke(ctx, 2, 1 - 0.58 * Math.min(1, softness))
            }
        }
    }
    MultiPointTouchArea {
        id: touch
        anchors.fill: parent
        mouseEnabled: false
        enabled: !ring.exiting
        minimumTouchPoints: 1
        maximumTouchPoints: 10
        property int touchId: -1
        readonly property bool tracking: touchId >= 0
        property bool blocked: false
        property point start: Qt.point(0,0)
        property point last: Qt.point(0,0)
        property real direction: 0
        property bool heading: false
        property real turn: 0
        property bool rotated: false
        property bool drifted: false
        property bool held: false
        property string actionId: ""
        readonly property real clickSlop: Math.max(8, Math.min(14, Qt.styleHints.startDragDistance))
        function markDrift(p) {
            if (!drifted && Math.hypot(p.x-start.x,p.y-start.y) > clickSlop) {
                drifted = true
                hold.stop()
            }
        }
        function reset() {
            hold.stop()
            touchId = -1
            blocked = false
            heading = false
            turn = 0
            rotated = false
            drifted = false
            held = false
            actionId = ""
        }
        Timer {
            id: hold
            interval: ring.touchHoldDuration
            onTriggered: {
                if (!touch.tracking || touch.blocked || touch.drifted || ring.exiting || ring.swappingPage) return
                touch.held = true
                const target = ring.entries.findIndex(entry => entry.id === touch.actionId && entry.enabled !== false)
                if (target >= 0) ring.selectFromPointer(target)
            }
        }
        onPressed: points => {
            if (tracking || points.length !== 1) {
                blocked = true
                hold.stop()
                return
            }
            if (ring.swappingPage || ring.committed) return
            reset()
            const p = points[0]
            touchId = p.pointId
            start = Qt.point(p.x,p.y)
            last = start
            actionId = ring.touchActionAt(start)
            hold.restart()
        }
        onGestureStarted: gesture => {
            if (tracking) gesture.grab()
        }
        onTouchUpdated: points => {
            if (!points.length) return
            if (points.length !== 1) {
                blocked = true
                hold.stop()
                return
            }
            const p = points[0]
            if (blocked || p.pointId !== touchId) return
            markDrift(p)
            const dx = p.x - last.x, dy = p.y - last.y
            if (Math.hypot(dx,dy) < ring.rotationStep || Math.hypot(p.x-start.x,p.y-start.y) < ring.rotationTravel) return
            const angle = Math.atan2(dy,dx)
            if (heading) {
                const change = Math.atan2(Math.sin(angle-direction), Math.cos(angle-direction))
                // Reject a sharp reversal; only a curved motion moves selection.
                if (Math.abs(change) < 2.15) turn += change
                else turn = 0
                while (Math.abs(turn) >= ring.rotationAngle) {
                    rotated = true
                    ring.step(turn > 0 ? 1 : -1, false)
                    turn -= Math.sign(turn) * ring.rotationAngle
                }
            }
            direction = angle
            heading = true
            last = Qt.point(p.x,p.y)
        }
        onReleased: points => {
            if (!tracking) return
            const ended = points.find(point => point.pointId === touchId)
            if (!ended) return
            markDrift(ended)
            const kind = blocked ? "none" : rotated ? "focus" : drifted ? "none" : held ? "hold" : "tap"
            const chosenId = actionId
            reset()
            if (ring.exiting || ring.swappingPage || ring.committed) return
            if (kind === "tap") ring.dismiss()
            else if (kind === "focus") ring.focusSelected()
            else if (kind === "hold") {
                const target = ring.entries.findIndex(entry => entry.id === chosenId && entry.enabled !== false)
                if (target >= 0) {
                    ring.selectFromPointer(target)
                    ring.choose(target)
                }
            }
        }
        onCanceled: reset()
        Connections { target: ring; function onVisibleChanged() { if (!ring.visible) touch.reset() } }

    }
}
