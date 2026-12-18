pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "../ruvez.shared" as Shared

Shared.AnimatedPopup {
    id: popup
    title: qsTr("Обновления виджетов")
    centered: true
    initialScale: 1
    backdropItem: null
    surfaceItem: sheet
    width: Math.min(400,(launcherContext?.screen?.width ?? 420)-24)
    height: body.implicitHeight + 30
    property string status: qsTr("Проверка выполняется только по кнопке.")
    property bool busy: false
    property int requestId: 0
    property var pending: null
    onVisibleChanged: if (!visible) {
        ++requestId
        pending?.abort()
        pending = null
        busy = false
    }
    function checkRelease() {
        if (busy || !visible) return
        busy = true
        status = qsTr("Проверяю релизы…")
        const ticket = ++requestId
        const http = new XMLHttpRequest()
        pending = http
        http.onreadystatechange = () => {
            if (http.readyState !== XMLHttpRequest.DONE || ticket !== requestId) return
            pending = null
            busy = false
            if (http.status === 404) status = qsTr("Опубликованных релизов пока нет.")
            else if (http.status === 200) status = qsTr("GitHub сообщает о релизе. Подпись не проверена. Ничего не скачано и не установлено.")
            else status = qsTr("Не удалось проверить релизы GitHub.")
        }
        http.open("GET","https://api.github.com/repos/ruvezove/yasb-widgets/releases/latest")
        timeout.restart()
        http.send()
    }
    Timer {
        id: timeout; interval: 8000
        onTriggered: if (popup.busy) {
            ++popup.requestId
            popup.pending?.abort()
            popup.pending = null
            popup.busy = false
            popup.status = qsTr("GitHub не ответил вовремя.")
        }
    }
    Rectangle {
        id: sheet; anchors.fill: parent
        radius: popup.theme.popup.radius
        color: popup.theme.colors.background
        border.color: popup.theme.popup.border
        ColumnLayout {
            id: body; x: 15; y: 15; width: parent.width - 30; spacing: 8
            Label {
                text: qsTr("Обновления виджетов"); font.pixelSize: 18; color: popup.theme.colors.text
            }
            Label {
                Layout.fillWidth: true; text: popup.status; wrapMode: Text.Wrap; color: popup.theme.colors.textSecondary
            }
            Label {
                Layout.fillWidth: true; text: qsTr("Автоматическая установка заблокирована: доверенный ключ релиза не задан.")
                wrapMode: Text.Wrap; color: popup.theme.colors.textSecondary
            }
            Button {
                text: qsTr("Проверить GitHub"); enabled: !popup.busy; onClicked: popup.checkRelease()
            }
        }
    }
}
