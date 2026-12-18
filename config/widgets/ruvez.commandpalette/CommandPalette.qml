pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import QtCore as Core
import Yasb
import Yasb.Bar
import Yasb.Themes
import "../ruvez.shared" as Shared
import "Palette.js" as Logic

Item {
    id: root
    required property BarBase bar
    readonly property Theme theme: bar.theme
    readonly property string defaultKeys: "ctrl+backslash"
    readonly property var localScript: [Environment.value("SystemRoot") + "/System32/WindowsPowerShell/v1.0/powershell.exe",
        "-NoProfile","-NonInteractive","-ExecutionPolicy","Bypass","-File"]
    readonly property var indexCommand: localScript.concat([decodeURIComponent(String(Qt.resolvedUrl("Index.ps1")).slice(8))])
    readonly property var terminalCommand: localScript.concat([decodeURIComponent(String(Qt.resolvedUrl("OpenCommandPrompt.ps1")).slice(8))])
    readonly property string iconBase: (Environment.value("LOCALAPPDATA").replace(/\\/g,"/") + "/YASB/").toLowerCase()
    property var localItems: []
    property string candidate: ""
    property bool capturing: false
    property string feedback: ""
    property string runError: ""
    property string selectedKey: ""
    property string selectedForQuery: ""
    property bool launching: false
    property int queryGeneration: 0
    readonly property var commands: [
        {title:"Настройки палитры",detail:"Горячая клавиша палитры",action:"palette-settings"},
        {title:"Открыть конфигурацию YASB",detail:"Конфигурация YASB",action:"config-dir"},
        {title:"Показать панель YASB",detail:"Панель YASB",action:"show-bar"},
        {title:"Перезагрузить конфигурацию YASB",detail:"Перезагрузка YASB",action:"reload"},
        {title:"Обновить каталог ярлыков",detail:"Перечитать Apps, носители и меню «Пуск»",aliases:["флешка","переиндексация"],action:"refresh-catalog"}
    ]
    readonly property var recentKeys: Logic.parseHistory(prefs.recentIds)
    readonly property var results: panel.visible ? Logic.search(query.text, commands.concat(localItems), recentKeys) : []
    readonly property int selected: Logic.selectionIndex(results, selectedForQuery === query.text ? selectedKey : "")
    readonly property var activeResult: results[selected] ?? null
    readonly property bool canReveal: !!activeResult && activeResult.kind==="shortcut" && !!Logic.directoryOf(activeResult.url)
    onResultsChanged: pinSelection()
    implicitWidth: 0
    implicitHeight: 0
    Accessible.ignored: true

    Connections {
        target: Shared.PopupCoordinator
        function onLauncherRequested(route, sourceBar, context) {
            if (route === "palette" && sourceBar === root.bar && !settingsPanel.visible)
                root.showSearchWithError("", context)
        }
    }


    Core.Settings {
        id: prefs
        location: Qt.url("file:///" + Environment.value("LOCALAPPDATA").replace(/\\/g,"/") + "/YASB/CommandPalette.ini")
        category: "CommandPalette"
        property string shortcut: root.defaultKeys
        property string recentIds: "[]"
    }
    Hotkey {
        screen: "primary"
        keys: root.capturing ? "" : (root.candidate || prefs.shortcut)
        onActivated: {
            if (root.candidate) {
                prefs.shortcut = root.candidate
                prefs.sync()
                root.candidate = ""
                confirmation.stop()
                root.feedback = "Сочетание подтверждено и сохранено."
            } else if (!settingsPanel.visible) {
                if (panel.visible && !panel.closing) panel.close()
                else root.showSearch()
            }
        }
    }
    Timer {
        id: confirmation
        interval: 8000
        onTriggered: {
            root.candidate = ""
            root.feedback = "Сочетание не сработало. Возможно, оно занято. Прежнее сочетание сохранено."
        }
    }
    function capture(event: var) {
        event.accepted = true
        if (event.isAutoRepeat) return
        if (event.key === Qt.Key_Escape) { capturing = false; feedback = ""; return }
        if ([Qt.Key_Control,Qt.Key_Shift,Qt.Key_Alt,Qt.Key_Meta].includes(event.key)) return
        let key = ""
        if (event.key >= Qt.Key_A && event.key <= Qt.Key_Z || event.key >= Qt.Key_0 && event.key <= Qt.Key_9)
            key = String.fromCharCode(event.key).toLowerCase()
        else if (event.key === Qt.Key_Backslash) key = "\\"
        else if (event.key === Qt.Key_Space) key = "space"
        else if (event.key >= Qt.Key_F1 && event.key <= Qt.Key_F12) key = "f" + (event.key - Qt.Key_F1 + 1)
        const value = Logic.hotkey(event.modifiers & Qt.ControlModifier, event.modifiers & Qt.AltModifier,
            event.modifiers & Qt.ShiftModifier, event.modifiers & Qt.MetaModifier,key)
        if (!value) {
            feedback = "Используй Ctrl, Alt или Win с буквой, цифрой, F1–F12, пробелом или \\."
            return
        }
        capturing = false
        if (value === prefs.shortcut) { feedback = "Это текущее сочетание."; return }
        // Wait for key release before registering the test binding.
        candidateDelay.value = value
        candidateDelay.restart()
    }
    Timer {
        id: candidateDelay
        property string value
        interval: 350
        onTriggered: {
            if (!settingsPanel.visible) return
            candidateProbe.testValue = value
            candidateProbe.command = root.indexCommand.concat(["-CheckChord",value])
            root.feedback = "Проверяю, свободно ли сочетание…"
            candidateProbe.run()
        }
    }
    Process {
        id: candidateProbe
        property string testValue
        active: false
        timeout: 5500
        encoding: "utf-8"
        onFinished: code => {
            if (!settingsPanel.visible) return
            const probe = String(output).trim()
            if (code !== 0 || probe !== "0") {
                root.feedback = probe === "1409" ? "Это сочетание уже занято. Старое сочетание сохранено."
                    : "Не удалось проверить сочетание. Старое сочетание сохранено."
                return
            }
            root.candidate = testValue
            root.feedback = "Нажми " + Logic.hotkeyLabel(testValue) + " ещё раз, чтобы подтвердить."
            confirmation.restart()
        }
        onFailed: if (settingsPanel.visible)
            root.feedback = "Не удалось проверить сочетание. Старое сочетание сохранено."
    }
    function openCentered(target: var) {
        target.x = Screen.virtualX + Math.round((Screen.width - target.width) / 2)
        target.y = Screen.virtualY + Math.round((Screen.height - target.height) / 2)
        target.open()
    }
    function showSearch() { showSearchWithError("") }

    function showSearchWithError(message: string, context: var) {
        if (panel.visible && !panel.closing && Shared.PopupCoordinator.owner === "palette.search") {
            launching = false
            runError = message
            query.forceActiveFocus()
            return
        }
        Shared.PopupCoordinator.request("palette.search", panel, {
            open: target => {
                query.clear()
                selectedForQuery = ""
                selectedKey = ""
                runError = message
                launching = false
                queryGeneration++
                if (target.prepareLauncher(context)) target.open()
                else openCentered(target)
                query.forceActiveFocus()
                pinSelection()
                console.info("Command Palette: window opened")
                refreshCatalog()
            }
        })
    }
    function showSettings() {
        const context = panel.launcherContext
        Shared.PopupCoordinator.request("palette.settings", settingsPanel, {
            open: target => {
                feedback = ""
                if (target.prepareLauncher(context)) target.open()
                else openCentered(target)
                setKeys.forceActiveFocus()
            }
        })
    }
    function pinSelection() {
        if (!results.length || (selectedKey && selectedForQuery === query.text)) return
        selectedKey = Logic.selectionKey(results[0])
        selectedForQuery = query.text
    }
    function move(amount: int) {
        if (!results.length) return
        const at = selected < 0 ? (amount < 0 ? results.length - 1 : 0)
            : (selected + amount + results.length) % results.length
        selectedKey = Logic.selectionKey(results[at])
        selectedForQuery = query.text
        matches.positionViewAtIndex(at,ListView.Contain)
    }
    function refreshCatalog() {
        if (panel.visible && !catalog.running) catalog.run()
    }
    function iconFor(value: var): string {
        const url=String(value || "")
        if (!/^file:\/\/\/[a-z]:\//i.test(url) || /%(?:00|2f|5c)/i.test(url)) return ""
        try {
            const local=decodeURIComponent(url.slice(8)).toLowerCase()
            const stem=local.startsWith(iconBase) ? local.slice(iconBase.length) : ""
            return /^(?:shortcuticons\/resources|commandpaletteicons|paletteicons|commandpalette\/icons)\/[a-f0-9]{24,64}\.png$/.test(stem) ? url : ""
        } catch (_) { return "" }
    }
    function checkLocal(url: string, kind: string, recentId: string) {
        if (pathVerifier.running || !/^file:\/\/\/[a-z]:\//i.test(url) || /%(?:00|2f|5c)/i.test(url)) return
        try {
            pathVerifier.command = root.indexCommand.concat(["-CheckPath",decodeURIComponent(url.slice(8)),"-Kind",kind])
        } catch (_) { runError = "Некорректный путь."; return }
        launching = true
        pathVerifier.targetUrl = url
        pathVerifier.recentId = recentId
        pathVerifier.generation = root.queryGeneration
        pathVerifier.run()
    }
    function reveal() {
        if (!panel.visible || panel.closing || launching || !canReveal) return
        checkLocal(Logic.directoryOf(activeResult.url),"folder","")
    }
    function launch(index: int) {
        if (!panel.visible || panel.closing || launching) return
        const item = results[index]
        if (!item) return
        if (item.action === "palette-settings") { showSettings(); return }
        if (item.action === "refresh-catalog") { refreshCatalog(); return }
        const prompt = Logic.commandPromptAction(item,query.text)
        if (prompt) {
            if (promptRunner.running) return
            launching = true
            promptRunner.generation = root.queryGeneration
            promptRunner.command = terminalCommand.concat(["-Mode",prompt])
            promptRunner.run()
            return
        }
        if (item.action) {
            if (actionRunner.running) return
            if (!["config-dir","show-bar","reload"].includes(item.action)) return
            const program = yasbc()
            if (!program) { root.runError = "Не найден yasbc.exe."; return }
            launching = true
            actionRunner.command = [program,item.action]
            actionRunner.run()
            panel.close()
            return
        }
        if (item.kind === "folder" || item.kind === "shortcut") {
            if (item.restricted) {runError = "Этот ярлык открывается только вручную через Проводник."; return}
            checkLocal(item.url,item.kind,item.kind === "shortcut" ? String(item.id ?? "") : "")
            return
        }
        if (item.kind === "web" && Logic.webAddress(item.url) === item.url) {
            launching = true
            openUrl(item.url,"")
        }
    }
    function openUrl(url: string,recentId: string) {
        if (!panel.visible || panel.closing) return
        if (!Qt.openUrlExternally(url)) {
            launching = false
            runError = "Не удалось открыть."
            return
        }
        if (recentId) {
            prefs.recentIds = JSON.stringify(Logic.recordHistory(recentId,recentKeys))
            prefs.sync()
        }
        panel.close()
    }
    Process {
        id: promptRunner
        property int generation: 0
        active: false
        timeout: 180000
        encoding: "utf-8"
        onFinished: code => {
            if (generation !== root.queryGeneration) return
            root.launching = false
            if (code === 0 && String(output).trim() === "started") {
                if (panel.visible) panel.close()
            } else if (panel.visible) {
                root.runError = String(output).trim() === "cancelled" ? "Запуск отменён." : "Не удалось открыть командную строку."
            }
        }
        onFailed: if (generation === root.queryGeneration && panel.visible) {
            root.launching = false
            root.runError = "Не удалось открыть командную строку."
        }
    }
    Process {
        id: pathVerifier
        property string targetUrl
        property string recentId
        property int generation: 0
        active: false
        timeout: 4000
        encoding: "utf-8"
        onFinished: code => {
            if (generation !== root.queryGeneration || !panel.visible || panel.closing) return
            if (code === 0 && String(output).trim() === "ok") root.openUrl(targetUrl,recentId)
            else {
                root.launching = false
                root.runError = String(output).trim() === "restricted"
                    ? "Этот ярлык открывается только вручную через Проводник." : "Путь уже недоступен."
            }
        }
        onFailed: if (generation === root.queryGeneration && panel.visible) {
            root.launching = false
            root.runError = "Не удалось проверить путь."
        }
    }
    function yasbc(): string {
        const program = String(Qt.application.arguments[0] || "")
        const end = Math.max(program.lastIndexOf("/"),program.lastIndexOf("\\"))
        const sibling = end < 0 ? "" : program.slice(0,end + 1) + "yasbc.exe"
        if (/^[a-z]:[\\/]/i.test(sibling) && FileStore.exists(sibling)) return sibling
        const installed = Environment.value("ProgramFiles") + "/YASB/yasbc.exe"
        return FileStore.exists(installed) ? installed : ""
    }
    Process {
        id: actionRunner
        active: false
        timeout: 8000
        onFailed: root.showSearchWithError("Команда YASB не выполнилась.")
    }
    Timer { id: mediaRefresh; interval: 450; onTriggered: root.refreshCatalog() }
    Connections {
        target: Shared.DeviceEvents
        function onDevicesChanged() { if (panel.visible) mediaRefresh.restart() }
    }
    Process {
        id: catalog
        active: false
        timeout: 12000
        encoding: "utf-8"
        command: root.indexCommand
        onFinished: {
            if (!panel.visible) return
            try {
                const decoded=JSON.parse(String(output))
                if (!Array.isArray(decoded)) throw new Error("catalog")
                root.localItems=decoded
            }
            catch (_) { root.runError = "Папки и ярлыки не загрузились." }
        }
        onFailed: if (panel.visible) root.runError = "Папки и ярлыки не загрузились."
    }
    Component.onDestruction: { panel.hide(); settingsPanel.hide() }

    Shared.AnimatedPopup {
        id: panel
        objectName: "ruvezCommandPalette"
        centered: true
        anchor: root
        title: "Палитра команд"
        theme: root.theme
        font: root.theme.popup.font
        width: Math.min(585,root.Screen.width - 32)
        height: Math.min(460,root.Screen.desktopAvailableHeight - 32)
        surfaceItem: searchSurface
        onVisibleChanged: if (visible) Qt.callLater(query.forceActiveFocus)
        Rectangle {
            id: searchSurface
            anchors.fill: parent
            color: root.theme.popup.background
            border.color: root.theme.popup.border
            radius: root.theme.popup.radius
            ColumnLayout {
                anchors.fill: parent
                anchors.margins: 14
                spacing: 8
                TextField {
                    id: query
                    Layout.fillWidth: true
                    placeholderText: "Приложение, команда, папка или адрес сайта"
                    onTextChanged: {
                            root.queryGeneration++
                        root.launching = false
                        root.runError = ""
                    }
                    function choose(event: var) {
                        if (event.isAutoRepeat) return
                        if (event.modifiers & Qt.AltModifier) root.reveal()
                        else if (event.modifiers === Qt.NoModifier) root.launch(root.selected)
                    }
                    Keys.onUpPressed: root.move(-1)
                    Keys.onDownPressed: root.move(1)
                    Keys.onReturnPressed: event => query.choose(event)
                    Keys.onEnterPressed: event => query.choose(event)
                    Keys.onEscapePressed: panel.close()
                }
                Label { visible: !!root.runError; text: root.runError; color: root.theme.colors.critical }
                Label { visible: catalog.running; text: "Обновляю ярлыки…"; color: root.theme.colors.textSecondary }
                Label { visible: !root.results.length && !catalog.running; text: "Ничего не найдено"; color: root.theme.colors.textSecondary }
                ListView {
                    id: matches
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    clip: true
                    model: root.results
                    currentIndex: root.selected
                    ScrollBar.vertical: ScrollBar {}
                    delegate: Column {
                        id: entry
                        required property int index
                        required property var modelData
                        width: matches.width
                        Label {
                            visible: entry.index === 0 || root.results[entry.index-1]?.groupLabel !== entry.modelData.groupLabel
                            width: parent.width
                            topPadding: 6
                            bottomPadding: 4
                            leftPadding: 8
                            text: entry.modelData.groupLabel ?? ""
                            color: root.theme.colors.textSecondary
                            font.pixelSize: 11
                            font.weight: Font.DemiBold
                        }
                        ItemDelegate {
                            id: actionLine
                            width: parent.width
                            height: 47
                            hoverEnabled: true
                            highlighted: root.selected === entry.index
                            activeFocusOnTab: false
                            Accessible.name: entry.modelData.title + (entry.modelData.elevated ? ", требуется подтверждение UAC" : "")
                            onClicked: root.launch(entry.index)
                            background: Rectangle {
                                radius: 7
                                color: actionLine.highlighted ? root.theme.colors.selected : actionLine.hovered ? root.theme.colors.hover : "transparent"
                            }
                            contentItem: RowLayout {
                                spacing: 10
                                Item {
                                    Layout.preferredWidth: 23
                                    Layout.preferredHeight: 23
                                    Image {
                                        id: appIcon
                                        anchors.fill: parent
                                        source: root.iconFor(entry.modelData.icon)
                                        sourceSize: Qt.size(32,32)
                                        asynchronous: true
                                        fillMode: Image.PreserveAspectFit
                                    }
                                    Text {
                                        anchors.centerIn: parent
                                        visible: appIcon.status !== Image.Ready
                                        text: entry.modelData.kind === "folder" ? "\ue8b7"
                                            : entry.modelData.kind === "web" ? "\ue774"
                                            : entry.modelData.elevated ? "\ue83d"
                                            : entry.modelData.kind === "prompt" ? "\ue756" : "\ue8a7"
                                        color: root.theme.colors.textSecondary
                                        font: root.theme.bar.iconFont
                                    }
                                }
                                ColumnLayout {
                                    Layout.fillWidth: true
                                    spacing: 2
                                    Label { Layout.fillWidth: true; text: entry.modelData.title; textFormat: Text.PlainText; elide: Text.ElideRight }
                                    Label {
                                        Layout.fillWidth: true
                                        text: entry.modelData.exe && entry.modelData.detail
                                            ? entry.modelData.detail + " · " + entry.modelData.exe : entry.modelData.detail ?? ""
                                        textFormat: Text.PlainText
                                        elide: Text.ElideRight
                                        color: root.theme.colors.textSecondary
                                        font.pixelSize: 11
                                    }
                                }
                            }
                        }
                    }
                }
                RowLayout {
                    Layout.fillWidth: true
                    Label {
                        Layout.fillWidth: true
                        text: "↑↓ выбор · Enter открыть · Esc закрыть"
                        color: root.theme.colors.textSecondary
                        font.pixelSize: 11
                    }
                    Button {
                        text: "Папка ярлыка"
                        enabled: root.canReveal && !root.launching
                        Accessible.name: "Открыть папку ярлыка, Alt+Enter"
                        onClicked: root.reveal()
                    }
                }
            }
        }
    }
    Shared.AnimatedPopup {
        id: settingsPanel
        objectName: "ruvezCommandPaletteSettings"
        centered: true
        anchor: root
        title: "Настройки палитры"
        theme: root.theme
        font: root.theme.popup.font
        width: Math.min(380,root.Screen.width - 32)
        height: 174
        surfaceItem: settingsSurface
        onVisibleChanged: if (!visible) {
            root.capturing = false
            root.candidate = ""
            candidateDelay.stop()
            confirmation.stop()
        }
        Rectangle {
            id: settingsSurface
            anchors.fill: parent
            color: root.theme.popup.background
            border.color: root.theme.popup.border
            radius: root.theme.popup.radius
            ColumnLayout {
                anchors.fill: parent
                anchors.margins: 14
                Label { text: "Глобальное сочетание"; font.bold: true }
                Button {
                    id: setKeys
                    Layout.fillWidth: true
                    text: root.capturing ? "Нажми сочетание:" : Logic.hotkeyLabel(prefs.shortcut)
                    enabled: !root.candidate && !candidateDelay.running && !candidateProbe.running
                    onClicked: { forceActiveFocus(); root.capturing = true; root.feedback = "" }
                    Keys.onPressed: event => { if (root.capturing) root.capture(event) }
                    Keys.onEscapePressed: event => {
                        if (root.capturing) root.capture(event)
                        else settingsPanel.close()
                    }
                }
                Label { Layout.fillWidth: true; text: root.feedback; wrapMode: Text.Wrap; color: root.theme.colors.textSecondary }
                Button { text: "Готово"; onClicked: settingsPanel.close(); Keys.onEscapePressed: settingsPanel.close() }
            }
        }
    }
}
