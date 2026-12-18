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
    Text {
        anchors.centerIn: parent
        text: "\uf0e3"
        font: root.theme.bar.iconFont
        color: hover.containsMouse ? root.theme.colors.accent : root.theme.colors.text
    }
    MouseArea {
        id: hover
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        ToolTip.visible: containsMouse && !panel.visible
        ToolTip.text: "Буфер обмена"
        onClicked: root.togglePopup()
    }
    function togglePopup() {
        Shared.PopupCoordinator.toggle("ruvez.clipboard", panel, {open: root.openOrdinaryPopup})
    }
    function openGroupedPopup(context) {
        Shared.PopupCoordinator.request("ruvez.clipboard", panel, {open: target => root.openOrdinaryPopup(target, context)})
    }
    function openOrdinaryPopup(_popup, context) {
        if (!panel.prepareLauncher(context)) panel.place(root, root.bar.edge,root.theme.popup.gap,"center")
        panel.open()
        root.refresh()
    }
    Component.onDestruction: panel.hide()
    function localFile(name: string): string { return decodeURIComponent(String(Qt.resolvedUrl(name)).substring(8)) }
    property var items: []
    property string message: ""
    property bool changing: false
    property string actionMessage: ""
    readonly property bool actionBusy: changing || workerLoader.item?.running === true
    function actionReply(action: string,result: string,code: int): string {
        const output = result.trim().toLowerCase()
        if (code === 0 && (action === "copy" ? output === "success" : action === "delete" && output === "true"))
            return ""
        return action === "copy" ? "Не удалось скопировать запись." : "Не удалось удалить запись."
    }
    function refresh() { request("list","") }
    function request(action: string, key: string) {
        const worker = workerLoader.item
        if (!worker || worker.running || changing) return
        changing = action !== "list"
        if (changing) actionMessage = ""
        worker.operation = action
        worker.command = [localFile("History.exe")].concat(action==="list"?[]:[action,key])
        worker.run()
    }
    Loader {
        id: workerLoader
        active: panel.visible || root.changing
        sourceComponent: Process {
            property string operation
            property var snapshot: null
            active: false
            encoding: "utf-8"
            timeout: 12000
            onFinished: code => {
                if (operation !== "list") {
                    const action = operation
                    const problem = root.actionReply(action,String(output),code)
                    Qt.callLater(() => {
                        root.changing = false
                        if (!panel.visible) return
                        root.actionMessage = problem
                        if (problem) return
                        if (action === "copy") panel.hide()
                        else root.refresh()
                    })
                    return
                }
                const text = String(output)
                try {
                    if (code !== 0) throw new Error("Clipboard read failed")
                    if (text !== snapshot) {
                        const items = JSON.parse(text.replace(/^\uFEFF/, ""))
                        if (!Array.isArray(items)) throw new Error("Invalid clipboard snapshot")
                        root.items = items
                        snapshot = text
                    }
                    root.message = root.items.length ? "" : "История пуста"
                } catch (error) { root.message = "Не удалось загрузить историю." }
            }
            onFailed: {
                if (operation === "list") {
                    if (panel.visible) root.message = "Не удалось загрузить историю."
                } else {
                    const problem = root.actionReply(operation,"",1)
                    Qt.callLater(() => {
                        root.changing = false
                        if (panel.visible) root.actionMessage = problem
                    })
                }
            }
        }
    }
    Connections {
        target: panel
        function onVisibleChanged() { if (!panel.visible) { root.items=[]; root.message=""; root.actionMessage="" } }
    }
    Timer { interval: 3000; running: panel.visible; repeat: true; onTriggered: root.refresh() }
    Shared.AnimatedPopup {
        id: panel
        anchor: root
        theme: root.theme
        font: root.theme.popup.font
        title: "Буфер обмена"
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
                Label { text: "Буфер обмена"; font.bold: true; font.pixelSize: 17 }
                Label {
                    visible: !!text
                    Layout.fillWidth: true
                    wrapMode: Text.Wrap
                    text: root.actionMessage || root.message || (!root.items.length && root.actionBusy ? "Загрузка…" : "")
                }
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
                        height: modelData.image ? 92 : 62
                        radius: 10
                        color: root.theme.colors.card
                        RowLayout {
                            anchors.fill: parent
                            anchors.margins: 8
                            Image { visible: !!source.toString(); source: entry.modelData.image; cache: false; Layout.preferredWidth: 80; Layout.preferredHeight: 70; fillMode: Image.PreserveAspectFit }
                            ColumnLayout {
                                Layout.fillWidth: true
                                Label {
                                    Layout.fillWidth: true
                                    text: entry.modelData.title
                                    textFormat: Text.PlainText
                                    maximumLineCount: 2
                                    elide: Text.ElideRight
                                    wrapMode: Text.WrapAnywhere
                                }
                                
                            }
                            ToolButton { font: root.theme.bar.iconFont; text: "\ue8c8"; Accessible.name: "Копировать"; enabled: !root.actionBusy; onClicked: root.request("copy",entry.modelData.id) } ToolButton { font: root.theme.bar.iconFont; text: "\ue74d"; Accessible.name: "Удалить"; enabled: !root.actionBusy; onClicked: root.request("delete",entry.modelData.id) }
                        }
                    }
                }
            }
        }
    }
}
