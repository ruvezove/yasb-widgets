pragma ComponentBehavior: Bound
import QtQuick

Window {
    id: edge
    required property var targetScreen
    required property var geometry
    required property int direction
    required property bool reducedMotion
    required property color foreground
    required property int edgeDistance
    required property string backToken
    property string gestureToken: ""
    signal requested(string action, string token)

    screen: targetScreen
    x: geometry?.x ?? 0
    y: geometry?.y ?? 0
    height: geometry?.height ?? 0
    width: geometry?.width ?? 0
    title: "Жест «Назад»"
    transientParent: null
    onXChanged: gestures.abort()
    onYChanged: gestures.abort()
    onHeightChanged: gestures.abort()
    onTargetScreenChanged: gestures.abort()
    onBackTokenChanged: gestures.abort()
    color: "transparent"
    flags: Qt.Tool | Qt.WindowStaysOnTopHint | Qt.FramelessWindowHint | Qt.WindowDoesNotAcceptFocus | Qt.NoDropShadowWindowHint

    Rectangle {
        anchors.centerIn: parent
        width: 3
        height: gestures.tracking ? 30 : 20
        radius: 1.5
        // A zero-alpha pixel of a Windows layered window is click-through.
        // Keep the same tiny native hit footprint without drawing a visible marker.
        color: "#01000000"
        Behavior on height {
            enabled: !edge.reducedMotion
            NumberAnimation { duration: 85; easing.type: Easing.OutCubic }
        }
    }

    NavigationGesture {
        id: gestures
        anchors.fill: parent
        enabled: edge.visible
        inwardDirection: edge.direction
        inwardTravel: edge.edgeDistance
        onTrackingChanged: if (tracking) edge.gestureToken = edge.backToken
        onRequested: action => edge.requested(action, edge.gestureToken)
    }
}