pragma ComponentBehavior: Bound
import QtQuick

Item {
    id: root
    required property color tint
    required property color secondaryTint
    property string mode: "static"
    property real hit: 0
    property real level: 0
    property bool live: false

    readonly property bool reactive: visible && live && mode !== "static"
    readonly property real strength: reactive && isFinite(level) ? Math.max(0, Math.min(1, level)) : 0
    readonly property real impact: reactive && isFinite(hit) ? Math.max(0, Math.min(1, hit)) : 0
    readonly property bool moving: reactive && (mode === "beat" || mode === "depth")
                                   && (strength > 0.004 || impact > 0.004)

    property real phase: 0

    onTintChanged: scene.requestPaint()
    onSecondaryTintChanged: scene.requestPaint()
    onModeChanged: scene.requestPaint()
    onStrengthChanged: if (visible && !moving) scene.requestPaint()
    onImpactChanged: if (visible && !moving) scene.requestPaint()
    onVisibleChanged: if (visible) scene.requestPaint()

    Timer {
        interval: 40
        repeat: true
        running: root.visible && root.moving
        onTriggered: {
            root.phase = (root.phase + 0.030 + root.strength * 0.019 + root.impact * 0.104) % (Math.PI * 200)
            scene.requestPaint()
        }
    }

    Canvas {
        id: scene
        anchors.fill: parent
        opacity: 0.22
        renderTarget: Canvas.Image

        function tone(color, alpha) {
            return Qt.rgba(color.r, color.g, color.b, alpha * color.a)
        }

        function mist(ctx, x, y, radius, color, intensity) {
            if (radius < 1 || intensity <= 0) return
            const glow = ctx.createRadialGradient(x, y, 0, x, y, radius)
            glow.addColorStop(0, tone(color, intensity))
            glow.addColorStop(0.42, tone(color, intensity * 0.55))
            glow.addColorStop(0.76, tone(color, intensity * 0.14))
            glow.addColorStop(1, tone(color, 0))
            ctx.fillStyle = glow
            ctx.fillRect(x - radius, y - radius, radius * 2, radius * 2)
        }

        function project(x, y, z, cx, cy, radius, turn, tilt) {
            const a = x * Math.cos(turn) + z * Math.sin(turn)
            const b = z * Math.cos(turn) - x * Math.sin(turn)
            const c = y * Math.cos(tilt) - b * Math.sin(tilt)
            const depth = y * Math.sin(tilt) + b * Math.cos(tilt)
            const perspective = 2.9 / (3.2 + 0.68 * depth)
            return [cx + a * perspective * radius, cy + c * perspective * radius, depth]
        }

        function lattice(ctx, cx, cy, radius, turn, tilt) {
            const axisCount = 6
            const points = 24
            for (let axis = 0; axis < axisCount; ++axis) {
                const horizontal = axis < 3
                const axisPhase = (axis % 3 - 1) * Math.PI / 4
                let previous = null
                for (let i = 0; i <= points; ++i) {
                    const angle = 2 * Math.PI * i / points
                    const a = Math.cos(angle)
                    const b = Math.sin(angle)
                    const position = horizontal
                        ? project(a * Math.cos(axisPhase), b, a * Math.sin(axisPhase), cx, cy, radius, turn, tilt)
                        : project(a, Math.sin(axisPhase) * 0.64, b, cx, cy,
                                  radius * Math.sqrt(1 - Math.pow(Math.sin(axisPhase) * 0.64, 2)), turn, tilt)
                    if (previous) {
                        const front = (position[2] + previous[2]) < 0
                        ctx.strokeStyle = tone(front ? root.tint : root.secondaryTint,
                                               (front ? 0.61 : 0.24) + root.impact * 0.17)
                        ctx.lineWidth = front ? 1.22 : 0.8
                        ctx.beginPath()
                        ctx.moveTo(previous[0], previous[1])
                        ctx.lineTo(position[0], position[1])
                        ctx.stroke()
                    }
                    previous = position
                }
            }
        }

        function prism(colorA, colorB, amount, turn) {
            const keep = 1 - amount
            const r = colorA.r * keep + colorB.r * amount
            const g = colorA.g * keep + colorB.g * amount
            const b = colorA.b * keep + colorB.b * amount
            return Qt.rgba(r * (1 - turn) + b * turn,
                           g * (1 - turn) + r * turn,
                           b * (1 - turn) + g * turn,
                           Math.max(colorA.a, colorB.a))
        }

        function ribbonHeight(t, phase, band, crest, spread) {
            const bend = Math.sin(t * Math.PI * 1.20 - phase) * 0.077
            const ripple = Math.sin(t * Math.PI * 3.75 + phase * 1.7 + band * 0.8) * 0.019
            const ridge = Math.exp(-Math.pow((t - crest) / spread, 2))
            return height * (0.79 - t * 0.18 + bend + ripple + band * 0.043 - ridge * root.impact * 0.119)
        }

        function ribbon(ctx, band, size, phase, crest, spread, emphasis, colorA, colorB) {
            const count = 28
            const x0 = width * 0.12
            const span = width * 0.91
            const start = band === 0 ? 0.19 : band === 1 ? 0.42 : 0.66
            const tilt = Math.sin(phase * 0.6 + band * 0.9)
            const tintA = prism(colorA, colorB, start, 0.10 + tilt * 0.10)
            const tintB = prism(colorB, colorA, start, 0.25 - tilt * 0.12)
            const sheen = prism(colorA, colorB, 0.41, 0.39 + tilt * 0.14)
            const gradient = ctx.createLinearGradient(x0, height * 0.82, x0 + span, height * 0.60)
            gradient.addColorStop(0, tone(tintA, 0))
            gradient.addColorStop(0.19, tone(tintA, emphasis * 0.33))
            gradient.addColorStop(Math.max(0.25, Math.min(0.64, crest - 0.07)), tone(tintB, emphasis * 0.66))
            gradient.addColorStop(Math.max(0.65, Math.min(0.90, crest + 0.07)), tone(sheen, emphasis))
            gradient.addColorStop(1, tone(tintB, 0))
            ctx.fillStyle = gradient
            ctx.beginPath()
            for (let i = 0; i <= count; ++i) {
                const t = i / count
                const y = ribbonHeight(t, phase, band, crest, spread)
                if (i === 0) ctx.moveTo(x0, y)
                else ctx.lineTo(x0 + t * span, y)
            }
            for (let i = count; i >= 0; --i) {
                const t = i / count
                const taper = Math.sin(t * Math.PI)
                const ridge = Math.exp(-Math.pow((t - crest) / spread, 2))
                const thickness = size * taper * (0.025 + band * 0.008 + root.strength * 0.025
                                                  + ridge * root.impact * 0.085)
                ctx.lineTo(x0 + t * span, ribbonHeight(t, phase, band, crest, spread) + thickness)
            }
            ctx.closePath()
            ctx.fill()

            // The caustic is a narrow feathered highlight that follows the ribbon crest.
            if (band === 0 && root.impact > 0.015) {
                ctx.strokeStyle = gradient
                ctx.lineWidth = 1 + root.impact * 1.9
                ctx.beginPath()
                for (let i = 0; i <= 9; ++i) {
                    const t = Math.max(0, Math.min(1, crest - 0.14 + i * 0.031))
                    const x = x0 + t * span
                    const y = ribbonHeight(t, phase, band, crest, spread)
                    if (i === 0) ctx.moveTo(x, y)
                    else ctx.lineTo(x, y)
                }
                ctx.stroke()
            }
        }

        function aurora(ctx, size, depth) {
            const phase = root.phase
            const crest = 0.57 + Math.sin(phase * 0.83) * 0.24
            const spread = 0.099 + root.impact * 0.096
            const emphasis = (depth ? 0.38 : 0.70) * (0.44 + root.strength * 0.22 + root.impact * 0.34)
            for (let band = 2; band >= 0; --band)
                ribbon(ctx, band, size, phase + band * 0.24, crest, spread,
                       emphasis * (1 - band * 0.18), root.tint, root.secondaryTint)
        }

        onPaint: {
            const ctx = getContext("2d")
            ctx.reset()
            ctx.clearRect(0, 0, width, height)
            if (width <= 0 || height <= 0) return
            const size = Math.min(width, height)
            const strength = root.strength
            const impact = root.impact
            const shift = root.mode === "depth" && root.reactive ? Math.sin(root.phase * 0.7) : 0
            const cx = width * ((root.mode === "depth" ? 0.72 : 0.65) + shift * 0.014)
            const cy = height * (root.mode === "depth" ? 0.65 : 0.55)
            const radius = size * (0.50 + strength * 0.08 + impact * 0.06)

            mist(ctx, cx, cy, radius * 1.18, root.tint, 0.47 + strength * 0.22)
            mist(ctx, width * 0.40, height * 0.64, size * 0.57, root.secondaryTint, 0.32)
            if (root.reactive && root.mode === "beat" && impact > 0)
                mist(ctx, cx + size * 0.11, cy - size * 0.08, radius * 0.59, root.tint, impact * 0.62)
            if (root.mode === "beat" || root.mode === "depth") aurora(ctx, size, root.mode === "depth")
            if (root.mode === "depth") {
                const orb = radius * 0.56
                mist(ctx, cx - orb * 0.23, cy - orb * 0.22, orb * 1.12, root.secondaryTint, 0.39 + impact * 0.28)
                lattice(ctx, cx, cy, orb, root.phase, 0.46 + Math.sin(root.phase * 0.42) * 0.22)
            }
        }
    }
}
