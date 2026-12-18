pragma ComponentBehavior: Bound
import QtQuick

Window {
    id: strip
    required property var targetScreen
    required property point positionDip
    required property bool reducedMotion
    required property color foreground
    required property color borderColor
    signal requested(string action)

    property string dockEdge: "bottom"
    property int inwardTravel: 39
    property int alongTravel: 39
    property int overviewDwell: 150
    property int launcherDwell: 750
    property int stripLength: 96
    property int stripThickness: 5
    property real stripOpacity: 1
    readonly property bool vertical: dockEdge === "left" || dockEdge === "right"
    readonly property int plainWidth: vertical ? Math.max(18, stripThickness + 8) : stripLength + 22
    readonly property int plainHeight: vertical ? stripLength + 22 : Math.max(18, stripThickness + 8)
    property int inputWidth: plainWidth
    property int inputHeight: plainHeight
    property point visualOffset: Qt.point(0,0)
    width: inputWidth
    height: inputHeight
    x: positionDip.x
    y: positionDip.y
    screen: targetScreen
    title: "Жесты навигации"
    transientParent: null
    onXChanged: gestures.abort()
    onYChanged: gestures.abort()
    onWidthChanged: gestures.abort()
    onHeightChanged: gestures.abort()
    onTargetScreenChanged: gestures.abort()
    color: "transparent"
    // Stay above ordinary maximized windows without taking focus. The root hides fullscreen.
    flags: Qt.Tool | Qt.WindowStaysOnTopHint | Qt.FramelessWindowHint | Qt.WindowDoesNotAcceptFocus | Qt.NoDropShadowWindowHint

    Rectangle {
        x: strip.visualOffset.x + (strip.plainWidth - width) / 2
        y: strip.visualOffset.y + (strip.plainHeight - height) / 2
        property real visualLength: strip.stripLength + (gestures.tracking ? (gestures.overviewReady ? 18 : 10) : 0)
        opacity: strip.stripOpacity
        height: strip.vertical ? visualLength : strip.stripThickness
        width: strip.vertical ? strip.stripThickness : visualLength
        radius: Math.min(width, height) / 2
        color: strip.foreground
        border.color: strip.borderColor
        border.width: 1
        Behavior on visualLength {
            enabled: !strip.reducedMotion
            NumberAnimation { duration: 85; easing.type: Easing.OutCubic }
        }
    }

    NavigationGesture {
        id: gestures
        anchors.fill: parent
        dockEdge: strip.dockEdge
        inwardTravel: strip.inwardTravel
        alongTravel: strip.alongTravel
        overviewDwell: strip.overviewDwell
        launcherDwell: strip.launcherDwell
        enabled: strip.visible
        onRequested: action => strip.requested(action)
    }
}
