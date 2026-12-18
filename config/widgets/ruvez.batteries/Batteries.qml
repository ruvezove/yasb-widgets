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
    component Settings: QtObject {
        property int lowBattery: 20
    }
    readonly property Settings settings: Settings {}
    property var mice: []
    property string usbSnapshot: ""

    readonly property var devices: {
        const result = mice.filter(m => valid(m.level)).map(m => ({kind:"mouse", hideLevel: !!m.receiver || /VCAMO12/i.test(m.name), name: m.name === "VCAMO12" ? "Vitumi VCAMO12" : m.name === "USB mouse" ? "USB-мышь" : m.name, source: m.receiver ? "USB-приёмник · 2,4 ГГц" : "USB-мышь", level: m.level, charging: m.charging}))
        if (monitor.radioOn) {
            for (let i = 0; i < paired.count; i++) {
                const d = paired.itemAt(i)
                if (d && d.connected && valid(d.battery)) result.push({kind:d.kind,name: d.name, source: "Bluetooth", level: d.battery, charging: false})
            }
        }
        return result
    }
    function valid(level: var): bool {
        return typeof level === "number" && Number.isFinite(level) && level > 0 && level <= 100
    }
    readonly property var icons: ({
        mouse: "\ue962", headphones: "\ue7f6", headset: "\ue95b", speaker: "\ue7f5",
        keyboard: "\ue765", phone: "\ue8ea", controller: "\ue7fc", watch: "\ue918",
        tablet: "\ue70a", laptop: "\ue7f8", computer: "\ue950"
    })
    readonly property string summary: devices.map(d => d.name + "   " + reading(d)).join("\n")
    function reading(d: var): string {
        return (d.charging ? "Заряжается · " : "") + d.level + "%"
    }
    BluetoothMonitor { id: monitor; watching: true }
    Repeater {
        id: paired
        model: monitor.devices
        delegate: Item {
            required property bool connected
            required property string kind
            required property string name
            required property int battery
            visible: false
        }
    }
    property bool usbDirty: false
    Connections {
        target: Shared.DeviceEvents
        function onDevicesChanged() { root.refreshUsb() }
    }
    function refreshUsb() {
        usbDirty = true
        usbSnapshot = ""
        mice = []
        settle.restart()
    }
    Timer {
        id: settle
        interval: 500
        onTriggered: {
            if (usb.running) { restart(); return }
            root.usbDirty = false
            usb.run()
        }
    }
    Process {
        id: usb
        active: true
        interval: 120000
        timeout: 30000
        encoding: "utf-8"
        command: [Environment.value("SystemRoot") + "/System32/WindowsPowerShell/v1.0/powershell.exe",
            "-NoProfile", "-NonInteractive", "-ExecutionPolicy", "Bypass", "-File",
            decodeURIComponent(String(Qt.resolvedUrl("Usb.ps1")).substring(8))]
        onFinished: code => {
            if (root.usbDirty) return
            try {
                const text = String(output)
                if (text === root.usbSnapshot) return
                root.mice = JSON.parse(text).devices
                root.usbSnapshot = text
            } catch (e) { root.usbSnapshot = ""; root.mice = [] }
        }
        onFailed: { if (root.usbDirty) return; root.usbSnapshot = ""; root.mice = [] }
    }
    visible: devices.length > 0
    onVisibleChanged: if (!visible && popup.visible) popup.hide()
    implicitWidth: visible ? display.implicitWidth + 4 : 0
    implicitHeight: display.implicitHeight
    Accessible.role: Accessible.Button
    Accessible.name: "Заряд устройств"
    function toggle() {
        Shared.PopupCoordinator.toggle("ruvez.batteries", popup, {open: root.openOrdinaryPopup})
    }

    function openOrdinaryPopup(_popup) {
        if (!visible) return
        popup.place(root, bar.edge, theme.popup.gap, "center")
        popup.open()
    }
    Accessible.onPressAction: toggle()
    Row {
        id: display
        anchors.centerIn: parent
        spacing: 9
        Repeater {
            model: root.devices
            delegate: Row {
                id: indicator
                required property var modelData
                spacing: 4
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    font: root.theme.bar.iconFont
                    color: root.theme.colors.text
                    text: root.icons[indicator.modelData.kind] || "\ue702"
                }
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    visible: !indicator.modelData.hideLevel
                    text: indicator.modelData.level + "%"
                    font: root.theme.bar.font
                    color: indicator.modelData.charging ? root.theme.colors.accent : indicator.modelData.level <= root.settings.lowBattery ? "#ff977c" : root.theme.colors.text
                }
            }
        }
    }
    MouseArea {
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: root.toggle()
        ToolTip.visible: containsMouse && !popup.visible
        ToolTip.delay: 350
        ToolTip.text: root.summary || "Заряд устройств"
    }
    Component.onDestruction: popup.hide()
    Shared.AnimatedPopup {
        id: popup
        anchor: root
        objectName: "popup"
        title: "Заряд устройств"
        theme: root.theme
        font: root.theme.popup.font
        width: 340
        height: 82 + Math.max(62, Math.min(372,root.devices.length * 62))
        onHeightChanged: if (visible) place(root,root.bar.edge,root.theme.popup.gap,"center")
        surfaceItem: surface
        Rectangle {
            id: surface
            anchors.fill: parent
            color: root.theme.popup.background
            border.color: root.theme.popup.border
            radius: root.theme.popup.radius
            ColumnLayout {
                anchors.fill: parent
                anchors.margins: 14
                spacing: 8
                RowLayout {
                    Label { text: "Заряд устройств"; font.bold: true; Layout.fillWidth: true }
                    Button { text: usb.running ? "Проверка…" : "Обновить"; enabled: !usb.running; onClicked: usb.run() }
                }
                ListView {
                    id: list
                    Layout.fillHeight: true
                    Layout.fillWidth: true
                    clip: true
                    model: popup.visible ? root.devices : []
                    ScrollBar.vertical: ScrollBar {}
                    Label {
                        visible: !list.count
                        anchors.centerIn: parent
                        text: "Нет подключённых устройств"
                    }
                    delegate: Item {
                        id: entry
                        required property var modelData
                        width: list.width - 8
                        height: 62
                        ColumnLayout {
                            anchors.fill: parent
                            anchors.topMargin: 5
                            anchors.bottomMargin: 5
                            spacing: 3
                            RowLayout {
                                Label {
                                    Layout.fillWidth: true
                                    textFormat: Text.PlainText
                                    text: entry.modelData.name
                                    elide: Text.ElideRight
                                }
                                Label {
                                    font: root.theme.bar.iconFont
                                    text: root.icons[entry.modelData.kind] || "\ue702"
                                }
                                Label { text: root.reading(entry.modelData) }
                            }
                            Label {
                                text: entry.modelData.source
                                font.pixelSize: 11
                                color: root.theme.colors.textSecondary
                            }
                            Rectangle {
                                visible: root.valid(entry.modelData.level)
                                Layout.fillWidth: true
                                height: 4
                                radius: 2
                                color: root.theme.colors.hover
                                Rectangle {
                                    width: parent.width * Math.max(0,entry.modelData.level) / 100
                                    height: 4
                                    radius: 2
                                    color: entry.modelData.level <= root.settings.lowBattery ? "#ff977c" : root.theme.colors.accent
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
