pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Yasb
import Yasb.Bar
import Yasb.Common
import Yasb.Themes
import "../ruvez.shared" as Shared

Item {
    id: root
    required property BarBase bar
    readonly property Theme theme: bar.theme
    implicitWidth: 26
    implicitHeight: 22
    Canvas {
        anchors.centerIn: parent
        width: root.theme.bar.iconFont.pixelSize
        height: width
        readonly property color ink: hover.containsMouse ? root.theme.colors.accent : root.theme.colors.text
        onInkChanged: requestPaint()
        onPaint: {
            const ctx = getContext("2d")
            ctx.reset()
            ctx.clearRect(0, 0, width, height)
            ctx.scale(width / 16, height / 16)
            ctx.strokeStyle = ink
            ctx.lineWidth = 1.25
            ctx.lineJoin = "round"
            ctx.lineCap = "round"
            ctx.beginPath()
            ctx.moveTo(4.5, 6)
            ctx.lineTo(4.5, 2)
            ctx.lineTo(11.5, 2)
            ctx.lineTo(11.5, 6)
            ctx.moveTo(6.75, 4)
            ctx.lineTo(6.75, 4.25)
            ctx.moveTo(9.25, 4)
            ctx.lineTo(9.25, 4.25)
            ctx.roundedRect(3, 6, 10, 8.5, 2, 2)
            ctx.stroke()
        }
    }
    MouseArea {
        id: hover
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        ToolTip.visible: containsMouse && !panel.visible
        ToolTip.text: "Устройства USB"
        onClicked: root.togglePopup()
    }
    function popupOptions(context: var): var {
        return {open: target => {
            if (!target.prepareLauncher(context)) target.place(root, root.bar.edge, root.theme.popup.gap, "center")
            target.open()
            if (target.visible) root.refresh()
        }}
    }
    function togglePopup() {
        Shared.PopupCoordinator.toggle("usb.main", panel, popupOptions())
    }
    function openGroupedPopup(context) {
        Shared.PopupCoordinator.request("usb.main", panel, popupOptions(context))
    }
    Component.onDestruction: panel.hide()
    function localFile(name: string): string { return decodeURIComponent(String(Qt.resolvedUrl(name)).substring(8)) }
    property var items: []
    property string message: ""
    function refresh() {
        const worker = workerLoader.item
        if (worker && !worker.running) worker.run()
    }
    Loader {
        id: workerLoader
        active: panel.visible
        sourceComponent: Process {
            property var snapshot: null
            command: [root.localFile("Devices.exe")]
            active: false
            encoding: "utf-8"
            timeout: 12000
            onFinished: {
                const text = String(output)
                try {
                    if (text !== snapshot) {
                        root.items = JSON.parse(text.replace(/^\uFEFF/, ""))
                        snapshot = text
                    }
                    root.message = root.items.length ? "" : "Устройств USB нет"
                } catch (error) { root.message = "Не удалось получить список устройств." }
            }
            onFailed: root.message = "Не удалось получить список устройств."
        }
    }
    Connections {
        target: panel
        function onVisibleChanged() { if (!panel.visible) { root.items=[]; root.message="" } }
    }
    Timer { interval: 3500; running: panel.visible; repeat: true; onTriggered: root.refresh() }
    Shared.AnimatedPopup {
        id: panel
        anchor: root
        theme: root.theme
        font: root.theme.popup.font
        title: "Устройства USB"
        width: 384
        height: Math.min(440,root.Screen.desktopAvailableHeight-72)
        surfaceItem: surface
        Rectangle {
            id: surface
            anchors.fill: parent
            color: root.theme.popup.background
            radius: root.theme.popup.radius
            border.color: root.theme.popup.border
            ColumnLayout {
                anchors.fill: parent
                anchors.margins: 16
                spacing: 8
                Label { text: "Устройства USB"; font.bold: true; font.pixelSize: 17 }
                Label { visible: !root.items.length; text: workerLoader.item?.running ? "Загрузка…" : root.message }
                ListView {
                    id: entries
                    Layout.fillHeight: true
                    Layout.fillWidth: true
                    clip: true
                    spacing: 4
                    ScrollBar.vertical: ScrollBar {}
                    model: root.items
                    delegate: Rectangle {
                        id: entry
                        required property var modelData
                        width: entries.width-10
                        height: 58
                        radius: 10
                        color: root.theme.colors.card
                        RowLayout {
                            anchors.fill: parent
                            anchors.margins: 8
                            Text { text: "\ue88e"; font: root.theme.bar.iconFont; color: root.theme.colors.accent }
                            ColumnLayout {
                                Layout.fillWidth: true
                                Label {
                                    Layout.fillWidth: true
                                    text: entry.modelData.title
                                    textFormat: Text.PlainText
                                    maximumLineCount: 1
                                    elide: Text.ElideRight
                                    wrapMode: Text.WrapAnywhere
                                }
                                Label { Layout.fillWidth: true; text: entry.modelData.port; font.pixelSize: 11; elide: Text.ElideRight; color: root.theme.colors.textSecondary }
                            }
                            
                        }
                    }
                }
            }
        }
    }
}
