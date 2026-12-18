pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls
import Yasb
import Yasb.Bar
import Yasb.Common
import Yasb.Themes
import "../ruvez.shared" as Shared

Item {
    id: root
    required property BarBase bar
    readonly property Theme theme: bar.theme
    KeyboardLanguage { id: keyboard; updateInterval: 500 }
    implicitWidth: code.implicitWidth + 8
    implicitHeight: code.implicitHeight
    activeFocusOnTab: true
    Accessible.role: Accessible.Button
    Accessible.name: "Язык ввода"
    Accessible.onPressAction: toggle()
    Keys.onReturnPressed: toggle()
    Keys.onSpacePressed: toggle()
    Component.onDestruction: popup.hide()
    function toggle() {
        Shared.PopupCoordinator.toggle("ruvez.language", popup, {open: root.openOrdinaryPopup})
    }

    function openOrdinaryPopup(_popup) {
        keyboard.rememberWindow()
        keyboard.refresh()
        popup.place(root, bar.edge, theme.popup.gap, "center")
        popup.open()
    }
    Text {
        id: code
        anchors.centerIn: parent
        font: root.theme.bar.font
        color: root.theme.colors.text
        text: {
            const active = keyboard.layouts.find(item => item.current)
            return active?.code || String(keyboard.language.language_code || "–").toUpperCase()
        }
    }
    MouseArea {
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        ToolTip.visible: containsMouse && !popup.visible
        ToolTip.delay: 400
        ToolTip.text: keyboard.language.full_layout_name || keyboard.language.full_name || "Язык ввода"
        onClicked: root.toggle()
    }
    Shared.AnimatedPopup {
        id: popup
        title: "Язык ввода"
        objectName: "popup"
        anchor: root
        theme: root.theme
        font: root.theme.popup.font
        width: 294
        height: Math.min(root.Screen.desktopAvailableHeight - 90, 54 + Math.max(1,keyboard.layouts.length) * 54)
        surfaceItem: surface
        Rectangle {
            id: surface
            anchors.fill: parent
            color: root.theme.popup.background
            border.color: root.theme.popup.border
            radius: root.theme.popup.radius
            Label { x: 16; y: 14; text: "Раскладка клавиатуры"; font.bold: true }
            ListView {
                id: choices
                x: 8
                y: 44
                width: parent.width - 16
                height: parent.height - 54
                clip: true
                model: popup.visible ? keyboard.layouts : []
                ScrollBar.vertical: ScrollBar {}
                delegate: Button {
                    id: choice
                    required property var modelData
                    width: choices.width
                    height: 52
                    Accessible.name: modelData.name + " " + modelData.layout
                    onClicked: {
                        popup.close()
                        keyboard.activate(modelData.id)
                    }
                    background: Rectangle {
                        radius: 7
                        color: choice.modelData.current ? root.theme.colors.selected : choice.hovered ? root.theme.colors.hover : "transparent"
                        Rectangle {
                            visible: choice.modelData.current
                            anchors.verticalCenter: parent.verticalCenter
                            width: 3
                            height: 24
                            radius: 1.5
                            color: root.theme.colors.accent
                        }
                    }
                    contentItem: Row {
                        spacing: 6
                        Label { width: 46; anchors.verticalCenter: parent.verticalCenter; horizontalAlignment: Text.AlignHCenter; text: choice.modelData.code; font.bold: true }
                        Column {
                            width: parent.width - 58
                            anchors.verticalCenter: parent.verticalCenter
                            Label { width: parent.width; elide: Text.ElideRight; text: choice.modelData.name }
                            Label { width: parent.width; elide: Text.ElideRight; text: choice.modelData.layout; font.pixelSize: 11; color: root.theme.colors.textSecondary }
                        }
                    }
                }
            }
        }
    }
}
