pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "../ruvez.shared" as Shared

Shared.AnimatedPopup {
    id: popup
    title: qsTr("Ruve Media")
    centered: true
    initialScale: 1
    backdropItem: null
    font: theme.popup.font
    width: Math.min(365, (launcherContext?.screen?.width ?? 400) - 28)
    height: contents.implicitHeight + 32
    surfaceItem: sheet

    readonly property string statusLabel: {
        const state = Shared.PhonePowerPolicy.state
        if (state === "off") return qsTr("Выключено в YASB")
        if (state === "acl") return qsTr("Нет доступа к локальному каналу")
        if (state === "connected") return qsTr("Локальный канал готов")
        return qsTr("Ожидание моста Ruve Media")
    }

    onVisibleChanged: if (visible) Qt.callLater(() => { if (visible) localToggle.forceActiveFocus() })

    Rectangle {
        id: sheet
        anchors.fill: parent
        radius: popup.theme.popup.radius
        color: popup.theme.colors.background
        border.color: popup.theme.popup.border

        ColumnLayout {
            id: contents
            x: 16
            y: 16
            width: parent.width - 32
            spacing: 9

            Label {
                text: qsTr("Ruve Media")
                font.pixelSize: 19
                font.weight: Font.DemiBold
                color: popup.theme.colors.text
            }
            Switch {
                id: localToggle
                objectName: "ruveIntegrationToggle"
                text: qsTr("Интеграция с Ruve Media")
                checked: Shared.PhonePowerPolicy.optedIn
                onToggled: Shared.PhonePowerPolicy.setOptIn(checked)
                Accessible.name: text
            }
            Label {
                objectName: "ruveIntegrationStatus"
                Layout.fillWidth: true
                text: popup.statusLabel
                color: popup.theme.colors.text
                wrapMode: Text.Wrap
            }
            Label {
                Layout.fillWidth: true
                text: qsTr("Разрешает сопряжённому телефону менять доступность пункта «Питание», но не выполнять его команды. Разрешение в Ruve Media для Windows включается отдельно.")
                color: popup.theme.colors.textSecondary
                wrapMode: Text.Wrap
            }
        }
    }
}
