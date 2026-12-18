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
    property bool reachable: false
    property bool busy: false
    property bool inspecting: false
    property int sequence: 0
    property var pending: null
    property int requestId: 0
    // The reviewed installer places this fixed local host next to the QML.
    // QML never executes a path selected by mutable runtime state.
    readonly property string localHost: decodeURIComponent(String(Qt.resolvedUrl("SyncHost.exe")).replace(/^file:\/\/\//,""))
    property string workerPhase: ""
    property bool installing: false
    property string receipt: ""
    property int receiptPolls: 0
    function handoffInstall() {
        if (!visible || !installing || !sequence) return
        if (!reachable || !signedAssets || !availableTag) {
            cancelInstall()
            status = qsTr("Связь с GitHub не подтверждена. YASB не перезапускался.")
            return
        }
        workerPhase = "handoff"
        worker.command = [localHost,"handoff",String(sequence),availableTag]
        worker.run()
    }
    Timer { id: installPending; interval: 1300; onTriggered: popup.handoffInstall() }
    Timer {
        id: receiptTimer; interval: 750; repeat: true
        onTriggered: {
            if (!popup.visible || !popup.receipt || ++popup.receiptPolls > 18) {
                stop()
                popup.busy = false
                popup.receipt = ""
                if (popup.visible)
                    popup.status = qsTr("Состояние установки не подтверждено. Не запускайте её повторно до проверки.")
                return
            }
            if (worker.running) return
            popup.workerPhase = "receipt"
            worker.command = [popup.localHost,"status",String(popup.sequence),popup.receipt]
            worker.run()
        }
    }
    function cancelInstall() {
        if (workerPhase !== "preview" || !installing) return
        installPending.stop()
        sequence = 0
        busy = false
        installing = false
        workerPhase = ""
        status = qsTr("Установка отменена.")
    }
    onVisibleChanged: if (!visible) {
        reachable = false
        signedAssets = false
        reachability.stop()
        if (installing && workerPhase === "preview") cancelInstall()
        if (inspecting) {
            ++requestId
            pending?.abort()
            pending = null
            inspecting = false
            busy = false
        }
    }
    Timer {
        id: reachability; interval: 45000
        onTriggered: {
            popup.reachable = false
            popup.signedAssets = false
            if (popup.workerPhase === "preview" && popup.installing) popup.cancelInstall()
            if (!popup.busy)
                popup.status = qsTr("Проверка GitHub устарела. Проверьте снова перед установкой.")
        }
    }
    function checkRelease() {
        if (busy || !visible) return
        availableTag = ""
        sequence = 0
        signedAssets = false
        reachable = false
        reachability.stop()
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
                if (http.status === 403 || http.status === 429)
                    status = qsTr("GitHub ограничил частоту запросов. Попробуйте позже.")
                else if (http.status === 404)
                    status = qsTr("Опубликованный релиз не найден.")
                else
                    status = qsTr("GitHub недоступен. Проверьте подключение и повторите.")
                return
            }
            try {
                const raw = String(http.responseText)
                if (raw.length > 131072) throw Error()
                const data = JSON.parse(raw)
                if (data.draft !== false || data.prerelease !== false || typeof data.tag_name !== "string" || !/^v[0-9]+\.[0-9]+\.[0-9]+(-[A-Za-z0-9.-]{1,40})?$/.test(data.tag_name))
                    throw Error()
                availableTag = data.tag_name
                reachable = true
                reachability.restart()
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
        if (!visible || busy || !reachable || !signedAssets) return
        sequence = 0
        busy = true
        installing = true
        workerPhase = "stage"
        status = qsTr("Скачиваю и проверяю подпись и хэши…")
        worker.command = [localHost,"stage"]
        worker.run()
    }
    function acceptStage(d) {
        worker.active = false
        if (!busy || inspecting) return
        if (workerPhase === "receipt") {
            workerPhase = ""
            if (d?.pending !== false) return
            receipt = ""
            receiptTimer.stop()
            busy = false
            reachable = false
            signedAssets = false
            status = d.ok ? qsTr("Обновление применено.") : qsTr("Установка не завершилась. Проверьте GitHub снова.")
            return
        }
        if (workerPhase === "handoff") {
            installing = false
            workerPhase = ""
            if (d?.ok && d.accepted && typeof d.ticket === "string" && /^[0-9a-f]{32}$/.test(d.ticket)) {
                receipt = d.ticket
                receiptPolls = 0
                receiptTimer.restart()
                status = qsTr("Установка передана. Ожидаю подтверждения.")
            } else {
                reachable = false
                signedAssets = false
                busy = false
                status = qsTr("Не удалось начать безопасную установку. Проверьте GitHub снова.")
            }
            return
        }
        busy = false
        installing = false
        workerPhase = ""
        if (d?.ok === true && (d.rolledBack === true || d.notActive === true) && typeof d.tag === "string") {
            sequence = 0
            reachable = false
            signedAssets = false
            status = d.rolledBack
                ? qsTr("Релиз %1 откатился. Для обновления нужен релиз с более высоким номером.").arg(d.tag)
                : qsTr("Подписанный релиз %1 проверен, но не установлен. Нужен релиз с более высоким номером.").arg(d.tag)
            return
        }
        if (d?.ok === true && d.current === true && typeof d.tag === "string") {
            availableTag = d.tag
            sequence = 0
            status = qsTr("Релиз %1 уже подтверждён. Нового обновления нет.").arg(availableTag)
            return
        }
        if (d?.ok === true && typeof d.tag === "string" && Number.isInteger(d.sequence) && d.sequence > 0 && Array.isArray(d.changes)) {
            availableTag = d.tag
            sequence = d.sequence
            const newCount = Array.isArray(d.newWidgets) ? d.newWidgets.length : 0
            if (!newCount && !d.changes.length) {
                sequence = 0
                status = qsTr("Релиз %1 подтверждён; устанавливать нечего.").arg(availableTag)
                return
            }
            if (!visible) {
                sequence = 0
                status = qsTr("Релиз проверен. Повторите запрос установки, когда окно открыто.")
                return
            }
            busy = true
            installing = true
            workerPhase = "preview"
            status = qsTr("Подпись %1 проверена. Файлов к замене: %2; новых виджетов: %3. YASB перезапустится.").arg(availableTag).arg(d.changes.length).arg(newCount)
            installPending.restart()
        } else {
            sequence = 0
            reachable = false
            signedAssets = false
            reachability.stop()
            status = qsTr("Загрузка или проверка не завершилась. YASB не перезапускался. Проверьте GitHub снова.")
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
            popup.reachable = false
            popup.signedAssets = false
            popup.busy = false
            popup.status = qsTr("GitHub не ответил вовремя. Повторите проверку.")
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
                text: qsTr("Скачать и установить")
                enabled: !popup.busy && popup.reachable && popup.signedAssets
                onClicked: popup.stageUpdate()
            }
            Button {
                objectName: "cancelInstall"
                visible: popup.installing && popup.workerPhase === "preview"
                text: qsTr("Отмена")
                onClicked: popup.cancelInstall()
            }
        }
    }
}
