pragma ComponentBehavior: Bound
import QtQuick
import Yasb.Common

BackdropPopup {
    id: popup

    required property Item surfaceItem
    property bool useBackdrop: true
    property bool centered: false
    property var launcherContext: null
    function repositionLauncher(): bool {
        const screen = launcherContext?.screen
        if (!screen) return false
        window.screen = screen
        x = screen.virtualX + Math.round((screen.width - width) / 2)
        y = screen.virtualY + Math.round((screen.height - height) / 2)
        return true
    }
    function prepareLauncher(context): bool {
        launcherContext = context ?? null
        return repositionLauncher()
    }
    onWidthChanged: if (launcherContext && visible) repositionLauncher()
    onHeightChanged: if (launcherContext && visible) repositionLauncher()
    property bool startAfterFirstFrame: false
    property real initialScale: 0.85
    property real reveal: 0
    property bool presented: false

    backdropItem: useBackdrop ? surfaceItem : null
    window.opacity: useBackdrop || presented ? 1 : 0

    enter: NumberAnimation {
        target: popup
        property: "reveal"
        to: popup.startAfterFirstFrame && !popup.presented ? 0 : 1
        duration: popup.launcherContext?.motion === false ? 0 : popup.theme.popup.openDuration
        easing.type: Easing.OutCubic
    }

    exit: NumberAnimation {
        target: popup
        property: "reveal"
        to: 0
        duration: popup.launcherContext?.motion === false ? 0 : popup.theme.popup.closeDuration
        easing.type: Easing.InCubic
    }

    Connections {
        target: popup.window
        enabled: !popup.useBackdrop
        function onFrameSwapped() {
            if (!popup.visible || popup.presented)
                return
            popup.presented = true
            if (popup.startAfterFirstFrame && !popup.closing)
                popup.enter.restart()
        }
    }

    Connections {
        target: popup
        function onVisibleChanged() {
            if (!popup.visible) {
                popup.enter.stop()
                popup.exit.stop()
                popup.reveal = 0
                popup.presented = false
                popup.launcherContext = null
            }
        }
    }

    Binding {
        popup.surfaceItem.opacity: popup.reveal
        popup.surfaceItem.scale: popup.initialScale + (1 - popup.initialScale) * popup.reveal
        popup.surfaceItem.transformOrigin: (popup.centered || popup.launcherContext) ? Item.Center
            : popup.side === "above" ? Item.Bottom
            : popup.side === "left" ? Item.Right
            : popup.side === "right" ? Item.Left : Item.Top
    }
}
