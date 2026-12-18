pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Yasb
import "../ruvez.shared" as Shared

Shared.AnimatedPopup {
    id: popup
    title: qsTr("Обновления виджетов")
    centered: true
    initialScale: 1
    backdropItem: null
    surfaceItem: sheet
    width: Math.min(440,(launcherContext?.screen?.width ?? 460)-24)
    height: body.implicitHeight + 30
    property string status: qsTr("Проверка и скачивание запускаются только вручную.")
    property string availableTag: ""
    property bool signedAssets: false
    property bool busy: false
    property bool inspecting: false
    property int sequence: 0
    property var pending: null
    property int requestId: 0
    readonly property string stageScript: String(Qt.resolvedUrl("Sync-Widgets.ps1")).replace(/^file:\/\/\//,"")
    onVisibleChanged: if (!visible && inspecting) {
        ++requestId
        pending?.abort()
        pending = null
        inspecting = false
        busy = false
    }
    function checkRelease() {
        if (busy || !visible) return
        availableTag = ""
        sequence = 0
        signedAssets = false
        busy = true
        inspecting = true
        status = qsTr("Проверяю GitHub…")
        const ticket = ++requestId
        const http = new XMLHttpRequest()
        pending = http
        http.onreadystatechange = () => {
            if (http.readyState !== XMLHttpRequest.DONE || ticket !== requestId) return
            timeout.stop()
            pending = null
            busy = false
            inspecting = false
            if (http.status !== 200) {
                status = http.status === 404 ? qsTr("Опубликованный релиз не найден.") : qsTr("Не удалось проверить GitHub.")
                return
            }
            try {
                const data = JSON.parse(String(http.responseText))
                if (typeof data.tag_name !== "string" || !/^v[0-9]+\.[0-9]+\.[0-9]+(-[A-Za-z0-9.-]{1,40})?$/.test(data.tag_name))
                    throw Error()
                availableTag = data.tag_name
                const assets = Array.isArray(data.assets) ? data.assets : []
                signedAssets = ["yasb-update.json","yasb-update.sig","yasb-update.zip"].every(n => assets.some(a => a?.name === n))
                status = signedAssets ? qsTr("Релиз %1 доступен. Подпись ещё не проверена.").arg(availableTag)
                                      : qsTr("Релиз %1 доступен, но в нём нет подписанного обновления.").arg(availableTag)
            } catch (_) {
                status = qsTr("Ответ GitHub не распознан.")
            }
        }
        http.open("GET","https://api.github.com/repos/ruvezove/yasb-widgets/releases/latest")
        timeout.restart()
        http.send()
    }
    function stageUpdate() {
        if (!visible || busy || !signedAssets) return
        sequence = 0
        busy = true
        status = qsTr("Скачиваю и проверяю подпись и хэши…")
        worker.command = ["powershell.exe","-NoProfile","-NonInteractive","-File",decodeURIComponent(stageScript),"-Mode","stage"]
        worker.run()
    }
    function acceptStage(d) {
        worker.active = false
        if (!busy || inspecting) return
        busy = false
        if (d?.ok === true && typeof d.tag === "string" && Number.isInteger(d.sequence) && d.sequence > 0 && Array.isArray(d.changes)) {
            availableTag = d.tag
            sequence = d.sequence
            status = qsTr("Подпись релиза %1 подтверждена. Файлов к замене: %2. Ничего ещё не установлено.").arg(availableTag).arg(d.changes.length)
        } else {
            sequence = 0
            status = qsTr("Не удалось подтвердить подписанное обновление. Профиль не менялся.")
        }
    }
    Process {
        id: worker; active: false; timeout: 70000; encoding: "utf-8"
        onFinished: _code => {
            try { popup.acceptStage(JSON.parse(String(output))) }
            catch (_) { popup.acceptStage(null) }
        }
        onFailed: popup.acceptStage(null)
    }
    Timer {
        id: timeout; interval: 8000
        onTriggered: if (popup.inspecting) {
            ++popup.requestId
            popup.pending?.abort()
            popup.pending = null
            popup.inspecting = false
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
            Label { text: qsTr("Обновления виджетов"); font.pixelSize: 18; color: popup.theme.colors.text }
            Label { Layout.fillWidth: true; text: popup.status; wrapMode: Text.Wrap; color: popup.theme.colors.textSecondary }
            Button { objectName: "checkUpdate"; text: qsTr("Проверить GitHub"); enabled: !popup.busy; onClicked: popup.checkRelease() }
            Button {
                objectName: "stageUpdate"
                text: qsTr("Скачать и проверить")
                enabled: !popup.busy && popup.signedAssets
                onClicked: popup.stageUpdate()
            }
            Label {
                visible: popup.sequence > 0
                Layout.fillWidth: true
                text: qsTr("Закройте YASB. Затем выполните команду в PowerShell. Если обновление прервётся, повторите команду с -Mode recover без параметра -Sequence.")
                wrapMode: Text.Wrap
                color: popup.theme.colors.textSecondary
            }
            TextArea {
                objectName: "applyCommand"
                visible: popup.sequence > 0
                Layout.fillWidth: true
                readOnly: true
                selectByMouse: true
                wrapMode: TextEdit.WrapAnywhere
                text: '& "$env:USERPROFILE/.config/yasb/widgets/ruvez.navigation/Sync-Widgets.ps1" -Mode apply -Sequence ' + popup.sequence
            }
        }
    }
}
