pragma ComponentBehavior: Bound
import QtQuick

Item {
    id: round
    required property int diameter
    required property string glyph
    required property string label
    required property font glyphFont
    required property font labelFont
    required property color foreground
    required property color highlight
    property var themePalette: null
    readonly property color themedFill: !themePalette ? "transparent"
        : round.down && round.available ? themePalette.controlPressed
        : round.hovered && round.available ? themePalette.controlHover : themePalette.control
    property bool highlighted: false
    property bool down: false
    property bool hovered: false
    property bool available: true
    property bool graphite: false
    property bool animateHover: false
    property real hoverAmount: available && hovered ? 1 : 0
    readonly property real hoverDisplay: available ? hoverAmount : 0
    Behavior on hoverAmount {
        enabled: round.graphite && round.animateHover && round.available
        NumberAnimation { duration: 150; easing.type: Easing.OutCubic }
    }
    property int captionGap: 7
    readonly property alias labelHeight: caption.implicitHeight
    implicitWidth: diameter
    implicitHeight: diameter + captionGap + caption.implicitHeight
    opacity: available ? 1 : 0.48

    Rectangle {
        objectName: "round-action-disc"
        anchors.horizontalCenter: parent.horizontalCenter
        width: round.diameter
        height: width
        radius: width / 2
        scale: round.graphite && round.animateHover && round.available ? 1 + round.hoverDisplay * 0.065 : 1
        transform: Translate { y: round.graphite && round.animateHover && round.available ? -2 * round.hoverDisplay : 0 }
        border.width: (round.available && round.highlighted) ? 2 : 1
        border.color: (round.available && round.highlighted) ? round.highlight
            : round.themePalette ? round.themePalette.controlBorder
            : round.graphite ? Qt.rgba(0.30 + 0.20 * round.hoverDisplay, 0.32 + 0.20 * round.hoverDisplay, 0.35 + 0.20 * round.hoverDisplay, 1) : "#414141"
        gradient: Gradient {
            GradientStop {
                position: 0
                color: round.themePalette ? round.themedFill : round.graphite ? ((round.available && round.down) ? "#35373a"
                    : Qt.rgba(0.155 + 0.042 * round.hoverDisplay, 0.163 + 0.042 * round.hoverDisplay, 0.176 + 0.042 * round.hoverDisplay, 1))
                    : (round.available && round.down) ? "#323232" : (round.available && round.hovered) ? "#292929" : "#1c1c1c"
            }
            GradientStop {
                position: 1
                color: round.themePalette ? round.themedFill : round.graphite ? ((round.available && round.down) ? "#35373a"
                    : Qt.rgba(0.155 + 0.042 * round.hoverDisplay, 0.163 + 0.042 * round.hoverDisplay, 0.176 + 0.042 * round.hoverDisplay, 1))
                    : (round.available && round.down) ? "#191919" : "#0a0a0a"
            }
        }

        Text {
            objectName: "round-action-icon"
            anchors.centerIn: parent
            text: round.glyph
            textFormat: Text.PlainText
            color: (round.available && round.highlighted) ? round.highlight : round.foreground
            font.family: round.glyphFont.family
            font.weight: round.glyphFont.weight
            font.variableAxes: round.glyphFont.variableAxes
            font.pixelSize: Math.round(round.diameter * 0.43)
        }
    }

    Text {
        id: caption
        objectName: "round-action-label"
        anchors.horizontalCenter: parent.horizontalCenter
        y: round.diameter + round.captionGap
        width: parent.width
        text: round.label
        textFormat: Text.PlainText
        wrapMode: Text.Wrap
        horizontalAlignment: Text.AlignHCenter
        color: round.foreground
        font: round.labelFont
    }
}

