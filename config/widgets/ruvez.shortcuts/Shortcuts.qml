pragma ComponentBehavior: Bound
import QtQuick
import QtCore as Core
import QtQuick.Controls
import QtQuick.Layouts
import Yasb
import Yasb.Bar
import Yasb.Common
import Yasb.Themes
import "../ruvez.shared" as Shared
import "ShortcutOrder.js" as Order

Item {
    id: root
    required property BarBase bar
    readonly property Theme theme: bar.theme
    component Settings: QtObject {
        property string label: "Приложения"
    }
    readonly property Settings settings: Settings {}
    Core.Settings {
        id: prefs
        location: Qt.url("file:///" + Environment.value("LOCALAPPDATA").replace(/\\/g, "/") + "/YASB/ShortcutView.ini")
        category: "Apps"
        property string hiddenLinks: "[]"
        property int grid: 0
        property bool names: true
        property string hotkey: "ctrl+alt+space"
        property bool compact: false
        property int gridRows: 0
        property bool autoFit: true
        property string localSort: "frequent"
        property string diskSort: "frequent"
        property string launchHistory: "{}"
    }
    Timer {
        interval: 1
        running: true
        onTriggered: {
            if (!prefs.gridRows) {
                prefs.grid = prefs.grid || 5
                prefs.gridRows = prefs.grid
                prefs.sync()
            }
            root.execute("List")
        }
    }
    readonly property var sortModes: [
        { label: "Чаще запускаемые", key: "frequent" },
        { label: "Недавние", key: "recent" },
        { label: "По названию", key: "name" }
    ]
    readonly property var launchHistory: Order.readHistory(prefs.launchHistory)

    property int desktopIcon: 48
    readonly property int maxWidth: Math.max(320, Screen.width - 66)
    readonly property int maxHeight: Math.max(200, Screen.desktopAvailableHeight - 66)
    readonly property int extra: prefs.names ? 44 : 12
    readonly property int iconSize: prefs.autoFit ? desktopIcon : Math.max(16, Math.min(48,
        Math.floor(maxWidth / Math.max(1, prefs.grid)) - 12,
        Math.floor((maxHeight - 220) / Math.max(1, prefs.gridRows)) - extra))
    readonly property int tileHeight: iconSize + extra
    readonly property int tileWidth: prefs.compact ? tileHeight : Math.max(106, iconSize + 58)
    readonly property int columns: prefs.autoFit ? Math.max(1, Math.floor(Screen.width * 0.38 / tileWidth)) : Math.max(1, prefs.grid)
    readonly property int rows: prefs.autoFit ? Math.max(2, Math.min(7, Math.floor((maxHeight * 0.72 - 180) / tileHeight))) : (prefs.grid === 1 ? 5 : Math.max(1, prefs.gridRows))
    readonly property var layouts: [[1,1],[2,2],[3,3],[4,4],[5,5],[6,6],[7,7],[8,8],[9,9],[10,10],[11,11],[12,12],
        [5,3],[6,3],[7,3],[8,3],[9,3],[10,3],[11,3],[12,3]]
    property bool centered: false
    property bool recording: false
    readonly property string tapKeys: !recording && /^(ctrl|alt|shift|win)(\+(ctrl|alt|shift|win)){1,2}$/.test(prefs.hotkey) ? prefs.hotkey : ""
    onTapKeysChanged: {
        if (tapWatcher?.running) tapWatcher.kill()
        if (tapRetry) tapRetry.restart()
    }
    Timer {
        id: tapRetry
        interval: 120
        running: true
        onTriggered: {
            if (!root.tapKeys) return
            if (tapWatcher.running) { restart(); return }
            tapWatcher.command = [decodeURIComponent(String(Qt.resolvedUrl("ModifierTap.exe")).substring(8)), root.tapKeys]
            tapWatcher.run()
        }
    }
    Process {
        id: tapWatcher
        active: false
        timeout: 310000
        onFinished: code => {
            if (code === 0 && root.tapKeys && command[1] === root.tapKeys && String(output).trim() === "tap")
                root.toggleLibrary(true)
            if (root.tapKeys) tapRetry.restart()
        }
        onFailed: if (root.tapKeys) tapRetry.restart()
    }
    Hotkey {
        keys: root.recording || root.tapKeys ? "" : prefs.hotkey
        onActivated: root.toggleLibrary(true)
    }
    property string heldKeys: ""
    property string pendingModifiers: ""
    onRecordingChanged: { heldKeys = ""; pendingModifiers = "" }
    function modifiersFor(event: var): var {
        const keys = []
        if (event.modifiers & Qt.ControlModifier) keys.push("ctrl")
        if (event.modifiers & Qt.AltModifier) keys.push("alt")
        if (event.modifiers & Qt.ShiftModifier) keys.push("shift")
        if (event.modifiers & Qt.MetaModifier) keys.push("win")
        return keys
    }
    function previewKeys(keys: var) {
        heldKeys = keys.length > 3 ? "Слишком много клавиш" : keys.join(" + ").toUpperCase()
    }
    function shortcutFor(event: var): string {
        const keys = modifiersFor(event)
        if (keys.length < 1 || keys.length > 2) return ""
        if ([Qt.Key_Control, Qt.Key_Alt, Qt.Key_Shift, Qt.Key_Meta].includes(event.key)) return ""
        if (event.key === Qt.Key_Space) keys.push("space")
        else if (event.key >= Qt.Key_F1 && event.key <= Qt.Key_F12) keys.push("f" + (event.key - Qt.Key_F1 + 1))
        else if ((event.key >= Qt.Key_A && event.key <= Qt.Key_Z) || (event.key >= Qt.Key_0 && event.key <= Qt.Key_9))
            keys.push(String.fromCharCode(event.key).toLowerCase())
        else {
            const scan = event.nativeScanCode
            if (scan >= 16 && scan <= 25) keys.push("qwertyuiop"[scan - 16])
            else if (scan >= 30 && scan <= 38) keys.push("asdfghjkl"[scan - 30])
            else if (scan >= 44 && scan <= 50) keys.push("zxcvbnm"[scan - 44])
            else return ""
        }
        return keys.join("+")
    }
    function recordKey(event: var) {
        event.accepted = true
        if (event.isAutoRepeat) return
        if (event.key === Qt.Key_Escape) { recording = false; return }
        const keys = modifiersFor(event)
        const modifier = ({[Qt.Key_Control]:"ctrl", [Qt.Key_Alt]:"alt", [Qt.Key_Shift]:"shift", [Qt.Key_Meta]:"win"})[event.key]
        if (modifier && !keys.includes(modifier)) keys.push(modifier)
        previewKeys(keys)
        pendingModifiers = modifier && (keys.length === 2 || keys.length === 3) ? keys.join("+") : ""
        if (!modifier) saveShortcut(shortcutFor(event))
    }
    function releaseKey(event: var) {
        event.accepted = true
        if (event.isAutoRepeat) return
        if (pendingModifiers) saveShortcut(pendingModifiers)
        else previewKeys(modifiersFor(event))
    }
    function saveShortcut(shortcut: string) {
        if (!shortcut) return
        prefs.hotkey = shortcut
        prefs.sync()
        recording = false
    }
    function positionWindow(win: var) {
        if (win.repositionLauncher()) return
        if (centered) {
            win.x = Screen.virtualX + Math.round((Screen.width - win.width) / 2)
            win.y = Screen.virtualY + Math.round((Screen.height - win.height) / 2)
        } else win.place(root, bar.edge, theme.popup.gap, "center")
    }
    function reposition() {
        if (panel.visible) positionWindow(panel)
    }
    property var links: []
    property bool selecting: false
    property bool showHidden: false
    property var selectedIds: []
    property var pendingIds: []
    readonly property var hiddenIds: {
        try { const ids = JSON.parse(prefs.hiddenLinks); return Array.isArray(ids) ? ids : [] }
        catch (e) { return [] }
    }
    function key(entry: var): string {
        return (entry.drive ? (entry.volume || entry.drive) + "/" + entry.name : entry.url).toLowerCase()
    }
    readonly property var listed: links.filter(item => hiddenIds.includes(key(item)) === showHidden)
    function resetSelection() {
        selectedIds = []
        pendingIds = []
    }
    function pick(id: string) {
        selectedIds = selectedIds.includes(id) ? selectedIds.filter(x => x !== id) : selectedIds.concat([id])
    }
    function applySelection() {
        if (!pendingIds.length) return
        const next = showHidden ? hiddenIds.filter(x => !pendingIds.includes(x))
                                : Array.from(new Set(hiddenIds.concat(pendingIds)))
        prefs.hiddenLinks = JSON.stringify(next)
        prefs.sync()
        resetSelection()
        if (!listed.length) { selecting = false; showHidden = false }
        apps.positionViewAtBeginning()
    }
    function requestRemoval(all: bool) {
        pendingIds = all ? listed.map(item => key(item)) : selectedIds.slice()
    }
    property int volumeGeneration: 0
    function removePortable() {
        links = links.filter(item => !item.drive)
    }
    Connections {
        target: Shared.DeviceEvents
        function onVolumesChanged() {
            root.resetSelection()
            root.volumeGeneration++
            root.removePortable()
            rescan.restart()
        }
    }
    Timer {
        id: rescan
        interval: 750
        onTriggered: {
            if (worker.running) restart()
            else root.execute("List")
        }
    }
    Timer {
        interval: 8000
        repeat: true
        running: panel.visible && !root.selecting
        onTriggered: if (!worker.running) root.execute("List")
    }
    readonly property var matches: Order.filter(listed, search.text)
    readonly property var lines: {
        if (!panel.visible)
            return []
        const result = []
        for (let start = 0; start < matches.length;) {
            const first = matches[start]
            let end = start + 1
            while (end < matches.length && matches[end].drive === first.drive) end++
            result.push({title: first.driveLabel || "На этом ПК", count: end - start})
            const mode = first.drive ? prefs.diskSort : prefs.localSort
            const ordered = Order.sortGroup(matches.slice(start, end), mode, launchHistory, root.key)
            for (let i = 0; i < ordered.length; i += columns)
                result.push({items: ordered.slice(i, i + columns)})
            start = end
        }
        return result
    }
    property bool launching: false
    function activate(entry: var) {
        if (!panel.visible || launching || !entry || pendingIds.length) return
        if (selecting) { pick(key(entry)); return }
        const shortcut = entry.url
        const shortcutKey = key(entry)
        launching = true
        Qt.callLater(() => {
            try {
                if (Qt.openUrlExternally(shortcut)) {
                    panel.close()
                    prefs.launchHistory = Order.record(prefs.launchHistory, shortcutKey, Date.now())
                    prefs.sync()
                } else {
                    root.status = "Не удалось открыть ярлык."
                }
            } finally {
                launching = false
            }
        })
    }
    function acceptSearch(event: var) {
        event.accepted = true
        if (event.isAutoRepeat) return
        activate(lines.find(line => line.items)?.items[0])
    }
    property string status: ""
    implicitWidth: label.implicitWidth + 16
    implicitHeight: label.implicitHeight + 6
    Text {
        id: label
        anchors.centerIn: parent
        text: root.settings.label
        color: root.theme.colors.text
        font: root.theme.bar.font
    }
    property bool dialogInProgress: false

    function libraryOptions(fromKeyboard: bool, reset: bool, context: var): var {
        return {
            open: target => {
                target.prepareLauncher(context)
                root.prepareLibrary(fromKeyboard, reset)
                target.open()
                if (!target.visible) return
                search.forceActiveFocus()
                if (reset) root.updateLibraryList()
            },
            canDismiss: target => !target.pinned
        }
    }

    function prepareLibrary(fromKeyboard: bool, reset: bool) {
        centered = fromKeyboard
        if (reset) search.clear()
        positionWindow(panel)
    }

    function updateLibraryList() {
        if (worker.running) rescan.restart()
        else execute("List")
    }

    function showLibrary() {
        const context = options.launcherContext
        Shared.PopupCoordinator.request("apps.main", panel, libraryOptions(centered, false, context))
    }

    function showOptions() {
        const context = panel.launcherContext
        Shared.PopupCoordinator.request("apps.settings", options, {
            open: target => {
                if (!target.prepareLauncher(context)) root.positionWindow(target)
                target.open()
            },
            canDismiss: target => !target.pinned
        })
    }

    function openGroupedPopup(context) {
        if (!dialogInProgress && !(worker.running && worker.action !== "List"))
            Shared.PopupCoordinator.request("apps.main", panel, libraryOptions(false, true, context))
    }

    function execute(action: string) {
        if (worker.running) return
        dialogInProgress = action === "Add" || action === "Import" || action === "Export"
        worker.generation = volumeGeneration
        worker.action = action
        worker.command = [Environment.value("SystemRoot") + "/System32/WindowsPowerShell/v1.0/powershell.exe",
            "-NoProfile", "-STA", "-ExecutionPolicy", "Bypass", "-File",
            decodeURIComponent(String(Qt.resolvedUrl("library.ps1")).substring(8)), action]
        worker.run()
    }
    Process {
        id: worker
        property int generation: 0
        property string action: "List"
        active: false
        timeout: 600000
        encoding: "utf-8"
        onFinished: code => {
            try {
                const result = JSON.parse(String(output))
                root.desktopIcon = result.iconSize || 48
                if (generation === root.volumeGeneration) {
                    if (JSON.stringify(root.links) !== JSON.stringify(result.links)) root.links = result.links
                }
                else {
                    root.links = result.links.filter(item => !item.drive)
                    rescan.restart()
                }
                root.status = result.message
            } catch (e) { root.status = "Не удалось прочитать ярлыки." }
            root.dialogInProgress = false
        }
        onFailed: {
            root.dialogInProgress = false
            root.status = "Не удалось открыть папку ярлыков."
        }
    }
    function toggleLibrary(fromKeyboard: bool) {
        if (dialogInProgress || (worker.running && worker.action !== "List")) return
        if (panel.visible && !panel.closing && centered !== fromKeyboard) {
            const result = Shared.PopupCoordinator.request("apps.main", panel, libraryOptions(fromKeyboard, true))
            if (result === "already-open") {
                prepareLibrary(fromKeyboard, true)
                search.forceActiveFocus()
                updateLibraryList()
            }
            return
        }
        Shared.PopupCoordinator.toggle("apps.main", panel, libraryOptions(fromKeyboard, true))
    }
    MouseArea {
        anchors.fill: parent
        cursorShape: Qt.PointingHandCursor
        onClicked: root.toggleLibrary(false)
    }
    Component.onDestruction: { tapWatcher.kill(); panel.hide(); options.hide() }
    Shared.AnimatedPopup {
        useBackdrop: false
        centered: root.centered
        id: panel
        objectName: "popup"
        title: "Приложения"
        pinned: root.dialogInProgress
        onVisibleChanged: if (!visible) {
            root.resetSelection()
            root.selecting = false
            root.showHidden = false
        }
        anchor: root
        theme: root.theme
        font: root.theme.popup.font
        width: Math.min(root.Screen.width - 24, Math.max(356, root.columns * root.tileWidth + 42))
        height: Math.min(root.Screen.desktopAvailableHeight - 66, root.rows * root.tileHeight + toolbar.implicitHeight + 64)
        onWidthChanged: Qt.callLater(root.reposition)
        onHeightChanged: Qt.callLater(root.reposition)
        surfaceItem: surface
        Rectangle {
            id: surface
            anchors.fill: parent
            radius: root.theme.popup.radius
            color: root.theme.popup.background
            border.color: root.theme.popup.border
            ColumnLayout {
                anchors.fill: parent
                id: toolbar
                anchors.margins: 16
                spacing: 10
                Label {
                    text: "Все приложения"
                    font.weight: Font.Medium
                    font.pixelSize: 19
                    Layout.fillWidth: true
                    wrapMode: Text.Wrap
                }
                RowLayout {
                    Layout.alignment: Qt.AlignRight
                    Button {
                        text: root.selecting ? "Готово" : "Выбрать"
                        onClicked: {
                            root.resetSelection()
                            root.showHidden = false
                            root.selecting = !root.selecting
                            search.clear()
                        }
                    }
                    Button {
                        visible: !root.selecting
                        text: "Настройки"
                        onClicked: root.showOptions()
                    }
                }
                TextField {
                    id: search
                    Layout.fillWidth: true
                    placeholderText: "Поиск приложений"
                    leftPadding: 42
                    rightPadding: 18
                    implicitHeight: 46
                    background: Rectangle {
                        radius: 23
                        color: Qt.tint(root.theme.colors.card,Qt.alpha(root.theme.colors.accent,0.08))
                        border.color: search.activeFocus ? root.theme.colors.accent : "transparent"
                        Behavior on border.color { ColorAnimation { duration: 150 } }
                        Text { x: 15; anchors.verticalCenter: parent.verticalCenter; font: root.theme.bar.iconFont; color: root.theme.colors.text; text: "\ue721" }
                    }
                    Keys.onReturnPressed: event => root.acceptSearch(event)
                    Keys.onEnterPressed: event => root.acceptSearch(event)
                    onTextChanged: apps.positionViewAtBeginning()
                }
                RowLayout {
                    visible: root.selecting && !root.pendingIds.length
                    enabled: !worker.running
                    Button {
                        Layout.fillWidth: true
                        text: root.showHidden ? "Вернуть (" + root.selectedIds.length + ")" : "Скрыть (" + root.selectedIds.length + ")"
                        enabled: root.selectedIds.length > 0
                        onClicked: root.requestRemoval(false)
                    }
                    Button {
                        Layout.fillWidth: true
                        text: root.showHidden ? "Вернуть все" : "Скрыть все"
                        enabled: root.listed.length > 0 && !search.text
                        onClicked: root.requestRemoval(true)
                    }
                    Button {
                        text: root.showHidden ? "Видимые" : "Скрытые"
                        onClicked: {
                            root.resetSelection()
                            root.showHidden = !root.showHidden
                            search.clear()
                        }
                    }
                }
                ColumnLayout {
                    visible: root.pendingIds.length > 0
                    Layout.fillWidth: true
                    Label {
                        Layout.fillWidth: true
                        wrapMode: Text.Wrap
                        text: (root.showHidden ? "Вернуть: " : "Скрыть: ") + root.pendingIds.length
                            + (root.pendingIds.length === 1 ? " shortcut?" : " shortcuts?")
                            + (root.showHidden ? "" : " The files will stay where they are.")
                    }
                    RowLayout {
                        Button { text: "Отмена"; onClicked: root.pendingIds = [] }
                        Button { text: root.showHidden ? "Вернуть" : "Скрыть"; onClicked: root.applySelection() }
                    }
                }
                ListView {
                    id: apps
                    enabled: !root.pendingIds.length
                    Layout.preferredHeight: 0
                    Layout.minimumHeight: 0
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    clip: true
                    readonly property int cellWidth: Math.min(root.tileWidth, Math.floor((width - 10) / root.columns))
                    boundsBehavior: Flickable.StopAtBounds
                    model: root.lines
                    ScrollBar.vertical: ScrollBar {}
                    delegate: Item {
                        id: line
                        required property var modelData
                        width: apps.width
                        height: modelData.items ? root.tileHeight : 32
                        RowLayout {
                            visible: !line.modelData.items
                            anchors.fill: parent
                            anchors.rightMargin: 12
                            spacing: 8
                            Label {
                                text: line.modelData.title || ""
                                textFormat: Text.PlainText
                                font.weight: Font.DemiBold
                                color: root.theme.colors.accent
                                elide: Text.ElideRight
                                Layout.maximumWidth: line.width - 70
                            }
                            Label { text: String(line.modelData.count || ""); color: root.theme.colors.textSecondary }
                            Rectangle { Layout.fillWidth: true; height: 1; color: root.theme.popup.border }
                        }
                        Row {
                            x: Math.max(0, (apps.width - 10 - apps.cellWidth * root.columns) / 2) + 2
                            spacing: 4
                            Repeater {
                                model: line.modelData.items || []
                                delegate: Button {
                                    id: app
                                    required property var modelData
                                    width: apps.cellWidth - 4
                                    height: root.tileHeight - 4
                                    readonly property bool picked: root.selectedIds.includes(root.key(modelData))
                                    padding: 2
                                    hoverEnabled: true
                                    Accessible.name: modelData.driveLabel ? modelData.driveLabel + " " + modelData.name : modelData.name
                                    ToolTip.visible: hovered
                                    ToolTip.delay: 450
                                    ToolTip.text: app.Accessible.name
                                    contentItem: Column {
                                        spacing: 2
                                        Item {
                                            width: parent.width
                                            height: root.iconSize
                                            Rectangle {
                                                anchors.centerIn: parent
                                                width: Math.min(parent.width, root.iconSize)
                                                height: width
                                                radius: width/2
                                                color: Qt.alpha(root.theme.colors.accent,app.picked ? 0.26 : 0.09)
                                                Behavior on color { ColorAnimation { duration: 135 } }
                                            }
                                            Image {
                                                id: icon
                                                scale: app.down ? 0.89 : app.hovered ? 1.06 : 1
                                                Behavior on scale { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
                                                anchors.centerIn: parent
                                                width: Math.min(root.iconSize, parent.width) * 0.89
                                                height: width
                                                source: app.modelData.icon || ""
                                                fillMode: Image.PreserveAspectFit
                                                asynchronous: true
                                                mipmap: true
                                            }
                                            Text {
                                                anchors.centerIn: parent
                                                visible: icon.status === Image.Error || icon.status === Image.Null
                                                text: app.modelData.name.charAt(0).toUpperCase()
                                                color: root.theme.colors.text
                                                font.pixelSize: 24
                                            }
                                        }
                                        Text {
                                            visible: prefs.names
                                            width: parent.width
                                            text: app.modelData.name
                                            textFormat: Text.PlainText
                                            color: root.theme.colors.text
                                            font.family: root.theme.popup.font.family
                                            font.pixelSize: 12
                                            horizontalAlignment: Text.AlignHCenter
                                            wrapMode: Text.WrapAtWordBoundaryOrAnywhere
                                            maximumLineCount: 2
                                            elide: Text.ElideRight
                                        }
                                    }
                                    background: Rectangle {
                                        radius: 18
                                        Behavior on color { ColorAnimation { duration: 140 } }
                                        border.width: app.picked ? 2 : 0
                                        border.color: root.theme.colors.accent
                                        color: app.down ? root.theme.colors.card : app.hovered || app.activeFocus ? root.theme.colors.hover : "transparent"
                                    }
                                    onClicked: root.activate(modelData)
                                }
                            }
                        }
                    }
                    Label {
                        anchors.centerIn: parent
                        visible: !apps.count
                        text: worker.running ? "Загрузка…" : search.text ? "Ничего не найдено" : root.showHidden ? "Скрытых ярлыков нет" : root.hiddenIds.length ? "Нажми «Выбрать», чтобы вернуть скрытые ярлыки." : "Добавь ярлык (.lnk), чтобы начать."
                    }
                }
                Label { visible: text.length > 0; text: root.status; Layout.fillWidth: true; wrapMode: Text.Wrap }
                RowLayout {
                    visible: !root.selecting
                    enabled: !worker.running
                    Button { Layout.fillWidth: true; text: "Добавить"; Accessible.name: "Добавить ярлык"; onClicked: root.execute("Add") }
                    Button { Layout.fillWidth: true; text: "Импорт"; onClicked: root.execute("Import") }
                    Button { Layout.fillWidth: true; text: "Экспорт"; onClicked: root.execute("Export") }
                }
            }
        }
    }
    Shared.AnimatedPopup {
        useBackdrop: false
        centered: root.centered
        id: options
        title: "Настройки приложений"
        pinned: root.dialogInProgress
        anchor: root
        theme: root.theme
        font: root.theme.popup.font
        width: Math.min(root.Screen.width - 24, 470)
        height: Math.min(root.maxHeight, 596)
        onVisibleChanged: if (!visible) root.recording = false
        surfaceItem: settingsSurface
        Rectangle {
            id: settingsSurface
            anchors.fill: parent
            radius: root.theme.popup.radius
            color: root.theme.popup.background
            border.color: root.theme.popup.border
            ColumnLayout {
                anchors.fill: parent
                anchors.margins: 16
                spacing: 8
                RowLayout {
                    Label { text: "Настройки приложений"; font.bold: true; font.pixelSize: 17; Layout.fillWidth: true }
                    Button { text: "Открыть папку"; onClicked: { options.close(); root.execute("Manage") } }
                    Button { text: "Готово"; onClicked: root.showLibrary() }
                }
                RowLayout {
                    Layout.fillWidth: true
                    Label { text: root.recording ? "Нажми 2 или 3 клавиши" : "Открывать по центру"; Layout.fillWidth: true }
                    Button {
                        text: root.recording ? (root.heldKeys || "Ожидание…") : prefs.hotkey ? prefs.hotkey.toUpperCase().split("+").join(" + ") : "Назначить сочетание"
                        onClicked: { root.recording = !root.recording; forceActiveFocus() }
                        onActiveFocusChanged: if (!activeFocus) root.recording = false
                        Keys.onShortcutOverride: event => { if (root.recording) event.accepted = true }
                        Keys.onPressed: event => { if (root.recording) root.recordKey(event) }
                        Keys.onReleased: event => {
                            if (!root.recording) return
                            root.releaseKey(event)
                        }
                    }
                    Button {
                        text: "Сбросить"
                        enabled: !!prefs.hotkey
                        onClicked: { root.recording = false; prefs.hotkey = ""; prefs.sync() }
                    }
                }
                RowLayout {
                    Layout.fillWidth: true
                    Switch {
                        text: "Авто"
                        Layout.fillWidth: true
                        checked: prefs.autoFit
                        onToggled: { prefs.autoFit = checked; prefs.sync() }
                    }
                    Switch {
                        text: "Компактно"
                        Layout.fillWidth: true
                        checked: prefs.compact
                        onToggled: { prefs.compact = checked; prefs.sync() }
                    }
                    Switch {
                        text: "Названия"
                        checked: prefs.names
                        onToggled: { prefs.names = checked; prefs.sync() }
                    }
                }
                Label {
                    text: prefs.autoFit ? "Сетка подстраивается под экран. Выбор сетки отключает авторежим." : "Столбцы × строки"
                    color: root.theme.colors.textSecondary
                    wrapMode: Text.Wrap
                    Layout.fillWidth: true
                }
                GridLayout {
                    columns: 2
                    Layout.fillWidth: true
                    Label { text: "Сортировка локальных ярлыков"; Layout.fillWidth: true }
                    ComboBox {
                        model: root.sortModes
                        textRole: "label"
                        valueRole: "key"
                        currentIndex: Math.max(0, root.sortModes.findIndex(mode => mode.key === prefs.localSort))
                        Accessible.name: "Сортировка локальных ярлыков"
                        onActivated: {
                            prefs.localSort = currentValue
                            prefs.sync()
                            apps.positionViewAtBeginning()
                        }
                    }
                    Label { text: "Сортировка ярлыков с дисков"; Layout.fillWidth: true }
                    ComboBox {
                        model: root.sortModes
                        textRole: "label"
                        valueRole: "key"
                        currentIndex: Math.max(0, root.sortModes.findIndex(mode => mode.key === prefs.diskSort))
                        Accessible.name: "Сортировка ярлыков с дисков"
                        onActivated: {
                            prefs.diskSort = currentValue
                            prefs.sync()
                            apps.positionViewAtBeginning()
                        }
                    }
                }
                GridView {
                    id: previews
                    Layout.fillHeight: true
                    Layout.fillWidth: true
                    clip: true
                    cellWidth: Math.floor((width - 8) / 4)
                    cellHeight: 78
                    model: root.layouts
                    boundsBehavior: Flickable.StopAtBounds
                    ScrollBar.vertical: ScrollBar {}
                    delegate: Button {
                        id: preset
                        required property var modelData
                        readonly property int cols: modelData[0]
                        readonly property int rows: modelData[1]
                        readonly property bool selected: !prefs.autoFit && prefs.grid === cols && prefs.gridRows === rows
                        width: previews.cellWidth - 5
                        height: previews.cellHeight - 5
                        Accessible.name: cols + " столб., " + rows + " стр."
                        onClicked: {
                            prefs.grid = cols
                            prefs.gridRows = rows
                            prefs.autoFit = false
                            prefs.sync()
                            apps.positionViewAtBeginning()
                        }
                        background: Rectangle {
                            radius: 8
                            border.color: preset.selected ? root.theme.colors.accent : root.theme.popup.border
                            color: preset.hovered || preset.down ? root.theme.colors.hover : root.theme.colors.card
                        }
                        contentItem: Column {
                            spacing: 3
                            Item {
                                width: parent.width
                                height: 40
                                Grid {
                                    id: miniature
                                    anchors.centerIn: parent
                                    columns: preset.cols
                                    spacing: 1
                                    readonly property int unit: Math.max(2, Math.min(10, Math.floor(40 / preset.rows), Math.floor(parent.width / columns)))
                                    Repeater {
                                        model: preset.cols * preset.rows
                                        delegate: Rectangle {
                                            width: miniature.unit - 1
                                            height: width
                                            radius: width > 4 ? 1 : 0
                                            color: preset.selected ? root.theme.colors.accent : root.theme.colors.textSecondary
                                        }
                                    }
                                }
                            }
                            Label {
                                width: parent.width
                                horizontalAlignment: Text.AlignHCenter
                                text: preset.cols + "×" + preset.rows
                                font.bold: preset.selected
                            }
                        }
                    }
                }
            }
        }
    }
}
