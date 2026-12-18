pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import QtCore as Core
import Yasb
import Yasb.Bar
import Yasb.Common
import Yasb.Themes
import "../ruvez.shared" as Shared
import "NavigationGeometry.js" as Geometry

Item {
    id: root
    required property BarBase bar
    readonly property Theme theme: bar.theme
    readonly property string helper: decodeURIComponent(String(Qt.resolvedUrl("NavigationBridge.exe")).substring(8))

    property var snapshot: null
    property string supportStatus: prefs.enabled ? "checking" : "off"
    property string actionStatus: ""
    property string switchToken: ""
    property bool suspended: false
    property int transientFailures: 0
    readonly property var targetScreen: Geometry.findScreen(Qt.application.screens, snapshot)
    readonly property string dockEdge: ["bottom","top","left","right"].includes(prefs.edge) ? prefs.edge : "right"
    readonly property bool dockVertical: dockEdge === "left" || dockEdge === "right"
    readonly property int safeLength: Math.max(32, Math.min(260, prefs.stripLength))
    readonly property int safeThickness: Math.max(2, Math.min(16, prefs.thickness))
    readonly property int stripCross: Math.max(18, safeThickness + 8)
    readonly property var swipeDistance: Geometry.swipeDistance(snapshot, targetScreen, dockEdge)
    readonly property var stripPosition: Geometry.inputArea(snapshot,targetScreen, dockEdge, dockVertical ? stripCross : safeLength + 22, dockVertical ? safeLength + 22 : stripCross, Math.max(0, Math.min(80, prefs.edgeOffset)), prefs.swipeMargin)
    readonly property var leftBack: prefs.sideBack ? Geometry.backSegments(snapshot,targetScreen,1,stripPosition) : []
    readonly property var rightBack: prefs.sideBack ? Geometry.backSegments(snapshot,targetScreen,-1,stripPosition) : []
    readonly property bool canShow: prefs.enabled && !suspended && !settings.visible && stripPosition !== null

    implicitWidth: 0
    implicitHeight: 0
    Accessible.ignored: true
    Binding { target: Shared.PopupCoordinator; property: "launcherReachable"; value: root.canShow }
    Binding { target: Shared.PopupCoordinator; property: "navigationStripEnabled"; value: prefs.enabled }
    Binding { target: Shared.PopupCoordinator; property: "navigationStripBar"; value: root.bar }

    DataFolder { id: folder }
    Core.Settings {
        id: prefs
        location: Qt.url("file:///" + folder.file("Navigation.ini").replace(/\\/g,"/"))
        property bool enabled: true
        property bool sideBack: false
        property string edge: "right"
        property string tint: ""
        property int alpha: 100
        property int stripLength: 96
        property int thickness: 5
        property int edgeOffset: 5
        property int swipeMargin: 0
        property int overviewDelay: 150
        property int launcherDwell: 750
        property int rotationSensitivity: 1
        property string lastLauncherAction: ""
        onEnabledChanged: {
            root.snapshot = null
            root.supportStatus = enabled ? "checking" : "off"
            root.actionStatus = ""
            root.switchToken = ""
            root.suspended = false
            root.transientFailures = 0
            retryState.stop()
        }
    }

    function showSettings(context) {
        Shared.PopupCoordinator.request("navigation.settings", settings, {
            open: target => {
                if (!target.prepareLauncher(context))
                    target.place(root, bar.edge, theme.popup.gap, "center")
                target.open()
            }
        })
    }

    WindowTools {
        id: windowTools
        anchor: root
        theme: root.theme
        helper: decodeURIComponent(String(Qt.resolvedUrl("KillerWindows.exe")).substring(8))
    }

    property var launcherScreen: null
    property bool openingPowerPage: false
    property var launcherMotionOverride: undefined
    RuveIntegration {
        id: ruveIntegration
        anchor: root
        theme: root.theme
    }

    WidgetUpdates {
        id: widgetUpdates
        anchor: root
        theme: root.theme
    }

    function showLauncher(screenOverride) {
        showLauncherPage("launcher", {screen: screenOverride})
    }

    function showLauncherPage(page, context) {
        if (page !== "launcher" && (!Shared.PhonePowerPolicy.effective || !powerHost.available ||
                !["main","restart","shutdown","timer"].includes(page))) return false
        if (launcher.visible && !launcher.exiting) {
            if (powerHost.page !== page) {
                openingPowerPage = page !== "launcher"
                launcher.swapContent(() => {
                    powerHost.page = Shared.PhonePowerPolicy.effective ? page : "launcher"
                    root.openingPowerPage = false
                })
            }
            return true
        }
        launcherScreen = context?.screen ?? targetScreen ?? bar.Window.window?.screen ?? Qt.application.screens[0]
        if (!launcherScreen) return false
        launcherMotionOverride = context?.motion
        powerHost.page = page
        const coordinator = Shared.PopupCoordinator
        const result = coordinator.request("navigation.radial", launcherPopup, {
            blocked: context?.fromCenter === true && coordinator.owner === "control-center.main" ? "defer" : "refuse"
        })
        return result === "queued" || result === "already-open"
    }

    Connections {
        target: Shared.PopupCoordinator
        function onLauncherRequested(route, sourceBar, context) {
            if (sourceBar !== root.bar) return
            if (route === "navigation.settings") root.showSettings(context)
            else if (route === "navigation.launcher") root.showLauncherPage("launcher", context)
            else if (route === "navigation.showStrip" && !prefs.enabled) {
                prefs.enabled = true
                prefs.sync()
            }
            else if (route === "navigation.powerBack") root.showLauncherPage(context?.page ?? "main", context)
        }
    }

    Connections {
        target: Shared.PhonePowerPolicy
        function onEffectiveChanged() {
            if (!Shared.PhonePowerPolicy.effective && (powerHost.page !== "launcher" || root.openingPowerPage)) {
                root.openingPowerPage = false
                if (launcher.visible) launcher.dismiss()
                else powerHost.page = "launcher"
            }
        }
    }

    QtObject {
        id: launcherPopup
        readonly property bool visible: launcher.visible
        readonly property bool closing: launcher.exiting
        function open() { launcher.open() }
        function close() { launcher.dismiss() }
    }

    PowerRadialHost {
        id: powerHost
        sourceBar: root.bar
        onRequestPage: page => root.showLauncherPage(page)
    }

    RadialMenu {
        id: launcher
        targetScreen: root.launcherScreen
        theme: root.theme
        motion: root.launcherMotionOverride ?? (root.snapshot?.reducedMotion === false)
        rotationSensitivity: prefs.rotationSensitivity
        onVisibleChanged: if (!visible) root.openingPowerPage = false
        readonly property bool launcherPage: powerHost.page === "launcher"
        preferredAction: launcherPage ? prefs.lastLauncherAction : powerHost.preferredAction
        title: launcherPage ? qsTr("Круговое меню") : powerHost.info?.title ?? ""
        returnOnEscape: !launcherPage
        inputGuardMs: launcherPage ? 0 : 320
        onReturnRequested: powerHost.back()
        entries: {
            if (!launcherPage) return powerHost.entries
            const shared = Shared.PopupCoordinator
            const order = ["ruvez.usb","ruvez.clipboard","ruvez.notes","ruvez.msu2","ruvez.shortcuts","palette","ruvez.drives","navigation.settings","power.main","navigation.windowtools","navigation.ruve","navigation.updates"]
            return order.map(id => {
                if (id === "palette") return {id, label:"Поиск", glyph:"\ue721", enabled:true}
                if (id === "navigation.settings") return {id, label:"Настройки полоски", glyph:"\ue713", enabled:true}
                if (id === "power.main") return {id,label:"Питание",glyph:"\ue7e8",enabled:powerHost.available && Shared.PhonePowerPolicy.effective}
                if (id === "navigation.windowtools") return {id,label:"Киллер приложений",glyph:"\ue9f9",enabled:true}
                if (id === "navigation.ruve") return {id, label:"Ruve Media", glyph:"\ue8ea", enabled:true}
                if (id === "navigation.updates") return {id,label:"Обновления виджетов",glyph:"\ue895",enabled:true}
                const entry = shared.launcherEntries.find(item => item.id === id)
                return entry ?? {id, label:id, glyph:"", enabled:false}
            })
        }
        onChosen: route => {
            const context = {screen: targetScreen, motion: motion}
            if (!launcherPage) {
                if (!powerHost.choose(route, context)) launcher.dismiss()
                return
            }
            if (prefs.lastLauncherAction !== route) {
                prefs.lastLauncherAction = route
                prefs.sync()
            }
            if (route === "power.main") {
                if (!root.showLauncherPage("main", context)) launcher.dismiss()
                return
            }
            if (route === "navigation.windowtools" || route === "navigation.ruve" || route === "navigation.updates") {
                const targetPopup = route === "navigation.updates" ? widgetUpdates : route === "navigation.ruve" ? ruveIntegration : windowTools
                const result = Shared.PopupCoordinator.request(route, targetPopup, {
                    open: target => {
                        if (target.prepareLauncher(context)) target.open()
                    }
                })
                if (result !== "queued" && result !== "already-open") launcher.dismiss()
                return
            }
            const shared = Shared.PopupCoordinator
            const before = shared.requestGeneration
            shared.launcherRequested(route, root.bar, context)
            if (before === shared.requestGeneration) launcher.dismiss()
        }
    }

    function retry() {
        if (!prefs.enabled || !suspended) return
        supportStatus = "checking"
        suspended = false
    }

    function transientFailure() {
        unavailable()
        transientFailures = Math.min(4, transientFailures + 1)
        retryState.restart()
    }
    function unavailable() {
        snapshot = null
        supportStatus = "unavailable"
        suspended = true
        expires.stop()
    }

    function acceptState(data: var) {
        if (!prefs.enabled) return
        if (!data || data.status !== "ok" || typeof data.fullscreen !== "boolean" ||
                typeof data.reducedMotion !== "boolean" || typeof data.taskbarAutoHide !== "boolean" ||
                !Geometry.rect(data.monitor) || !Geometry.rect(data.workArea) ||
                !Geometry.findScreen(Qt.application.screens,data)) {
            transientFailure()
            return
        }
        snapshot = data
        if (!data.fullscreen && !stripPosition) {
            transientFailure()
            return
        }
        transientFailures = 0
        supportStatus = data.fullscreen ? "fullscreen" : "ready"
        expires.restart()
    }

    function submit(action: string, backToken: var) {
        if (action === "launcher") {
            if (canShow) showLauncher()
            return
        }
        if (!canShow || runner.running ||
                !["desktop","tasks","previous","next","back"].includes(action) ||
                (action === "back" && (!prefs.sideBack || snapshot?.backSupported !== true || !backToken || backToken !== snapshot?.backToken))) return
        actionStatus = ""
        if (action === "previous" || action === "next")
            runner.command = switchToken ? [helper, action, switchToken] : [helper, action]
        else {
            switchToken = ""
            runner.command = action === "back" ? [helper, action, backToken] : [helper, action]
        }
        runner.run()
    }

    function description(): string {
        if (supportStatus === "off") return "Полоска выключена."
        if (supportStatus === "checking") return "Проверяю встроенный экран и рабочую область…"
        if (supportStatus === "fullscreen") return "Скрыта в полноэкранном приложении."
        if (supportStatus === "unavailable") return "Нет безопасной рабочей области встроенного экрана. Полоска скрыта."
        return "На встроенном экране, выше панели задач."
    }

    Timer {
        id: retryState
        interval: Math.min(8000, 1500 * Math.pow(2, root.transientFailures - 1))
        onTriggered: root.retry()
    }
    Timer {
        id: expires
        interval: 3200
        repeat: false
        onTriggered: if (prefs.enabled && !root.suspended) {
            root.snapshot = null
            root.supportStatus = "checking"
        }
    }

    Process {
        id: state
        command: [root.helper,"state"]
        interval: 1100
        timeout: 1100
        format: "json"
        active: prefs.enabled && !root.suspended
        onFinished: code => root.acceptState(data)
        onFailed: reason => { if (prefs.enabled) root.transientFailure() }
    }

    Process {
        id: runner
        interval: 0
        active: false
        timeout: 3800
        format: "json"
        onFinished: code => {
            if (command[1] === "previous" || command[1] === "next")
                root.switchToken = prefs.enabled && typeof data?.switchToken === "string" ? data.switchToken : ""
            if (!prefs.enabled || data?.status === "ok") return
            if (data?.status === "blocked" || data?.status === "unavailable") {
                root.snapshot = null
                root.supportStatus = "checking"
                if (!state.running && !root.suspended) state.run()
            }
            root.actionStatus = "Действие сейчас недоступно."
        }
        onFailed: reason => { if (prefs.enabled) root.actionStatus = "Не удалось выполнить жест." }
    }

    Loader {
        id: stripLoader
        active: root.canShow
        sourceComponent: NavigationStrip {
            visible: true
            targetScreen: root.targetScreen
            inputWidth: root.stripPosition?.width ?? 0
            inputHeight: root.stripPosition?.height ?? 0
            visualOffset: Qt.point(root.stripPosition?.visualX ?? 0, root.stripPosition?.visualY ?? 0)
            positionDip: Qt.point(root.stripPosition?.x ?? 0,root.stripPosition?.y ?? 0)
            reducedMotion: root.snapshot?.reducedMotion !== false
            dockEdge: root.dockEdge
            inwardTravel: root.swipeDistance.inward
            alongTravel: root.swipeDistance.along
            overviewDwell: Math.max(50, Math.min(400, prefs.overviewDelay))
            launcherDwell: Math.max(300, Math.min(1600, prefs.launcherDwell))
            stripLength: root.safeLength
            stripThickness: root.safeThickness
            stripOpacity: Math.max(0.15, Math.min(1, prefs.alpha / 100))
            foreground: /^#[0-9a-fA-F]{6}$/.test(prefs.tint) ? prefs.tint : root.theme.colors.text
            borderColor: root.theme.colors.background
            onRequested: action => root.submit(action)
        }
    }

    Repeater {
        model: [0,1,2,3]
        delegate: Loader {
            id: edge
            required property int modelData
            readonly property bool leftSide: modelData < 2
            readonly property var pos: (leftSide ? root.leftBack : root.rightBack)[modelData % 2] ?? null
            active: root.canShow && pos !== null
            sourceComponent: NavigationEdge {
                visible: true
                targetScreen: root.targetScreen
                geometry: edge.pos
                direction: edge.leftSide ? 1 : -1
                edgeDistance: Math.max(26, Math.round(0.75 * Geometry.swipeDistance(root.snapshot,root.targetScreen,"right").inward))
                backToken: root.snapshot?.backToken ?? ""
                reducedMotion: root.snapshot?.reducedMotion !== false
                foreground: root.theme.colors.textSecondary
                onRequested: (action, token) => root.submit(action, token)
            }
        }
    }

    Shared.AnimatedPopup {
        id: settings
        anchor: root
        theme: root.theme
        font: root.theme.popup.font
        title: "Навигационная полоска"
        surfaceItem: box
        width: Math.min(352,root.Screen.width - 24)
        height: Math.min(root.Screen.height - 24, info.implicitHeight + 30)

        Rectangle {
            id: box
            anchors.fill: parent
            color: root.theme.popup.background
            radius: root.theme.popup.radius
            border.color: root.theme.popup.border
            ScrollView {
                id: settingsScroll
                anchors.fill: parent
                anchors.margins: 15
                contentWidth: availableWidth
                contentHeight: info.implicitHeight
                ScrollBar.horizontal.policy: ScrollBar.AlwaysOff
                ColumnLayout {
                id: info
                width: settingsScroll.availableWidth
                spacing: 7

                Label {
                    text: "Навигационная полоска"
                    color: root.theme.colors.text
                    font.bold: true
                    font.pixelSize: 17
                    Layout.fillWidth: true
                    wrapMode: Text.Wrap
                }
                Switch {
                    text: "Показывать полоску"
                    checked: prefs.enabled
                    onToggled: {
                        prefs.enabled = checked
                        prefs.sync()
                    }
                    Accessible.name: text
                }
                Switch {
                    text: "Жест «Назад» на обоих краях"
                    checked: prefs.sideBack
                    enabled: prefs.enabled
                    onToggled: {
                        prefs.sideBack = checked
                        prefs.sync()
                    }
                    Accessible.name: text
                }
                Label {
                    Layout.fillWidth: true
                    text: "Если включить, две короткие зоны на каждом краю принимают касания и щелчки в Проводнике и поддерживаемых браузерах."
                    color: root.theme.colors.textSecondary
                    wrapMode: Text.Wrap
                }
                RowLayout {
                    Layout.fillWidth: true
                    Label {
                        text: "Удержание для открытия меню, мс"
                        Layout.fillWidth: true
                        wrapMode: Text.Wrap
                    }
                    SpinBox {
                        from: 300
                        to: 1600
                        stepSize: 50
                        value: Math.max(from, Math.min(to, prefs.launcherDwell))
                        editable: true
                        Accessible.name: "Удержание для открытия меню, миллисекунды"
                        onValueModified: { prefs.launcherDwell = value; prefs.sync() }
                    }
                }
                RowLayout {
                    Layout.fillWidth: true
                    Label {
                        text: "Чувствительность кругового жеста"
                        Layout.fillWidth: true
                        wrapMode: Text.Wrap
                    }
                    ComboBox {
                        model: ["Низкая", "Средняя", "Высокая"]
                        currentIndex: Math.max(0, Math.min(2, prefs.rotationSensitivity))
                        Accessible.name: "Чувствительность кругового жеста"
                        onActivated: index => { prefs.rotationSensitivity = index; prefs.sync() }
                    }
                }
                Label {
                    text: root.description()
                    Layout.fillWidth: true
                    color: root.theme.colors.textSecondary
                    wrapMode: Text.Wrap
                }
                RowLayout {
                    Label { text: "Край экрана"; color: root.theme.colors.text }
                    ComboBox {
                        Layout.fillWidth: true
                        model: ["Снизу", "Сверху", "Слева", "Справа"]
                        currentIndex: ["bottom","top","left","right"].indexOf(root.dockEdge)
                        onActivated: index => { prefs.edge = ["bottom","top","left","right"][index]; prefs.sync() }
                    }
                    TextField {
                        Layout.preferredWidth: 91
                        placeholderText: "#RRGGBB"
                        Accessible.name: "Цвет полоски; пустое поле использует цвет темы"
                        text: prefs.tint
                        onEditingFinished: {
                            if (!text || /^#[0-9a-fA-F]{6}$/.test(text)) { prefs.tint = text; prefs.sync() }
                            else text = prefs.tint
                        }
                    }
                }
                Repeater {
                    model: [
                        {label:"Непрозрачность, %", key:"alpha", lo:15, hi:100},
                        {label:"Длина, px", key:"stripLength", lo:32, hi:260},
                        {label:"Толщина, px", key:"thickness", lo:2, hi:16},
                        {label:"Отступ, px", key:"edgeOffset", lo:0, hi:80},
                        {label:"Зона свайпа, px (мышь и касание)", key:"swipeMargin", lo:0, hi:24},
                        {label:"Удержание для обзора, мс", key:"overviewDelay", lo:50, hi:400}
                    ]
                    delegate: RowLayout {
                        required property var modelData
                        Label { text: parent.modelData.label; color: root.theme.colors.text; Layout.fillWidth: true }
                        SpinBox {
                            from: parent.modelData.lo
                            to: parent.modelData.hi
                            value: prefs[parent.modelData.key]
                            Accessible.name: parent.modelData.label
                            onValueModified: { prefs[parent.modelData.key] = value; prefs.sync() }
                        }
                    }
                }
                Label {
                    Layout.fillWidth: true
                    text: "Зона 0: без расширения. При расширении зона перехватывает и касания, и щелчки мыши внутри неё."
                    color: root.theme.colors.textSecondary
                    wrapMode: Text.Wrap
                }
                Button {
                    visible: prefs.enabled && root.suspended
                    text: "Проверить снова"
                    onClicked: root.retry()
                }
                Label {
                    Layout.fillWidth: true
                    visible: root.actionStatus.length > 0
                    text: root.actionStatus
                    color: root.theme.colors.textSecondary
                    wrapMode: Text.Wrap
                }
                Label {
                    Layout.fillWidth: true
                    text: "Смахни к центру и отпусти: рабочий стол.\nСмахни к центру, задержи палец и отпусти: представление задач."
                        + (root.dockVertical ? "\nВверх / вниз вдоль полоски: предыдущее / следующее окно."
                                             : "\nВлево / вправо вдоль полоски: предыдущее / следующее окно.")
                        + "\nУдерживай на месте: быстрые виджеты."
                    color: root.theme.colors.text
                    wrapMode: Text.Wrap
                }
                Label {
                    Layout.fillWidth: true
                    text: "Обычное касание ничего не запускает."
                    color: root.theme.colors.textSecondary
                    wrapMode: Text.Wrap
                }
                }
            }
        }
    }
}
