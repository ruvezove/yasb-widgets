pragma ComponentBehavior: Bound
import QtQuick

Item {
    id: corner
    required property string route
    signal requested()

    z: 100
    width: Math.min(220, (parent?.width ?? 0) / 3)
    height: parent?.height ?? 0
    x: route === "controlcenter" ? (parent?.width ?? 0) - width :
        route === "palette" ? ((parent?.width ?? 0) - width) / 2 : 0
    y: 0
    onEnabledChanged: { mouseDrag.tracking = false }
    onWidthChanged: { mouseDrag.tracking = false }
    onHeightChanged: { mouseDrag.tracking = false }
    onXChanged: { mouseDrag.tracking = false }

    function finish(start, end) {
        const down = end.y - start.y
        if (down >= 38 && down >= 1.35 * Math.abs(end.x - start.x)) corner.requested()
    }

    // Observe the mouse from the bar, not an overlay sibling that can
    // consume a click before it reaches the widget under it.
    HoverHandler {
        id: mouseZone
        acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
        blocking: false
    }

    DragHandler {
        id: mouseDrag
        parent: corner.parent
        enabled: corner.enabled && (mouseZone.hovered || tracking)
        target: null
        acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
        acceptedButtons: Qt.LeftButton
        grabPermissions: PointerHandler.ApprovesTakeOverByAnything
        dragThreshold: 12
        xAxis.enabled: false
        property bool tracking: false
        property point start: Qt.point(0, 0)

        onGrabChanged: (transition, point) => {
            if (transition === PointerDevice.GrabPassive) {
                const local = corner.mapFromItem(null, point.scenePosition)
                tracking = corner.contains(local)
                start = point.scenePosition
            } else if (transition === PointerDevice.UngrabExclusive || transition === PointerDevice.UngrabPassive) {
                const released = tracking && corner.enabled && point.state === EventPoint.Released
                tracking = false
                if (released) corner.finish(start, point.scenePosition)
            } else if (transition === PointerDevice.CancelGrabPassive || transition === PointerDevice.CancelGrabExclusive) {
                tracking = false
            }
        }
    }

}
