pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Effects
import QtQuick.Templates as T
import Yasb
import Yasb.Bar
import Yasb.Themes
import "../ruvez.shared" as Shared

Item {
    id: powerMenu
    component PopupIcons: QtObject {
        property string user
        property string aod
        property string lock
        property string signout
        property string sleep
        property string hibernate
        property string restart
        property string shutdown
        property string forceRestart
        property string forceShutdown
    }

    component Settings: QtObject {
        required property Theme theme

        property string icon: "\ue7e8"
        property int iconSize: theme.bar.iconFont.pixelSize

        property var buttons: [
            { action: "aod", label: "Активный экран" },
            { action: "lock", label: qsTr("Заблокировать") },
            { action: "signout", label: qsTr("Выйти из системы") },
            { action: "sleep", label: qsTr("Сон") },
            { action: "restart", label: qsTr("Перезагрузка") },
            { action: "shutdown", label: qsTr("Выключить") }
        ]

        property bool showUser: true
        property int avatarSize: 96
        property bool showUptime: true

        property real dim: 0.4

        property int animationDuration: 200

        property color textColor: theme.colors.text

        property color menuColor: theme.colors.text

        property font iconFont
        iconFont.family: theme.bar.iconFont.family
        iconFont.weight: theme.bar.iconFont.weight
        iconFont.variableAxes: theme.bar.iconFont.variableAxes

        property font userNameFont
        userNameFont.family: theme.popup.font.family
        userNameFont.pixelSize: 32
        userNameFont.weight: 600
        property font emailFont
        emailFont.family: theme.popup.font.family
        emailFont.pixelSize: 13
        emailFont.weight: 600
        property font accountTypeFont
        accountTypeFont.family: theme.popup.font.family
        accountTypeFont.pixelSize: 11
        accountTypeFont.weight: 600
        property int buttonIconSize: 24
        property font buttonFont
        buttonFont.family: theme.popup.font.family
        buttonFont.pixelSize: 13
        buttonFont.weight: 600
        property font uptimeFont
        uptimeFont.family: theme.popup.font.family
        uptimeFont.pixelSize: 12
        readonly property PopupIcons popupIcons: PopupIcons {

            user: "\ue77b"
            aod: "\ue823"
            lock: "\ue72e"
            signout: "\uf3b1"
            sleep: "\ue708"
            restart: "\ue777"
            shutdown: "\ue7e8"
        }
        property font popupIconFont
        popupIconFont.family: theme.popup.iconFont.family
        popupIconFont.weight: theme.popup.iconFont.weight
        popupIconFont.variableAxes: theme.popup.iconFont.variableAxes
    }

    required property BarBase bar
    readonly property Theme theme: bar.theme
    readonly property Settings settings: Settings {
        theme: powerMenu.theme
    }

    readonly property bool dark: theme.dark

    property Window opened: null
    Binding { target: Shared.PopupCoordinator; property: "powerProvider"; value: powerMenu }
    readonly property var radialPrimary: settings.buttons.filter(item =>
        ["aod","lock","signout","sleep","hibernate","restart","shutdown"].includes(item.action))
        .map(item => ({id:item.action, label:item.label, glyph:powerMenu.buttonIcon(item.action)
            || (item.action === "hibernate" ? "\ue823" : "\ue7e8"), enabled: !powerMenu.bootPending}))
    readonly property var radialRestart: [
        {id:"restart-normal", label:"Обычная перезагрузка", glyph:"\ue777", enabled: !bootPending},
        {id:"restart-recovery", label:"Среда восстановления", glyph:"\ue72c", enabled: !bootPending},
        {id:"restart-safe", label:"Вход в безопасный режим", glyph:"\ue72e", enabled: !bootPending},
        ...(firmwareMode === "uefi" ? [{id:"restart-uefi",label:"Настройки UEFI",glyph:"\ue713",enabled:!bootPending}] : [])
    ]
    readonly property var radialShutdown: [
        {id:"shutdown-normal",label:"Полное выключение",glyph:"\ue7e8",enabled:!bootPending},
        {id:"shutdown-forced",label:"Принудительное выключение",glyph:"\ue814",enabled:!bootPending},
        {id:"shutdown-timer",label:"Таймер выключения",glyph:"\ue823",enabled:!timerArmed && !bootPending},
        ...(timerArmed ? [{id:"timer-cancel",label:"Отменить таймер",glyph:"\ue711",enabled:!bootPending}] : [])
    ]
    readonly property var radialTimers: shutdownDurations.map(minute => ({
        id:"timer-" + minute, label:minute + " мин", glyph:"\ue823", enabled:!timerArmed && !bootPending
    }))
    function radialConfirmation(action) {
        if (bootPending) return null
        const mapping = {"restart-normal":0,"restart-recovery":1,"restart-safe":2,"restart-uefi":3,
            "shutdown-normal":4,"shutdown-forced":5}
        if (mapping[action] !== undefined) {
            const allowed = radialRestart.concat(radialShutdown).some(entry => entry.id === action && entry.enabled)
            return allowed ? bootOptions[mapping[action]] : null
        }
        const session = radialPrimary.find(entry => entry.id === action && entry.enabled)
        if (session && ["lock","signout","sleep","hibernate"].includes(action)) {
            const hints = {lock:"Windows заблокирует сеанс, приложения останутся открыты.",
                signout:"Windows завершит сеанс. Сохраните открытые документы.",
                sleep:"Компьютер перейдёт в спящий режим.",
                hibernate:"Windows сохранит сеанс и перейдёт в гибернацию."}
            return {command:"Session",session:action,label:session.label,confirm:"Подтвердить",hint:hints[action]}
        }
        const minutes = shutdownDurations.find(m => "timer-" + m === action)
        if (minutes && !timerArmed) return timerChoice(minutes)
        return null
    }
    function timerChoice(minutes) {
        return {command:"Timer", minutes, label:"Выключение через " + minutes + " мин",
            confirm:"Запустить таймер", hint:"По истечении времени YASB отправит обычную команду выключения Windows. Таймер работает, пока запущен YASB; его можно отменить."}
    }
    Connections {
        target: Shared.PhonePowerPolicy
        function onEffectiveChanged() {
            if (Shared.PhonePowerPolicy.effective || !powerMenu.opened?.radialPage) return
            powerMenu.opened.pending = ""
            powerMenu.opened.confirmArmed = false
            powerMenu.opened.dismiss("")
        }
    }

    function openRadialAction(action, page, context) {
        if (!Shared.PhonePowerPolicy.effective) return false
        const aod = action === "aod" && radialPrimary.some(entry => entry.id === action && entry.enabled)
        const selected = aod ? null : radialConfirmation(action)
        if (!aod && !selected) return false
        Shared.PopupCoordinator.request("power.radial.confirm", ordinaryPowerPopup, {
            open: _target => {
                if (Shared.PhonePowerPolicy.effective) powerMenu.openDirect(context, selected, page, aod)
            },
            canDismiss: _target => powerMenu.opened?.radialReturning === true
                || (!powerMenu.opened?.showingAod && powerMenu.opened?.step !== "confirm" && !powerMenu.opened?.pending)
        })
        return true
    }

    property string firmwareMode: "unknown"
    property string bootMessage: ""
    property bool bootPending: false
    property double shutdownDeadline: 0
    property double timerClock: 0
    readonly property var shutdownDurations: [1, 5, 15, 30, 60]
    readonly property bool timerArmed: shutdownDeadline > 0
    readonly property int timerRemaining: timerArmed ? Math.max(0, Math.ceil((shutdownDeadline - timerClock) / 1000)) : 0
    readonly property string timerLabel: {
        const minute = Math.floor(timerRemaining / 60)
        const second = timerRemaining % 60
        return "До выключения: " + minute + ":" + (second < 10 ? "0" : "") + second
    }
    readonly property string systemPowerShell: Environment.value("SystemRoot").replace(/\//g, "\\")
        + "\\System32\\WindowsPowerShell\\v1.0\\powershell.exe"
    readonly property string bootScript: {
        const url = String(Qt.resolvedUrl("PowerBoot.ps1"))
        return url.startsWith("file:///") ? decodeURIComponent(url.slice(8)).replace(/\//g, "\\") : ""
    }

        readonly property var bootOptions: [
        { command: "Restart", glyph: "\ue777", label: "Обычный перезапуск", confirm: "Подтвердить перезапуск",
            hint: "Windows перезапустит компьютер. Сохраните открытые документы." },
        { command: "Recovery", glyph: "\ue72c", label: "Среда восстановления", confirm: "Перейти в среду восстановления",
            hint: "Windows перезапустится и откроет дополнительные параметры загрузки." },
        { command: "Recovery", glyph: "\ue72e", label: "Безопасный режим", confirm: "Открыть параметры для безопасного режима",
            hint: "После перезапуска выберите «Поиск и устранение неисправностей» → «Дополнительные параметры» → «Параметры загрузки» → «Перезагрузить». Затем нажмите 4 или F4. YASB не включает безопасный режим автоматически." },
        { command: "Firmware", glyph: "\ue713", label: "Настройки UEFI", confirm: "Перезапустить в UEFI",
            hint: "Windows может запросить разрешение администратора. Компьютер перезапустится в настройки прошивки." },
        { command: "Shutdown", glyph: "\ue7e8", label: "Полное выключение", confirm: "Подтвердить полное выключение",
            hint: "Windows выключит компьютер без гибридного завершения работы. Сохраните открытые документы." },
        { command: "ForcedShutdown", glyph: "\ue814", label: "Принудительное выключение", confirm: "Подтвердить принудительное выключение",
            danger: true, hint: "Приложения закроются без предупреждения. Несохранённые данные могут быть потеряны." },
        { command: "Timer", glyph: "\ue823", label: "Таймер выключения" }
    ]

    function bootCommand(action: string): var {
        return [systemPowerShell, "-NoProfile", "-NonInteractive", "-ExecutionPolicy", "Bypass",
            "-File", bootScript, "-Action", action]
    }
    function bootError(result: string): string {
        switch (result) {
        case "cancelled": return "Запрос отменён."
        case "denied": return "Windows не разрешила это действие."
        case "unsupported": return "Переход в UEFI недоступен на этом компьютере."
        default: return "Не удалось подтвердить выполнение команды Windows. Действие не повторено."
        }
    }
    function finishBoot(result: string) {
        if (!bootPending)
            return
        bootPending = false
        if (result === "ok") {
            bootMessage = ""
            if (opened)
                opened.dismiss("")
        } else {
            bootMessage = bootError(result)
        }
    }
    function requestBoot(action: string) {
        if (bootPending || bootRunner.running)
            return
        if (!["Restart", "Recovery", "Firmware", "Shutdown", "ForcedShutdown"].includes(action))
            return
        if (action === "Firmware" && firmwareMode !== "uefi") {
            bootMessage = bootError("unsupported")
            return
        }
        if (!bootScript) {
            bootMessage = bootError("failed")
            return
        }
        bootPending = true
        bootMessage = action === "Firmware" ? "Ожидается ответ на запрос Windows." : "Команда передаётся Windows…"
        bootRunner.command = bootCommand(action)
        bootRunner.run()
    }
    function armShutdown(minutes: int) {
        if (!shutdownDurations.includes(minutes) || timerArmed || bootPending)
            return
        timerClock = Date.now()
        shutdownDeadline = timerClock + minutes * 60000
        bootMessage = "Выключение запланировано. Таймер работает, пока запущен YASB."
    }
    function cancelShutdown() {
        if (!timerArmed)
            return
        shutdownDeadline = 0
        bootMessage = "Таймер выключения отменён."
    }
    function tickShutdown() {
        if (!timerArmed)
            return
        timerClock = Date.now()
        if (timerClock < shutdownDeadline)
            return
        shutdownDeadline = 0
        if (bootPending || bootRunner.running) {
            bootMessage = "Таймер завершился, но Windows уже обрабатывает другой запрос. Выключение не повторялось."
            return
        }
        requestBoot("Shutdown")
    }
    Timer {
        interval: 250
        repeat: true
        running: powerMenu.timerArmed
        onTriggered: powerMenu.tickShutdown()
    }
    Process {
        id: firmwareProbe
        active: false
        timeout: 10000
        encoding: "utf-8"
        onFinished: {
            const value = String(output).trim()
            powerMenu.firmwareMode = value === "uefi" || value === "bios" ? value : "unknown"
        }
        onFailed: powerMenu.firmwareMode = "unknown"
    }
    Process {
        id: bootRunner
        active: false
        timeout: 180000
        encoding: "utf-8"
        onFinished: powerMenu.finishBoot(String(output).trim())
        onFailed: powerMenu.finishBoot("failed")
    }
    Component.onCompleted: {
        if (bootScript) {
            firmwareProbe.command = bootCommand("Probe")
            firmwareProbe.run()
        }
    }

    component PowerChoice: T.AbstractButton {
        id: choice
        property bool danger: false
        property bool quiet: false
        property string glyph: "\ue76c"
        required property int diameter
        signal navigateBack()
        activeFocusOnTab: true
        Accessible.name: text
        implicitHeight: choiceCaption.implicitHeight
        padding: 0
        background: null
        font: powerMenu.settings.buttonFont
        hoverEnabled: true
        Keys.priority: Keys.BeforeItem
        Keys.onPressed: event => {
            const key = event.key
            if (key === Qt.Key_Escape) {
                event.accepted = true
                if (!event.isAutoRepeat) choice.navigateBack()
            } else if (key === Qt.Key_Return || key === Qt.Key_Enter || key === Qt.Key_Space) {
                event.accepted = true
                if (!event.isAutoRepeat && choice.enabled) choice.clicked()
            } else if ([Qt.Key_Left, Qt.Key_Up, Qt.Key_Right, Qt.Key_Down].includes(key)) {
                event.accepted = true
                if (!event.isAutoRepeat)
                    choice.nextItemInFocusChain(key === Qt.Key_Right || key === Qt.Key_Down)?.forceActiveFocus(Qt.TabFocusReason)
            }
        }
        Keys.onReleased: event => {
            if ([Qt.Key_Return, Qt.Key_Enter, Qt.Key_Space, Qt.Key_Escape].includes(event.key))
                event.accepted = true
        }
        contentItem: Shared.RoundAction {
            themePalette: powerMenu.theme.colors
            id: choiceCaption
            diameter: choice.diameter
            glyph: choice.glyph
            glyphFont: powerMenu.settings.popupIconFont
            label: choice.text
            labelFont: choice.font
            foreground: choice.danger ? powerMenu.theme.colors.critical : powerMenu.settings.menuColor
            highlight: choice.danger ? powerMenu.theme.colors.critical : powerMenu.theme.colors.accent
            highlighted: choice.activeFocus
            down: choice.pressed
            hovered: choice.hovered
            available: choice.enabled
        }
    }


    implicitWidth: settings.iconSize
    implicitHeight: settings.iconSize
    Accessible.role: Accessible.Button
    Accessible.name: qsTr("Питание")
    Accessible.description: timerArmed ? timerLabel + ". Работает, пока запущен YASB." : ""
    Accessible.onPressAction: open()

    QtObject {
        id: ordinaryPowerPopup
        readonly property bool visible: powerMenu.opened?.visible === true
        readonly property bool closing: powerMenu.opened?.closingForCoordinator === true
        function open() { powerMenu.openDirect() }
        function close() { powerMenu.opened?.dismiss("") }
    }

    function open() {
        Shared.PopupCoordinator.request("power.main", ordinaryPowerPopup, {
            canDismiss: function() {
                const current = powerMenu.opened
                return !current || (!current.showingAod && current.step !== "confirm" && !current.pending)
            }
        })
    }

    function openDirect(context, selected, page, aod) {
        if (opened || (page && !Shared.PhonePowerPolicy.effective)) return
        const screen = context?.screen ?? powerMenu.Screen
        opened = overlay.createObject(powerMenu, {
            area: Qt.rect(screen.virtualX, screen.virtualY, screen.width, screen.height),
            routeContext: context ?? null,
            radialPage: page ?? "",
            initialSelection: selected ?? null,
            initialAod: aod === true
        })
    }

    function buttonIcon(action: string): string {
        return settings.popupIcons[action.replace(/_(\w)/g, (match, letter) => letter.toUpperCase())] ?? ""
    }

    function uptimeText(seconds: int): string {
        const days = Math.floor(seconds / 86400)
        const hours = Math.floor(seconds % 86400 / 3600)
        const minutes = Math.floor(seconds % 3600 / 60)
        if (days > 0)
            return qsTr("Работает %1 дн. %2 ч").arg(days).arg(hours)
        if (hours > 0)
            return qsTr("Работает %1 ч %2 мин").arg(hours).arg(minutes)
        return qsTr("Работает %1 мин").arg(minutes)
    }

    PowerSession {
        id: power
    }

    User {
        id: user
    }

    Text {
        anchors.centerIn: parent
        text: powerMenu.settings.icon
        color: powerMenu.settings.textColor
        font.family: powerMenu.settings.iconFont.family
        font.weight: powerMenu.settings.iconFont.weight
        font.variableAxes: powerMenu.settings.iconFont.variableAxes
        font.pixelSize: powerMenu.settings.iconSize
    }

    MouseArea {
        anchors.fill: parent
        cursorShape: Qt.PointingHandCursor
        onClicked: powerMenu.open()
    }

    Component {
        id: overlay

        Window {
            id: window

            required property rect area
            property real reveal: 0
            property bool showingAod: false
            readonly property bool closingForCoordinator: fadeOut.running
            readonly property int aodTransitionDuration: Math.max(0,
                Math.min(200, window.popupMotion, powerMenu.theme.popup.openDuration))
            property string pending: ""
            property var routeContext: null
            property string radialPage: ""
            property var initialSelection: null
            property bool initialAod: false
            property bool radialReturning: false
            property bool confirmArmed: false
            property bool radialDispatched: false
            readonly property int popupMotion: routeContext?.motion === false ? 0 : powerMenu.settings.animationDuration
            Timer { id: confirmGuard; interval: 420; onTriggered: window.confirmArmed = true }

            function backToRadial() {
                if (!radialPage || powerMenu.bootPending) return false
                radialReturning = true
                const generation = Shared.PopupCoordinator.requestGeneration
                Shared.PopupCoordinator.launcherRequested("navigation.powerBack", powerMenu.bar,
                    {page: radialPage, screen: routeContext?.screen, motion: routeContext?.motion})
                if (generation === Shared.PopupCoordinator.requestGeneration) dismiss("")
                return true
            }

            readonly property int roundDiameter: Math.min(width, height) <= 430 ? 44 : 64
            property string step: "main"
            property string previousStep: "options"
            property var selected: null
            readonly property var options: powerMenu.bootOptions
            function setStep(next: string) {
                step = next
                Qt.callLater(() => {
                    if (window.step === "main")
                        focusScope.forceActiveFocus()
                    else
                        stepBack.forceActiveFocus(Qt.TabFocusReason)
                })
            }
            function goBack() {
                if (radialPage && backToRadial()) return
                if (powerMenu.bootPending) {
                    dismiss("")
                    return
                }
                if (step === "confirm") {
                    selected = null
                    setStep(previousStep)
                } else if (step === "timer") {
                    setStep("options")
                } else if (step === "options") {
                    setStep("main")
                } else {
                    dismiss("")
                }
            }
            function chooseAction(action: string) {
                if (action === "restart" || action === "force_restart" || action === "forceRestart") {
                    setStep("options")
                } else if (action === "shutdown") {
                    confirm(options[4], "main")
                } else if (action === "force_shutdown" || action === "forceShutdown") {
                    confirm(options[5], "main")
                } else if (["aod", "lock", "signout", "sleep", "hibernate"].includes(action)) {
                    dismiss(action)
                }
            }
            function chooseOption(option) {
                if (option.command === "Timer") {
                    setStep("timer")
                    return
                }
                confirm(option, "options")
            }
            function confirm(option, back: string) {
                if (powerMenu.bootPending)
                    return
                previousStep = back
                selected = option
                setStep("confirm")
            }
            function chooseTimer(minutes: int) {
                if (powerMenu.timerArmed || !powerMenu.shutdownDurations.includes(minutes))
                    return
                confirm({ command: "Timer", minutes: minutes,
                    label: "Выключение через " + minutes + " мин",
                    confirm: "Подтвердить таймер: " + minutes + " мин",
                    hint: "Когда время истечёт, YASB запросит обычное выключение Windows без принудительного закрытия приложений. Таймер работает, пока запущен YASB, и его можно отменить." }, "timer")
            }
            function applyConfirmed() {
                if (step !== "confirm" || !selected || powerMenu.bootPending
                    || (radialPage && (!Shared.PhonePowerPolicy.effective || !confirmArmed || radialDispatched || !active)))
                    return
                if (selected.command === "Session") {
                    const action = selected.session
                    if (["lock","signout","sleep","hibernate"].includes(action)) {
                        radialDispatched = true
                        dismiss(action)
                    }
                    return
                }
                if (selected.command === "Timer") {
                    powerMenu.armShutdown(selected.minutes)
                    if (radialPage) {
                        radialDispatched = true
                        dismiss("")
                        return
                    }
                    selected = null
                    setStep("timer")
                } else {
                    if (radialPage) radialDispatched = true
                    powerMenu.requestBoot(selected.command)
                }
            }


            function dismiss(action: string) {
                if (fadeOut.running)
                    return
                fadeIn.stop()
                if (action === "aod") {
                    if (showingAod)
                        return
                    showingAod = true
                    reveal = 1
                    focusScope.forceActiveFocus()
                    return
                }
                pending = action
                fadeOut.start()
            }

            transientParent: null
            title: showingAod ? "Активный экран" : ""
            flags: Qt.Tool | Qt.FramelessWindowHint | Qt.WindowStaysOnTopHint
            color: "transparent"
            x: area.x
            y: area.y
            width: area.width
            height: area.height

            Component.onCompleted: {
                power.refresh()
                if (initialSelection) {
                    confirm(initialSelection, "main")
                    confirmGuard.restart()
                }
                visible = true
                requestActivate()
                if (initialAod) dismiss("aod")
                else fadeIn.start()
            }

            onActiveChanged: {
                if (!active)
                    dismiss("")
            }

            onVisibleChanged: {
                if (visible)
                    return

                powerMenu.opened = null
                destroy()
            }

            NumberAnimation {
                id: fadeIn

                target: window
                property: "reveal"
                to: 1
                duration: window.popupMotion
                easing.type: Easing.OutCubic
            }

            SequentialAnimation {
                id: fadeOut

                NumberAnimation {
                    target: window
                    property: "reveal"
                    to: 0
                    duration: window.showingAod ? window.aodTransitionDuration : window.popupMotion
                    easing.type: Easing.InCubic
                }

                ScriptAction {
                    script: {
                        const action = window.pending
                        window.close()
                        if (action && (!window.radialPage || Shared.PhonePowerPolicy.effective)) power.run(action)
                    }
                }
            }

            Backdrop {
                bar: powerMenu.Window.window
                item: window.showingAod || !powerMenu.theme.dark ? null : shade
            }

            Rectangle {
                id: shade

                anchors.fill: parent
                visible: !window.showingAod
                color: Qt.alpha(powerMenu.theme.colors.background, powerMenu.theme.dark ? powerMenu.settings.dim : 0.86)
                opacity: window.reveal
            }

            Loader {
                anchors.fill: parent
                active: window.showingAod
                sourceComponent: AmbientView {
                    opacity: window.reveal
                    transitionDuration: window.aodTransitionDuration
                    initialShade: Math.max(0.60, powerMenu.settings.dim)
                    exiting: fadeOut.running
                }
                onStatusChanged: if (status === Loader.Error && window.showingAod) window.dismiss("")
            }

            MouseArea {
                anchors.fill: parent
                onClicked: window.dismiss("")
            }

            FocusScope {
                id: focusScope
                anchors.fill: parent
                focus: true
                Keys.onEscapePressed: event => {
                    event.accepted = true
                    if (!event.isAutoRepeat) {
                        if (window.showingAod)
                            window.dismiss("")
                        else
                            window.goBack()
                    }
                }
                Keys.onPressed: event => {
                    if (window.showingAod) {
                        event.accepted = true
                        window.dismiss("")
                    }
                }

                Flickable {
                    id: mainScroll
                    objectName: "power-main-scroll"
                    anchors.centerIn: parent
                    width: Math.max(1, Math.min(656, parent.width - 30))
                    height: Math.max(1, parent.height - 24)
                    contentWidth: width
                    contentHeight: Math.max(height, mainBody.implicitHeight + 32)
                    clip: true
                    boundsBehavior: Flickable.StopAtBounds
                    visible: !window.showingAod && window.step === "main"
                    opacity: window.reveal

                    function ensureVisible(item) {
                        if (!visible || !item)
                            return
                        const top = item.mapToItem(contentItem, 0, 0).y
                        if (top < contentY)
                            contentY = Math.max(0, top - 8)
                        else if (top + item.height > contentY + height)
                            contentY = Math.min(contentHeight - height, top + item.height - height + 8)
                    }

                    Column {
                        id: mainBody
                        width: mainScroll.width
                        y: Math.max(16, (mainScroll.height - implicitHeight) / 2)
                        spacing: 21

                    Column {
                        width: mainBody.width
                        anchors.horizontalCenter: parent.horizontalCenter
                        visible: powerMenu.settings.showUser
                        spacing: 6

                        Item {
                            id: avatar

                            anchors.horizontalCenter: parent.horizontalCenter
                            width: Math.min(powerMenu.settings.avatarSize, Math.max(42, mainScroll.height * 0.16))
                            height: width

                            Rectangle {
                                anchors.fill: parent
                                radius: width / 2
                                color: Qt.alpha(powerMenu.settings.menuColor, 0.1)
                                border.color: Qt.alpha(powerMenu.settings.menuColor, 0.2)
                                visible: picture.status !== Image.Ready

                                Text {
                                    anchors.centerIn: parent
                                    text: powerMenu.settings.popupIcons.user
                                    color: powerMenu.settings.menuColor
                                    font.family: powerMenu.settings.popupIconFont.family
                                    font.weight: powerMenu.settings.popupIconFont.weight
                                    font.variableAxes: powerMenu.settings.popupIconFont.variableAxes
                                    font.pixelSize: Math.round(powerMenu.settings.avatarSize * 0.4)
                                }
                            }

                            Item {
                                anchors.fill: parent
                                visible: picture.status === Image.Ready
                                layer.enabled: visible
                                layer.effect: MultiEffect {
                                    maskEnabled: true
                                    maskSource: circle
                                    maskThresholdMin: 0.5
                                    maskSpreadAtMin: 1
                                }

                                Image {
                                    id: picture

                                    anchors.fill: parent
                                    source: user.picture
                                    sourceSize: Qt.size(powerMenu.settings.avatarSize * 2, powerMenu.settings.avatarSize * 2)
                                    fillMode: Image.PreserveAspectCrop
                                    asynchronous: true
                                }

                                Rectangle {
                                    id: circle

                                    anchors.fill: parent
                                    radius: width / 2
                                    visible: false
                                    layer.enabled: true
                                }
                            }
                        }

                        Item {
                            width: 1
                            height: 8
                        }

                        Text {
                            anchors.horizontalCenter: parent.horizontalCenter
                            width: parent.width
                            wrapMode: Text.Wrap
                            textFormat: Text.PlainText
                            horizontalAlignment: Text.AlignHCenter
                            text: user.name
                            color: powerMenu.settings.menuColor
                            font: powerMenu.settings.userNameFont
                        }

                        Text {
                            anchors.horizontalCenter: parent.horizontalCenter
                            visible: text !== ""
                            width: parent.width
                            wrapMode: Text.Wrap
                            textFormat: Text.PlainText
                            horizontalAlignment: Text.AlignHCenter
                            text: user.email
                            color: Qt.alpha(powerMenu.settings.menuColor, 0.7)
                            font: powerMenu.settings.emailFont
                        }

                        Rectangle {
                            anchors.horizontalCenter: parent.horizontalCenter
                            width: accountLabel.implicitWidth + 16
                            height: accountLabel.implicitHeight + 6
                            radius: height / 2
                            color: Qt.alpha(powerMenu.settings.menuColor, 0.12)

                            Text {
                                id: accountLabel

                                anchors.centerIn: parent
                                text: ({ Local: "Локальная учётная запись", Microsoft: "Учётная запись Microsoft" })[user.accountType] ?? user.accountType
                                color: Qt.alpha(powerMenu.settings.menuColor, 0.85)
                                font: powerMenu.settings.accountTypeFont
                            }
                        }
                    }


                    Grid {
                        id: actions
                        objectName: "power-actions-grid"
                        width: mainBody.width
                        columns: width >= 510 ? 3 : width >= 300 ? 2 : 1
                        rowSpacing: 10
                        columnSpacing: 10
                        readonly property int cardWidth: Math.floor((width - (columns - 1) * columnSpacing) / columns)
                        Repeater {
                            model: powerMenu.settings.buttons
                            T.AbstractButton {
                                id: button
                                required property var modelData
                                required property int index
                                objectName: "power-" + modelData.action
                                width: actions.cardWidth
                                height: mainAction.implicitHeight
                                padding: 0
                                background: null
                                focus: index === 0
                                activeFocusOnTab: true
                                hoverEnabled: true
                                text: modelData.label ?? modelData.action
                                Accessible.name: text
                                onClicked: window.chooseAction(modelData.action)
                                Keys.priority: Keys.BeforeItem
                                Keys.onPressed: event => {
                                    if ([Qt.Key_Return, Qt.Key_Enter, Qt.Key_Space].includes(event.key)) {
                                        event.accepted = true
                                        if (!event.isAutoRepeat) button.clicked()
                                    } else if ([Qt.Key_Left, Qt.Key_Right, Qt.Key_Up, Qt.Key_Down].includes(event.key)) {
                                        event.accepted = true
                                        const delta = event.key === Qt.Key_Up ? -actions.columns
                                            : event.key === Qt.Key_Down ? actions.columns
                                            : event.key === Qt.Key_Left ? -1 : 1
                                        const target = Math.max(0, Math.min(cards.count - 1, index + delta))
                                        cards.itemAt(target)?.forceActiveFocus(Qt.TabFocusReason)
                                    }
                                }
                                Keys.onReleased: event => {
                                    if ([Qt.Key_Return, Qt.Key_Enter, Qt.Key_Space].includes(event.key))
                                        event.accepted = true
                                }
                                onActiveFocusChanged: {
                                    if (activeFocus) mainScroll.ensureVisible(button)
                                }
                                contentItem: Shared.RoundAction {
                                    id: mainAction
                                    themePalette: powerMenu.theme.colors
                                    diameter: window.roundDiameter
                                    glyph: powerMenu.buttonIcon(button.modelData.action)
                                    glyphFont: powerMenu.settings.popupIconFont
                                    label: button.text
                                    labelFont: powerMenu.settings.buttonFont
                                    foreground: powerMenu.settings.menuColor
                                    highlight: powerMenu.theme.colors.accent
                                    highlighted: button.activeFocus
                                    down: button.pressed
                                    hovered: button.hovered
                                }
                            }
                            id: cards
                        }
                    }

                    Text {
                        anchors.horizontalCenter: parent.horizontalCenter
                        width: parent.width
                        visible: powerMenu.settings.showUptime || powerMenu.timerArmed || powerMenu.bootMessage !== ""
                        text: powerMenu.timerArmed ? powerMenu.timerLabel : powerMenu.bootMessage || powerMenu.uptimeText(power.uptime)
                        textFormat: Text.PlainText
                        wrapMode: Text.Wrap
                        horizontalAlignment: Text.AlignHCenter
                        color: Qt.alpha(powerMenu.settings.menuColor, 0.76)
                        font: powerMenu.settings.uptimeFont
                    }

                    }
                }

                Rectangle {
                    id: modalPanel
                    anchors.centerIn: parent
                    width: Math.max(1, Math.min(604, parent.width - 28))
                    readonly property int inset: width < 360 ? 12 : 20
                    readonly property int footerGap: 10
                    height: Math.max(1, Math.min(modalBody.implicitHeight + modalFooter.implicitHeight + 2 * inset + footerGap,
                        parent.height - 28))
                    visible: !window.showingAod && window.step !== "main"
                    opacity: window.reveal
                    color: powerMenu.theme.colors.background
                    radius: powerMenu.theme.popup.radius
                    border.color: powerMenu.theme.popup.border
                    border.width: 1

                    MouseArea { anchors.fill: parent }
                    Flickable {
                        id: modalScroll
                        objectName: "power-modal-scroll"
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.top: parent.top
                        anchors.bottom: modalFooter.top
                        anchors.margins: modalPanel.inset
                        anchors.bottomMargin: modalPanel.footerGap
                        contentWidth: width
                        contentHeight: modalBody.implicitHeight
                        clip: true
                        boundsBehavior: Flickable.StopAtBounds
                        function revealFocus(item: Item) {
                            if (!item || !modalPanel.visible || height <= 0)
                                return
                            const top = item.mapToItem(contentItem, 0, 0).y
                            const maxY = Math.max(0, contentHeight - height)
                            if (top < contentY)
                                contentY = Math.max(0, top - 4)
                            else if (top + item.height > contentY + height)
                                contentY = Math.min(maxY, top + item.height - height + 4)
                        }
                        Connections {
                            target: window
                            function onStepChanged() { modalScroll.contentY = 0 }
                        }
                        Column {
                            id: modalBody
                            width: modalScroll.width
                            spacing: 10

                            Text {
                                width: parent.width
                                text: window.step === "confirm" ? (window.selected?.label ?? "")
                                    : window.step === "timer" ? "Таймер выключения" : "Параметры питания"
                                color: powerMenu.settings.menuColor
                                font: powerMenu.settings.emailFont
                                wrapMode: Text.Wrap
                            }
                            Text {
                                width: parent.width
                                visible: text !== ""
                                objectName: "power-modal-hint"
                                text: window.step === "confirm" ? (window.selected?.hint ?? "")
                                    : window.step === "timer" ? "Выберите время. Таймер работает, пока запущен YASB." : ""
                                color: window.selected?.danger ? powerMenu.theme.colors.critical
                                    : Qt.alpha(powerMenu.settings.menuColor, 0.82)
                                font: powerMenu.settings.buttonFont
                                wrapMode: Text.Wrap
                            }
                            Grid {
                                id: modalActions
                                visible: window.step === "options" || (window.step === "timer" && !powerMenu.timerArmed)
                                width: modalBody.width
                                columns: width >= 460 ? 4 : width >= 320 ? 3 : 2
                                rowSpacing: 10
                                columnSpacing: 8
                                readonly property int tileWidth: Math.floor((width - (columns - 1)*columnSpacing)/columns)
                                Repeater {
                                    model: window.step === "options"
                                        ? window.options.filter(item => item.command !== "Firmware" || powerMenu.firmwareMode === "uefi")
                                        : []
                                    delegate: PowerChoice {
                                        id: modalOption
                                        required property var modelData
                                        width: modalActions.tileWidth
                                        diameter: window.roundDiameter
                                        glyph: modelData.glyph
                                        text: modelData.label
                                        danger: modelData.danger ?? false
                                        enabled: !powerMenu.bootPending
                                        onActiveFocusChanged: if (activeFocus) modalScroll.revealFocus(modalOption)
                                        onClicked: window.chooseOption(modelData)
                                        onNavigateBack: window.goBack()
                                    }
                                }
                                Repeater {
                                    model: window.step === "timer" && !powerMenu.timerArmed ? powerMenu.shutdownDurations : []
                                    delegate: PowerChoice {
                                        id: durationOption
                                        required property int modelData
                                        width: modalActions.tileWidth
                                        diameter: window.roundDiameter
                                        glyph: "\ue823"
                                        text: modelData + " мин"
                                        enabled: !powerMenu.bootPending
                                        onActiveFocusChanged: if (activeFocus) modalScroll.revealFocus(durationOption)
                                        onClicked: window.chooseTimer(modelData)
                                        onNavigateBack: window.goBack()
                                    }
                                }
                            }
                            Text {
                                width: parent.width
                                visible: powerMenu.timerArmed
                                text: powerMenu.timerLabel + ". Таймер действует, пока запущен YASB."
                                color: powerMenu.settings.menuColor
                                font: powerMenu.settings.buttonFont
                                wrapMode: Text.Wrap
                            }
                            PowerChoice {
                                id: cancelTimer
                                width: parent.width
                                diameter: window.roundDiameter
                                glyph: "\ue711"
                                visible: powerMenu.timerArmed && window.step !== "confirm"
                                onActiveFocusChanged: if (activeFocus) modalScroll.revealFocus(cancelTimer)
                                text: "Отменить таймер"
                                onClicked: powerMenu.cancelShutdown()
                                onNavigateBack: window.goBack()
                            }
                            Text {
                                width: parent.width
                                visible: powerMenu.bootMessage !== ""
                                text: powerMenu.bootMessage
                                color: Qt.alpha(powerMenu.settings.menuColor, 0.78)
                                font: powerMenu.settings.buttonFont
                                wrapMode: Text.Wrap
                            }
                        }
                    }
                    Row {
                        id: modalFooter
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.bottom: parent.bottom
                        anchors.margins: modalPanel.inset
                        spacing: 8
                        PowerChoice {
                            id: stepBack
                            objectName: "power-step-cancel"
                            width: window.step === "confirm" ? (parent.width - parent.spacing) / 2 : parent.width
                            diameter: window.roundDiameter
                            glyph: "\ue72b"
                            text: window.step === "confirm" ? "Отмена" : "Назад"
                            quiet: true
                            onClicked: window.goBack()
                            onNavigateBack: window.goBack()
                        }
                        PowerChoice {
                            objectName: "power-step-confirm"
                            width: (parent.width - parent.spacing) / 2
                            diameter: window.roundDiameter
                            glyph: window.selected?.danger ? "\ue814" : "\ue73e"
                            visible: window.step === "confirm"
                            enabled: visible && !powerMenu.bootPending && (!window.radialPage || (window.confirmArmed && !window.radialDispatched))
                            text: window.selected?.confirm ?? ""
                            danger: window.selected?.danger ?? false
                            onClicked: window.applyConfirmed()
                            onNavigateBack: window.goBack()
                        }
                    }
                }

            }
        }
    }
}
