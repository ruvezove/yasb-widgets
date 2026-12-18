pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import QtQuick.Window
import Yasb
import Yasb.Bar
import Yasb.Common
import Yasb.Themes
import "../ruvez.shared" as Shared

Item {
    id: center
    property int phoneLevel: -1
    property bool phoneConnected: false
    Timer {
        running: true
        triggeredOnStart: true
        repeat: true
        interval: 10000
        property string publishedValue: ""
        property double publishedAt: 0
        function publishPhone(path: string, value: string) {
            const now = Date.now()
            // AOD consumers expire this file after 45 seconds; renew about every 30.
            if (value === publishedValue && now >= publishedAt && now - publishedAt < 25000)
                return
            if (FileStore.write(path, value)) {
                publishedValue = value
                publishedAt = now
            }
        }
        onTriggered: {
            const base=Environment.value("LOCALAPPDATA")
            const path=base+"/Packages/Microsoft.YourPhone_8wekyb3d8bbwe/LocalState/StartMenu/StartMenuCompanion.json"
            let connected=false
            let level=-1
            try {
                const card=JSON.parse(FileStore.read(path))
                connected=/(?: - | – )(?:Connected to your PC|Установлено подключение к компьютеру|Подключен[оа]? к компьютеру)$/i.test(card.speak||"")
                if(connected){
                    const match=JSON.stringify(card.body).match(/"tooltip"\s*:\s*"(?:Осталось|Battery)\s*(\d{1,3})\s*%/i)
                    if(match && Number(match[1])<=100)level=Number(match[1])
                }
            } catch(e) {}
            center.phoneConnected=connected
            center.phoneLevel=level
            const dest=base+"/YASB/phone-level.txt"
            publishPhone(dest,level>0?String(level):connected?"online":"-1")
        }
    }

    component Icons: QtObject {
        property string wifi
        property string ethernet
        property string bluetooth
        property string dnd
        property string microphone
        property string microphoneOff
        property string brightness
        property string volumeMuted
        property string volume0
        property string volume1
        property string volume2
        property string volume3
        property string sourceSelector
    }

    component Settings: QtObject {
        required property Theme theme

        property string icon: "\ueca5"
        property int iconSize: theme.bar.iconFont.pixelSize
        property color textColor: theme.colors.text
        property font iconFont
        iconFont.family: theme.bar.iconFont.family
        iconFont.weight: theme.bar.iconFont.weight
        iconFont.variableAxes: theme.bar.iconFont.variableAxes
        property string hotkey: ""
        property string dndMode: "priority"
        property bool sourceSelector: true
        readonly property Icons icons: Icons {
            wifi: "\ue701"
            ethernet: "\ue839"
            bluetooth: "\ue702"
            dnd: "\ue708"
            microphone: "\ue720"
            microphoneOff: "\uf781"
            brightness: "\ue706"
            volumeMuted: "\ue74f"
            volume0: "\ue992"
            volume1: "\ue993"
            volume2: "\ue994"
            volume3: "\ue995"
            sourceSelector: "\ue972"
        }
        property int popupWidth: 400
        property color popupColor: theme.popup.background
        property color popupBorderColor: theme.popup.border
        property color popupTextColor: theme.colors.text
        property color popupSecondaryTextColor: theme.colors.textSecondary
        property color popupDividerColor: theme.colors.divider
        property color popupHoverColor: theme.colors.hover
        property color popupCardColor: theme.colors.card
        property color popupCardBorderColor: theme.colors.cardBorder
        property color popupFooterColor: theme.colors.backgroundSecondary
        property color errorColor: theme.colors.critical
        property real popupRadius: theme.popup.radius
        property real popupGap: theme.popup.gap
        property int popupOpenDuration: theme.popup.openDuration
        property int popupCloseDuration: theme.popup.closeDuration
        property color controlColor: theme.colors.control
        property color controlHoverColor: theme.colors.controlHover
        property color controlBorderColor: theme.colors.controlBorder
        property color accentColor: theme.colors.accent
        property color focusRingColor: theme["ruvezFocusRing"] ?? theme.colors.text
        property color onAccentColor: theme.colors.textOnAccent
        property real tileRadius: 8
        property real cardRadius: 8
        property font popupFont
        popupFont.family: theme.popup.font.family
        popupFont.pixelSize: 13
        property font popupSmallFont
        popupSmallFont.family: theme.popup.font.family
        popupSmallFont.pixelSize: 12
        property font popupTitleFont
        popupTitleFont.family: theme.popup.font.family
        popupTitleFont.pixelSize: 13
        popupTitleFont.weight: 600
        property font popupIconFont
        popupIconFont.family: theme.popup.iconFont.family
        popupIconFont.weight: theme.popup.iconFont.weight
        popupIconFont.variableAxes: theme.popup.iconFont.variableAxes
        property int menuWidth: 160
        property color menuColor: theme.menu.background
        property color menuBorderColor: theme.menu.border
        property color menuTextColor: theme.colors.text
        property real menuRadius: theme.menu.radius
        property font menuFont: theme.menu.font
        property int menuOpenDuration: theme.menu.openDuration
    }

    component Glyph: Text {
        textFormat: Text.PlainText
        horizontalAlignment: Text.AlignHCenter
        verticalAlignment: Text.AlignVCenter
        color: center.settings.popupTextColor
        font.family: center.settings.popupIconFont.family
        font.weight: center.settings.popupIconFont.weight
        font.variableAxes: center.settings.popupIconFont.variableAxes
    }

    component IconButton: Item {
        id: button

        property string glyph
        property int iconSize: 14
        property bool centerInk: false
        property string tip
        property int padding: 16

        signal clicked

        implicitWidth: iconSize + padding
        implicitHeight: iconSize + 16
        opacity: enabled ? 1 : 0.4
        activeFocusOnTab: enabled
        Keys.onReturnPressed: event => { if (enabled && !event.isAutoRepeat) clicked() }
        Keys.onSpacePressed: event => { if (enabled && !event.isAutoRepeat) clicked() }
        Accessible.role: Accessible.Button
        Accessible.name: tip
        Accessible.onPressAction: button.clicked()
        ToolTip.visible: buttonArea.containsMouse && tip !== ""
        ToolTip.delay: 500
        ToolTip.text: tip

        Rectangle {
            anchors.fill: parent
            radius: 4
            color: buttonArea.containsMouse || button.activeFocus ? center.settings.popupHoverColor : "transparent"
        }

        TextMetrics {
            id: metrics
            font: symbol.font
            text: button.glyph
        }
        Glyph {
            id: symbol
            readonly property rect ink: metrics.tightBoundingRect
            x: button.centerInk ? Math.round((button.width - ink.width) / 2 - ink.x) : Math.round((button.width - width) / 2)
            y: button.centerInk ? Math.round((button.height - ink.height) / 2 - baselineOffset - ink.y) : Math.round((button.height - height) / 2)
            text: button.glyph
            font.pixelSize: button.iconSize
        }

        MouseArea {
            id: buttonArea

            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: button.clicked()
        }
    }

    component Tile: Rectangle {
        id: tile

        property string glyph
        property string title
        property string subtitle
        property bool on: false

        property bool checkable: true
        property string description: subtitle
        signal toggled

        Layout.fillWidth: true
        Layout.preferredHeight: 58
        Layout.minimumWidth: 0
        radius: 20
        color: tile.on ? Qt.tint(center.settings.controlColor, Qt.alpha(center.settings.accentColor, 0.21))
            : tileHover.hovered ? center.settings.controlHoverColor : center.settings.controlColor
        border.width: tile.activeFocus ? 2 : 1
        border.color: tile.activeFocus ? center.settings.focusRingColor : center.settings.controlBorderColor
        activeFocusOnTab: enabled
        Keys.onReturnPressed: event => { if (enabled && !event.isAutoRepeat) toggled() }
        Keys.onSpacePressed: event => { if (enabled && !event.isAutoRepeat) toggled() }
        opacity: enabled ? 1 : 0.5
        Accessible.role: checkable ? Accessible.CheckBox : Accessible.Button
        Accessible.checkable: checkable
        Accessible.description: description
        Accessible.name: `${title}, ${subtitle}`
        Accessible.checked: checkable && on
        Accessible.onPressAction: tile.toggled()

        HoverHandler { id: tileHover; cursorShape: Qt.PointingHandCursor }
        TapHandler {
            acceptedButtons: Qt.LeftButton
            gesturePolicy: TapHandler.DragThreshold
            onTapped: if (tile.enabled) tile.toggled()
        }
        ToolTip.visible: tileHover.hovered && !!tile.description
        ToolTip.delay: 650
        ToolTip.text: tile.title + (tile.description ? "\n" + tile.description : "")

        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: 10
            anchors.rightMargin: 7
            spacing: 6

            Rectangle {
                Layout.preferredWidth: 33
                Layout.preferredHeight: 33
                radius: 17
                color: tile.on ? center.settings.accentColor : center.settings.popupHoverColor

                Behavior on color {
                    ColorAnimation { duration: center.shadeMotion ? 150 : 0 }
                }

                Glyph {
                    anchors.centerIn: parent
                    text: tile.glyph
                    color: tile.on ? center.settings.onAccentColor : center.settings.popupTextColor
                    font.pixelSize: 16
                }
            }

            Column {
                Layout.fillWidth: true

                Text {
                    width: parent.width
                    text: tile.title
                    textFormat: Text.PlainText
                    elide: Text.ElideRight
                    color: center.settings.popupTextColor
                    font: center.settings.popupTitleFont
                }

                Text {
                    width: parent.width
                    text: tile.subtitle
                    textFormat: Text.PlainText
                    elide: Text.ElideRight
                    color: center.settings.popupSecondaryTextColor
                    font: center.settings.popupSmallFont
                }
            }

        }
    }

    component Card: Rectangle {
        Layout.fillWidth: true
        Layout.leftMargin: 12
        Layout.rightMargin: 12
        radius: Math.max(18, center.settings.cardRadius)
        color: center.settings.popupCardColor
        border.width: 1
        border.color: center.settings.popupCardBorderColor
    }

    component LevelRow: RowLayout {
        id: level

        property string glyph
        property string tip
        property bool centerInk: false
        property int value: 0
        property bool active: true
        property bool selectable: false
        property string selectorTip

        signal moved(int value)
        signal glyphClicked
        signal selectorClicked(Item button)

        Layout.fillWidth: true
        spacing: 4

        IconButton {
            enabled: level.active
            centerInk: level.centerInk
            glyph: level.glyph
            iconSize: 16
            tip: level.tip
            onClicked: level.glyphClicked()
        }

        Slider {
            Layout.fillWidth: true
            enabled: level.active
            from: 0
            to: 100
            value: level.value
            onMoved: level.moved(Math.round(value))
            Accessible.name: level.tip
        }

        Text {
            Layout.preferredWidth: 28
            horizontalAlignment: Text.AlignRight
            opacity: level.active ? 1 : 0.4
            text: level.value
            color: center.settings.popupTextColor
            font: center.settings.popupFont
        }

        IconButton {
            id: selector

            visible: level.selectable && center.settings.sourceSelector
            glyph: center.settings.icons.sourceSelector
            iconSize: 12
            padding: 10
            tip: level.selectorTip
            onClicked: level.selectorClicked(selector)
        }
    }

    component WidgetMenu: Menu {
        popupType: Popup.Window
        closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutsideParent
        onAboutToShow: contentItem.Window.window?.raise()
        enter: Transition {
            NumberAnimation { property: "opacity"; from: 0; to: 1; duration: center.settings.menuOpenDuration; easing.type: Easing.OutCubic }
        }
        topInset: 0
        leftInset: 0
        rightInset: 0
        bottomInset: 0
        font: center.settings.menuFont
        palette.active.text: center.settings.menuTextColor
        palette.inactive.text: center.settings.menuTextColor

        background: Rectangle {
            implicitWidth: center.settings.menuWidth
            radius: center.settings.menuRadius
            color: center.settings.menuColor
            border.color: center.settings.menuBorderColor
        }
    }

    component SourceMenu: WidgetMenu {
        id: sourceMenu

        function fitWidth() {
            let widest = center.settings.menuWidth
            for (let index = 0; index < sourceMenu.count; ++index) {
                const item = sourceMenu.itemAt(index) as SourceItem
                if (item)
                    widest = Math.max(widest, item.implicitWidth + sourceMenu.leftPadding + sourceMenu.rightPadding)
            }
            sourceMenu.width = widest
        }

        onAboutToShow: {
            contentItem.Window.window?.raise()
            for (let index = 0; index < sourceMenu.count; ++index) {
                const item = sourceMenu.itemAt(index) as SourceItem
                if (item)
                    item.checked = item.current
            }
        }
    }

    component SourceItem: MenuItem {
        property bool current: false

        checkable: true
    }

    required property BarBase bar
    readonly property Theme theme: bar.theme
    readonly property Settings settings: Settings {
        theme: center.theme
    }

    readonly property string edge: bar.edge
    readonly property bool primaryReady: !!center.Window.window && center.Screen.virtualX === 0 && center.Screen.virtualY === 0
        && screenBrightness.monitor !== 0 && screenBrightness.available && screenBrightness.brightness >= 0
    property string brightnessScreen: ""
    readonly property bool otherScreenShown: {
        if (!primaryReady || brightnessScreen === "")
            return false
        for (let index = 0; index < screenRows.count; ++index) {
            if ((screenRows.itemAt(index) as LevelRow)?.visible)
                return true
        }
        return false
    }

    function volumeIcon(level: int, muted: bool): string {
        const icons = settings.icons
        return muted ? icons.volumeMuted : level === 0 ? icons.volume0 : level < 34 ? icons.volume1
            : level < 67 ? icons.volume2 : icons.volume3
    }

    function batteryIcon(percent: int, charging: bool): string {
        return String.fromCodePoint((charging ? 0xEBAB : 0xEBA0) + Math.round(Math.max(0, Math.min(100, percent)) / 10))
    }

    function uptimeText(seconds: int): string {
        const days = Math.floor(seconds / 86400)
        const hours = Math.floor(seconds % 86400 / 3600)
        const minutes = Math.floor(seconds % 3600 / 60)
        if (days > 0)
            return qsTr("Работает %1 д %2 ч").arg(days).arg(hours)
        return hours > 0 ? qsTr("Работает %1 ч %2 мин").arg(hours).arg(minutes) : qsTr("Работает %1 мин").arg(minutes)
    }

    function openUrl(url: string) {
        popup.close()
        Qt.openUrlExternally(url)
    }

    function toggleMenu(menu: Menu, button: Item) {
        if (menu.visible) {
            menu.close()
            return
        }
        (menu as SourceMenu)?.fitWidth()
        menu.popup(button, button.width - menu.width, button.height)
    }

    readonly property real bluetoothGap: Math.max(8, settings.popupGap)
    readonly property bool bluetoothBeside: Screen.width >= popup.width + btWindow.width + bluetoothGap + 16

    property bool popupFromCorner: false
    function placePopup() {
        popup.place(popupFromCorner ? center.bar : center, edge, settings.popupGap, popupFromCorner ? "right" : "center")
        if (edge === "bottom")
            popup.y = center.Screen.virtualY + settings.popupGap
        if (bluetooth.radioOn && bluetoothBeside)
            popup.x = Math.min(popup.x, Screen.virtualX + Screen.width - popup.width - btWindow.width - bluetoothGap - 8)
    }

    function openCarouselFromCenter() {
        const coordinator = Shared.PopupCoordinator
        const fromCenter = coordinator.owner === "control-center.main" && popup.visible
        if (fromCenter) {
            btWindow.close()
            popup.close()
        }
        coordinator.launcherRequested("navigation.launcher", center.bar, {
            fromCenter: fromCenter, screen: center.Window.window?.screen, motion: center.shadeMotion
        })
    }

    function togglePopup() { requestPopup(true) }

    function requestPopup(toggle, fromCorner) {
        if (!popup.visible && !systemRoutes.motionKnown) {
            pendingPopupToggle = toggle
            pendingPopupFromCorner = fromCorner === true
            if (!coldMotionWait.running) {
                pendingPopupGeneration = Shared.PopupCoordinator.requestGeneration
                coldMotionWait.start()
            }
            systemRoutes.checkMotion()
            return
        }
        showPopup(toggle, fromCorner === true)
    }

    property bool pendingPopupToggle: false
    property bool pendingPopupFromCorner: false
    property int pendingPopupGeneration: 0
    function finishPendingPopup() {
        if (pendingPopupGeneration === Shared.PopupCoordinator.requestGeneration) showPopup(pendingPopupToggle, pendingPopupFromCorner)
    }
    Timer {
        id: coldMotionWait
        interval: 450
        onTriggered: center.finishPendingPopup()
    }
    Connections {
        target: systemRoutes
        function onMotionResolved() {
            if (!coldMotionWait.running) return
            coldMotionWait.stop()
            center.finishPendingPopup()
        }
    }
    function showPopup(toggle, fromCorner) {
        const coordinator = Shared.PopupCoordinator
        const options = {
            open: target => {
                session.refresh()
                refreshDisplayHold()
                popupFromCorner = fromCorner === true
                placePopup()
                target.open()
            },
            canDismiss: target => !target.pinned
        }
        if (toggle) coordinator.toggle("control-center.main", popup, options)
        else coordinator.request("control-center.main", popup, options)
    }

    implicitWidth: statusContent.implicitWidth
    implicitHeight: statusContent.implicitHeight
    activeFocusOnTab: true
    Accessible.role: Accessible.Button
    Accessible.name: qsTr("Центр управления")
    Accessible.onPressAction: togglePopup()
    Keys.onReturnPressed: event => { if (!event.isAutoRepeat) togglePopup() }
    Keys.onSpacePressed: togglePopup()


    component DisplayDimCard: ColumnLayout {
        id: dim
        required property var theme
        required property color textColor
        required property color secondaryColor
        required property color accentColor
        required property font titleFont
        required property font bodyFont
        required property font smallFont
        property bool panelVisible: false

        readonly property var intervals: [
            {label: "15 минут", minutes: 15}, {label: "30 минут", minutes: 30},
            {label: "60 минут", minutes: 60}, {label: "До отмены", minutes: 0}
        ]
        readonly property var intensities: [
            {label: "25%", value: 0.25}, {label: "40%", value: 0.40}, {label: "55%", value: 0.55}
        ]
        readonly property string executable: {
            const file = /^file:\/\/\/([a-zA-Z]:\/[^?#]+)$/.exec(String(Qt.resolvedUrl("InternalScreen.exe")))
            if (!file) return ""
            try { return decodeURIComponent(file[1]).replace(/\//g, "\\") }
            catch (_) { return "" }
        }
        property bool expanded: false
        property int timeChoice: 1
        property int intensityChoice: 1
        property bool checking: false
        property var heldScreen: null
        property double deadline: 0
        property double now: 0
        property string message: ""
        readonly property bool engaged: heldScreen !== null && Qt.application.screens.includes(heldScreen)
        readonly property string statusText: {
            if (checking) return "Поиск экрана…"
            if (!engaged) return message ? "Недоступно" : "Выключено"
            if (deadline === 0) return "До отмены"
            const seconds = Math.max(0, Math.ceil((deadline - now) / 1000))
            return Math.floor(seconds / 60) + ":" + String(seconds % 60).padStart(2, "0")
        }
        spacing: 5

        function finishDim() {
            deadlineAlarm.stop()
            heldScreen = null
            deadline = 0
            checking = false
        }

        function scheduleDeadline() {
            if (!engaged || deadline === 0) return
            deadlineAlarm.interval = Math.max(1, Math.min(3600000, Math.ceil(deadline - Date.now())))
            deadlineAlarm.restart()
        }

        function refreshTime() {
            if (!engaged || deadline === 0) return
            now = Date.now()
            if (now >= deadline) finishDim()
        }

        function focusIntensity() { dimIntensity.forceActiveFocus() }
        function toggleExpand() {
            expanded = !expanded
            if (expanded) refreshTime()
        }

        function tryDim() {
            if (checking || engaged || locator.running) return
            message = ""
            if (!executable || !FileStore.exists(executable)) {
                message = "Модуль определения встроенного экрана недоступен."
                return
            }
            checking = true
            locator.command = [executable]
            locator.run()
        }

        function acceptDetection(reply: var) {
            if (!checking) return
            checking = false
            const name = String(reply?.screen ?? "")
            if (reply?.status !== "ok" || !/^\\\\\.\\DISPLAY[1-9][0-9]*$/i.test(name)) {
                message = "Не удалось однозначно найти встроенный экран."
                return
            }
            const model = String(reply?.model ?? "").trim().toLowerCase()
            const exact = Qt.application.screens.filter(item => item && String(item.name).toLowerCase() === name.toLowerCase())
            // Qt 6 can expose the EDID friendly name rather than the GDI source name.
            const selected = exact.length ? exact : Qt.application.screens.filter(item =>
                item && model !== "" && String(item.model).trim().toLowerCase() === model
                    && String(item.name).trim().toLowerCase() === model)
            if (selected.length !== 1) {
                message = "Не удалось сопоставить встроенный экран с окном Windows."
                return
            }
            const minutes = intervals[timeChoice]?.minutes ?? 30
                now = Date.now()
            deadline = minutes === 0 ? 0 : now + minutes * 60000
            heldScreen = selected[0]
            scheduleDeadline()
        }

        Process {
            id: locator
            active: false
            format: "jsonLines"
            encoding: "utf-8"
            timeout: 2800
            onReceived: data => dim.acceptDetection(data)
            onFinished: if (dim.checking) dim.acceptDetection(null)
            onFailed: if (dim.checking) dim.acceptDetection(null)
        }

        Timer {
            id: deadlineAlarm
            onTriggered: {
                dim.refreshTime()
                if (dim.engaged) dim.scheduleDeadline()
            }
        }
        Timer {
            interval: 500
            repeat: true
            running: dim.engaged && dim.deadline !== 0 && dim.panelVisible
            onTriggered: dim.refreshTime()
        }
        Connections {
            target: Qt.application
            enabled: dim.engaged || dim.checking
            function onStateChanged() { dim.refreshTime() }
            // A display reassignment (including switching to duplicate mode) invalidates the target.
            function onScreensChanged() {
                if (dim.heldScreen || dim.checking) {
                    dim.finishDim()
                    dim.message = "Приглушение снято: изменились экраны."
                }
            }
        }
        onPanelVisibleChanged: if (panelVisible) refreshTime()
        onEngagedChanged: if (!engaged && heldScreen !== null) finishDim()

        Window {
            id: shade
            objectName: "controlCenterDimOverlay"
            transientParent: null
            modality: Qt.NonModal
            flags: Qt.Tool | Qt.FramelessWindowHint | Qt.WindowStaysOnTopHint | Qt.WindowDoesNotAcceptFocus
                | Qt.WindowTransparentForInput | Qt.NoDropShadowWindowHint
            screen: dim.heldScreen ?? (Qt.application.screens[0] || null)
            x: dim.heldScreen ? dim.heldScreen.virtualX : 0
            y: dim.heldScreen ? dim.heldScreen.virtualY : 0
            width: dim.heldScreen ? dim.heldScreen.width : 1
            height: dim.heldScreen ? dim.heldScreen.height : 1
            color: "transparent"
            visible: dim.engaged
            title: "Приглушение встроенного экрана"
            Rectangle {
                anchors.fill: parent
                color: Qt.rgba(0, 0, 0, dim.intensities[dim.intensityChoice]?.value ?? 0.40)
            }
        }

        Button {
            id: header
            visible: false
            objectName: "dimToggle"
            Layout.fillWidth: true
            implicitHeight: 32
            focusPolicy: Qt.StrongFocus
            Accessible.name: dim.expanded ? "Свернуть приглушение" : "Раскрыть приглушение"
            onClicked: dim.toggleExpand()
            Keys.onReturnPressed: event => { if (!event.isAutoRepeat) dim.toggleExpand() }
            contentItem: RowLayout {
                Text {
                    Layout.fillWidth: true
                    text: "Приглушение экрана"
                    font: dim.titleFont
                    color: dim.textColor
                    elide: Text.ElideRight
                }
                Text {
                    text: dim.statusText
                    font: dim.smallFont
                    color: dim.engaged ? dim.accentColor : dim.secondaryColor
                }
            }
            background: Rectangle {
                color: header.hovered || header.visualFocus ? Qt.alpha(dim.accentColor, 0.12) : "transparent"
                radius: Math.max(2, dim.theme.popup.radius - 2)
            }
        }

        ColumnLayout {
            visible: dim.expanded
            Layout.fillWidth: true
            spacing: 5
            RowLayout {
                Layout.fillWidth: true
                ComboBox {
                    id: dimIntensity
                    objectName: "dimIntensity"
                    Layout.fillWidth: true
                    model: dim.intensities
                    textRole: "label"
                    currentIndex: dim.intensityChoice
                    enabled: !dim.engaged && !dim.checking
                    Accessible.name: "Степень приглушения экрана"
                    onActivated: index => dim.intensityChoice = index
                }
                ComboBox {
                    objectName: "dimDuration"
                    Layout.fillWidth: true
                    model: dim.intervals
                    textRole: "label"
                    currentIndex: dim.timeChoice
                    enabled: !dim.engaged && !dim.checking
                    Accessible.name: "Время приглушения экрана"
                    onActivated: index => dim.timeChoice = index
                }
                Button {
                    objectName: "dimAction"
                    text: dim.engaged || dim.checking ? "Отменить" : "Включить"
                    Accessible.name: "Включить или отменить приглушение"
                    function activate() {
                        if (dim.engaged || dim.checking) dim.finishDim()
                        else dim.tryDim()
                    }
                    onClicked: activate()
                    Keys.onReturnPressed: event => { if (!event.isAutoRepeat) activate() }
                }
            }
            Label {
                text: dim.message || "Только экран ноутбука. Яркость Windows не изменяется."
                color: dim.secondaryColor
                font: dim.smallFont
                wrapMode: Text.Wrap
                Layout.fillWidth: true
            }
        }
    }

    component PomodoroActionButton: Button {
        id: action
        required property var styleHost

        property bool primary: false
        Layout.fillWidth: true
        Layout.minimumWidth: 0
        implicitHeight: Math.max(27, contentItem.implicitHeight + 8)
        leftPadding: 5
        rightPadding: 5
        Accessible.name: text

        background: Rectangle {
            color: action.down ? Qt.alpha(action.styleHost.accentColor, 0.24)
                : action.hovered || action.visualFocus ? Qt.alpha(action.styleHost.accentColor, 0.15)
                : action.primary ? Qt.alpha(action.styleHost.accentColor, 0.09) : "transparent"
            radius: Math.min(6, action.styleHost.theme.popup.radius)
            border.color: action.visualFocus ? action.styleHost.accentColor : Qt.alpha(action.styleHost.secondaryColor, 0.24)
            border.width: 1
        }

        contentItem: Text {
            text: action.text
            font: action.styleHost.smallFont
            color: action.enabled ? (action.primary ? action.styleHost.accentColor : action.styleHost.textColor)
                                  : action.styleHost.secondaryColor
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
            wrapMode: Text.Wrap
            opacity: action.enabled ? 1 : 0.55
        }
    }

    component PomodoroCard: ColumnLayout {
        id: pomo

        required property var theme
        required property color textColor
        required property color secondaryColor
        required property color accentColor
        required property font titleFont
        required property font bodyFont
        required property font smallFont
        required property bool panelVisible
        required property string barEdge
        required property var hostScreen

        // In milliseconds, with defaults deliberately not persisted across app restarts.
        property int focusDuration: 25 * 60 * 1000
        property int breakDuration: 5 * 60 * 1000
        readonly property string phase: session.activePhase
        readonly property string runState: session.status
        readonly property int remainingMs: session.left
        readonly property bool notificationVisible: toast.visible
        readonly property string displayTime: {
            const seconds = Math.ceil(remainingMs / 1000)
            return String(Math.floor(seconds / 60)).padStart(2, "0") + ":" + String(seconds % 60).padStart(2, "0")
        }
        function focusPrimary() { pomoPrimary.forceActiveFocus() }
        signal phaseFinished(string phase)

        spacing: 5
        Layout.fillWidth: true

        QtObject {
            id: session
            property string activePhase: "focus"
            property string status: "ready"
            property real deadline: 0
            property int left: pomo.duration(activePhase)
            property bool finishedPhase: false
            property bool initializing: true
        }

        function duration(value: string): int {
            return Math.max(1, value === "focus" ? focusDuration : breakDuration)
        }

        function phaseLabel(value: string): string {
            return value === "focus" ? "Работа" : "Перерыв"
        }

        function replacePhase(next: string) {
            alarm.stop()
            session.status = "ready"
            session.deadline = 0
            session.activePhase = next
            session.left = duration(next)
        }

        function setVisibleTime(now: real) {
            if (session.status !== "running")
                return
            const remaining = Math.max(0, session.deadline - now)
            if (remaining > 0) {
                session.left = remaining
                return
            }
            // Cancel the current alarm and advance state BEFORE any external signal.
            // The UI tick, alarm and resume event can arrive back-to-back.
            const completed = session.activePhase
            replacePhase(completed === "focus" ? "break" : "focus")
            session.finishedPhase = true
            toast.showFor(completed)
            phaseFinished(completed)
        }

        function startOrPause() {
            if (session.status === "running") {
                const now = Date.now()
                if (now >= session.deadline) {
                    setVisibleTime(now)
                    return
                }
                alarm.stop()
                session.left = Math.max(1, session.deadline - now)
                session.deadline = 0
                session.status = "paused"
                return
            }
            if (toast.visible)
                toast.hide()
            session.finishedPhase = false
            const remaining = session.status === "ready" ? duration(session.activePhase) : session.left
            session.left = Math.max(1, remaining)
            session.deadline = Date.now() + session.left
            session.status = "running"
            scheduleAlarm()
        }

        function scheduleAlarm() {
            if (session.status !== "running")
                return
            alarm.interval = Math.max(1, Math.min(5000, session.deadline - Date.now()))
            alarm.restart()
        }

        function skipPhase() {
            toast.hide()
            session.finishedPhase = false
            replacePhase(session.activePhase === "focus" ? "break" : "focus")
        }

        function resetSession() {
            toast.hide()
            session.finishedPhase = false
            replacePhase("focus")
        }

        // Protect real-time expiration from stale UI after panel reopens or app resumes.
        onPanelVisibleChanged: if (panelVisible && !session.initializing) setVisibleTime(Date.now())
        onFocusDurationChanged: if (!session.initializing && session.status === "ready" && phase === "focus") session.left = duration(phase)
        onBreakDurationChanged: if (!session.initializing && session.status === "ready" && phase === "break") session.left = duration(phase)
        Component.onCompleted: {
            session.initializing = false
            session.left = duration(phase)
        }

        Connections {
            target: Qt.application
            function onStateChanged() {
                if (Qt.application.state === Qt.ApplicationActive && session.status === "running") {
                    pomo.setVisibleTime(Date.now())
                    pomo.scheduleAlarm()
                }
            }
        }

        Timer {
            id: alarm
            repeat: false
            onTriggered: {
                pomo.setVisibleTime(Date.now())
                // Recheck absolute time after clock changes or system sleep; a short wake cannot finish the stage early.
                if (session.status === "running")
                    pomo.scheduleAlarm()
            }
        }

        Timer {
            interval: 200
            repeat: true
            running: session.status === "running" && Qt.application.state !== Qt.ApplicationSuspended
            onTriggered: pomo.setVisibleTime(Date.now())
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: 6

            Text {
                Layout.fillWidth: true
                text: "Помодоро"
                color: pomo.textColor
                font: pomo.titleFont
                elide: Text.ElideRight
            }

            Text {
                text: pomo.displayTime
                color: pomo.runState === "running" ? pomo.accentColor : pomo.textColor
                font: pomo.titleFont
                Accessible.name: "Осталось: " + text
            }
        }

        Text {
            Layout.fillWidth: true
            text: pomo.phaseLabel(pomo.phase) + (pomo.runState === "paused" ? " · Пауза"
                  : session.finishedPhase ? " · Готов к старту" : "")
            color: pomo.secondaryColor
            font: pomo.bodyFont
            wrapMode: Text.Wrap
        }


        GridLayout {
            Layout.fillWidth: true
            columns: width >= 239 ? 3 : width >= 135 ? 2 : 1
            columnSpacing: 5
            rowSpacing: 5
            PomodoroActionButton {
                styleHost: pomo
                id: pomoPrimary
                objectName: "pomodoro-primary"
                primary: true
                text: pomo.runState === "running" ? "Пауза" : pomo.runState === "paused" ? "Продолжить" : "Старт"
                onClicked: pomo.startOrPause()
            }
            PomodoroActionButton {
                styleHost: pomo
                objectName: "pomodoro-skip"
                text: "Пропустить"
                onClicked: pomo.skipPhase()
            }
            PomodoroActionButton {
                styleHost: pomo
                objectName: "pomodoro-reset"
                text: "Сброс"
                enabled: pomo.runState !== "ready" || pomo.phase !== "focus"
                onClicked: pomo.resetSession()
            }
        }

        Window {
            id: toast

            property string completedPhase: "focus"
            readonly property var usable: screen && screen.availableGeometry ? screen.availableGeometry
                 : Qt.rect(screen ? screen.virtualX : 0, screen ? screen.virtualY : 0,
                     screen ? screen.width : 640, screen ? screen.height : 480)
            visible: false
            transientParent: null
            width: Math.max(96, Math.min(usable.width - 24, 285))
            height: toastText.implicitHeight + 28
            x: usable.x + usable.width - width - 12
            y: pomo.barEdge === "bottom" ? usable.y + usable.height - height - 44 : usable.y + 44
            color: "transparent"
            flags: Qt.Tool | Qt.FramelessWindowHint | Qt.WindowStaysOnTopHint |
                   Qt.WindowDoesNotAcceptFocus | Qt.WindowTransparentForInput

            function showFor(done: string) {
                if (pomo.hostScreen)
                    screen = pomo.hostScreen
                completedPhase = done
                show()
                hideToast.restart()
            }

            Timer {
                id: hideToast
                interval: 6000
                onTriggered: toast.hide()
            }

            Rectangle {
                anchors.fill: parent
                radius: pomo.theme.popup.radius
                color: pomo.theme.colors.card
                border.color: Qt.alpha(pomo.secondaryColor, 0.35)
                border.width: 1
                ColumnLayout {
                    id: toastText
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.leftMargin: 14
                    anchors.rightMargin: 14
                    spacing: 4
                    Text {
                        Layout.fillWidth: true
                        text: toast.completedPhase === "focus" ? "Работа завершена" : "Перерыв завершён"
                        color: pomo.textColor
                        font: pomo.titleFont
                        wrapMode: Text.Wrap
                    }
                    Text {
                        Layout.fillWidth: true
                        text: toast.completedPhase === "focus" ? "Когда будешь готов, начни перерыв."
                            : "Следующий этап: работа."
                        color: pomo.secondaryColor
                        font: pomo.bodyFont
                        wrapMode: Text.Wrap
                    }
                }
            }
        }
    }


    component ControlCenterRoutes: Item {
        id: routes
        visible: false
        property string meteredStatus: ""
        property string meteredToken: ""
        property bool meteredOn: false
        readonly property bool meteredBusy: meteredHelper.running
        readonly property string costSubtitle: meteredStatus === "ok" ? (meteredOn ? "Вкл." : "Выкл.")
            : meteredStatus === "not-wifi" ? "Только для Wi-Fi"
            : meteredBusy || !meteredStatus ? "Проверка…" : "Не подтверждено"
        property bool windowsAnimations: false
        property bool motionKnown: false
        signal motionResolved()
        Component.onCompleted: checkMotion()

        function resolveMotion(enabled) {
            windowsAnimations = enabled
            motionKnown = true
            motionResolved()
        }
        property string feedback: ""
        property var urlLauncher: url => Qt.openUrlExternally(url)
        signal opening()
        readonly property string windowsHelper: localPath(Qt.resolvedUrl("ControlCenterWindows.exe"))

        function localPath(url: url): string {
            const local = /^file:\/\/\/([a-zA-Z]:\/[^?#]+)$/.exec(String(url))
            if (!local) return ""
            try { return decodeURIComponent(local[1]).replace(/\//g, "\\") }
            catch (_) { return "" }
        }

        function openRoute(action: string) {
            feedback = ""
            if (action === "wifi") {
                if (urlLauncher("ms-availablenetworks:")) opening()
                else feedback = "Не удалось открыть список сетей. В Windows нажми Win+A."
            } else if (action === "screenshot") {
                if (urlLauncher("ms-screenclip:")) opening()
                else openSnipping()
            }
        }

        function readMetered() {
            if (meteredHelper.running) return
            runMetered("read")
        }

        function toggleMetered() {
            if (meteredHelper.running || meteredStatus !== "ok" || !/^[A-F0-9]{64}$/.test(meteredToken)) return
            runMetered(meteredOn ? "unmetered" : "metered")
        }

        function runMetered(action: string) {
            if (!windowsHelper || !FileStore.exists(windowsHelper)) {
                meteredStatus = "unavailable"
                return
            }
            if (action !== "read") feedback = ""
            meteredHelper.isWrite = action !== "read"
            meteredHelper.replySeen = false
            meteredHelper.command = meteredHelper.isWrite ? [windowsHelper, "network-cost", action, meteredToken]
                : [windowsHelper, "network-cost", "read"]
            meteredHelper.run()
        }

        Process {
            id: meteredHelper
            objectName: "quickMeteredHelper"
            property bool isWrite: false
            property bool replySeen: false
            active: false
            timeout: 4800
            format: "jsonLines"
            onReceived: value => {
                replySeen = true
                const status = value?.status
                const ok = status === "ok" && typeof value.metered === "boolean"
                    && /^[A-F0-9]{64}$/.test(String(value.token ?? ""))
                routes.meteredStatus = ok ? "ok" : status === "not-wifi" ? "not-wifi" : "unavailable"
                routes.meteredToken = ok ? value.token : ""
                if (ok) routes.meteredOn = value.metered
                if (isWrite && !ok)
                    routes.feedback = status === "denied" ? "Windows не разрешила изменить лимит для этой сети."
                        : "Не удалось подтвердить изменение сети. Проверь подключение."
            }
            onFinished: if (!replySeen) routes.meteredStatus = "unavailable"
            onFailed: {
                routes.meteredStatus = "unavailable"
                if (isWrite) routes.feedback = "Не удалось проверить режим сети."
            }
        }

        function checkMotion() {
            if (!windowsHelper || !FileStore.exists(windowsHelper)) { resolveMotion(false); return }
            if (motionCheck.running) return
            // Respect the previous result while refreshing, and start disabled before any result.
            motionCheck.accepted = false
            motionCheck.command = [windowsHelper, "motion"]
            motionCheck.run()
        }

        function openSnipping() {
            if (!windowsHelper || !FileStore.exists(windowsHelper) || snipping.running) {
                feedback = "Не удалось открыть «Ножницы» Windows."
                return
            }
            snipping.opened = false
            snipping.command = [windowsHelper, "snipping"]
            snipping.run()
        }

        Process {
            id: motionCheck
            property bool accepted: false
            active: false
            format: "jsonLines"
            timeout: 2200
            onReceived: value => {
                accepted = value?.status === "ok"
                if (accepted) routes.resolveMotion(value.animationsEnabled === true)
            }
            onFinished: if (!accepted) routes.resolveMotion(false)
            onFailed: routes.resolveMotion(false)
        }
        Process {
            id: snipping
            property bool opened: false
            active: false
            format: "jsonLines"
            timeout: 3200
            onReceived: value => {
                opened = value?.status === "opened"
                if (opened) routes.opening()
            }
            onFinished: if (!opened) routes.feedback = "Не удалось открыть «Ножницы» Windows."
            onFailed: routes.feedback = "Не удалось открыть «Ножницы» Windows."
        }
    }

    // The hold belongs to this widget instance, not to its transient control-center window.
    readonly property string displayHoldPath: {
        const local = /^file:\/\/\/([a-zA-Z]:\/[^?#]+)$/.exec(String(Qt.resolvedUrl("KeepDisplayLit.exe")))
        if (!local) return ""
        try { return decodeURIComponent(local[1]).replace(/\//g, "\\") }
        catch (_) { return "" }
    }
    readonly property string displayHoldIntentPath: Environment.value("LOCALAPPDATA") + "/YASB/display-hold-intent.txt"
    Component.onCompleted: Qt.callLater(() => {
        if (FileStore.exists(center.displayHoldIntentPath)
                && String(FileStore.read(center.displayHoldIntentPath)).trim() === "1")
            center.startDisplayHold()
    })

    property bool displayHoldAvailable: false
    property string displayHoldState: "off"
    property string displayHoldToken: ""
    property string displayHoldError: ""
    readonly property bool displayHoldWorking: displayHoldToken !== ""
    readonly property string displayHoldSubtitle: {
        if (displayHoldState === "starting") return "Включение…"
        if (displayHoldState === "stopping") return "Выключение…"
        if (displayHoldState !== "active") return displayHoldAvailable ? "Выключено" : "Недоступно"
        return "Включено до отмены"
    }

    function refreshDisplayHold() {
        displayHoldAvailable = !!displayHoldPath && FileStore.exists(displayHoldPath)
    }

    function clearDisplayHold(error: string) {
        displayHoldToken = ""
        displayHoldState = "off"
        displayHoldStartTimeout.stop()
        displayHoldStopTimeout.stop()
        displayHoldError = error
    }

    function startDisplayHold() {
        if (displayHoldWorking || displaySession.running || displayStopper.running) return
        refreshDisplayHold()
        if (!displayHoldAvailable) {
            displayHoldError = "Модуль удержания экрана недоступен."
            return
        }
        displayHoldError = ""
        displayHoldToken = Date.now().toString(36)
            + Math.floor(Math.random() * 4294967296).toString(36).padStart(7, "0")
            + Math.floor(Math.random() * 4294967296).toString(36).padStart(7, "0")
        displayHoldState = "starting"
        displaySession.command = [displayHoldPath, "session", "0", displayHoldToken]
        displayHoldStartTimeout.restart()
        displaySession.run()
    }

    function toggleDisplayHold() {
        if (displayHoldWorking) stopDisplayHold()
        else startDisplayHold()
    }

    function stopDisplayHold() {
        if (!displayHoldWorking || displayHoldState === "stopping") return
        displayHoldState = "stopping"
        FileStore.write(displayHoldIntentPath, "0")
        displayHoldStartTimeout.stop()
        displayHoldStopTimeout.restart()
        // If start is still in progress, wait for the active acknowledgement before signaling its event.
        if (displaySession.acknowledged)
            signalDisplayHoldStop()
    }

    function signalDisplayHoldStop() {
        if (!displayHoldWorking || displayStopper.running || !displayHoldPath) return
        displayStopper.command = [displayHoldPath, "stop", displayHoldToken]
        displayStopper.run()
    }

    function displayHoldReply(reply: var) {
        if (!displayHoldWorking || !reply) return
        if (reply.status === "active") {
            displayHoldStartTimeout.stop()
            displaySession.acknowledged = true
            if (displayHoldState === "stopping") signalDisplayHoldStop()
            else {
                displayHoldState = "active"
                FileStore.write(displayHoldIntentPath, "1")
            }
        } else if (reply.status === "stopped") {
            clearDisplayHold("")
        } else if (reply.status === "error") {
            const reason = String(reply.reason ?? "")
            clearDisplayHold(reason === "busy" || reason === "already-active"
                ? "Другая сессия уже удерживает экран."
                : "Windows не удалось удержать экран включённым.")
        }
    }

    Process {
        id: displaySession
        property bool acknowledged: false
        active: false
        timeout: 0
        encoding: "utf-8"
        format: "jsonLines"
        onReceived: data => center.displayHoldReply(data)
        onFinished: {
            acknowledged = false
            if (center.displayHoldWorking)
                center.clearDisplayHold(center.displayHoldState === "stopping" ? "" : "Сессия удержания экрана завершилась.")
        }
        onFailed: {
            acknowledged = false
            if (center.displayHoldWorking) center.clearDisplayHold("Не удалось запустить удержание экрана.")
        }
    }

    Process {
        id: displayStopper
        active: false
        timeout: 1800
    }

    Timer {
        id: displayHoldStartTimeout
        interval: 4200
        onTriggered: {
            if (center.displayHoldState !== "starting") return
            center.clearDisplayHold("Модуль удержания экрана не ответил.")
            if (displaySession.running) displaySession.kill()
        }
    }

    Timer {
        id: displayHoldStopTimeout
        interval: 2400
        onTriggered: {
            if (center.displayHoldState !== "stopping") return
            center.clearDisplayHold("")
            if (displaySession.running) displaySession.kill()
        }
    }



    // Ordinary timer state lives with the widget, independent of display hold and the panel.
    readonly property int timerMaximumSeconds: 43200
    property int timerPreset: 1
    property int timerMinutes: 1
    property int timerSeconds: 0
    property string timerPhase: "off"
    property double timerDeadline: 0
    property double timerRemaining: 60000
    property bool timerToastVisible: false
    readonly property bool timerRunning: timerPhase === "running"
    readonly property bool timerChipVisible: timerRunning && Qt.application.state !== Qt.ApplicationSuspended
    function placeOrdinaryTimer() {
        ordinaryWindow.place(center, edge, settings.popupGap, "center")
    }
    function openOrdinaryTimer() {
        updateOrdinaryTime()
        Shared.PopupCoordinator.request("control-center.timer", ordinaryWindow, {
            open: target => {
                placeOrdinaryTimer()
                target.open()
            }
        })
    }
    readonly property int timerConfigured: timerPreset > 0 ? timerPreset * 60
        : Math.min(timerMaximumSeconds, Math.max(0, timerMinutes * 60 + timerSeconds))
    readonly property string timerClockText: {
        const s = Math.max(0, Math.ceil(timerRemaining / 1000))
        const h = Math.floor(s / 3600)
        const m = Math.floor(s / 60) % 60
        const sec = String(s % 60).padStart(2, "0")
        return h > 0 ? h + ":" + String(m).padStart(2, "0") + ":" + sec : m + ":" + sec
    }

    function chooseTimerPreset(minutes: int) {
        if (timerRunning || ![-1, 1, 3, 5, 10].includes(minutes)) return
        timerPreset = minutes
        resetOrdinaryTimer()
    }

    function changeTimerTime(minutes: int, seconds: int) {
        if (timerRunning) return
        timerMinutes = Math.max(0, Math.min(720, minutes))
        timerSeconds = timerMinutes === 720 ? 0 : Math.max(0, Math.min(59, seconds))
        resetOrdinaryTimer()
    }

    function armOrdinaryDeadline() {
        if (!timerRunning || !timerDeadline) return
        ordinaryDeadline.interval = Math.max(1, Math.min(43200000, Math.ceil(timerDeadline - Date.now())))
        ordinaryDeadline.restart()
    }

    function updateOrdinaryTime() {
        if (!timerRunning) return
        const remaining = timerDeadline - Date.now()
        if (remaining > 0) {
            timerRemaining = remaining
            return
        }
        // Change phase before showing anything: alarm, resume, and panel tick can arrive together.
        timerDeadline = 0
        timerPhase = "done"
        timerRemaining = 0
        ordinaryDeadline.stop()
        timerToastVisible = true
        ordinaryToastTimeout.restart()
    }

    function startOrdinaryTimer() {
        if (timerRunning) return
        const span = timerPhase === "paused" && timerRemaining > 0
            ? timerRemaining : timerConfigured * 1000
        if (span <= 0 || span > 43200000) return
        timerToastVisible = false
        ordinaryToastTimeout.stop()
        timerRemaining = span
        timerDeadline = Date.now() + span
        timerPhase = "running"
        armOrdinaryDeadline()
    }

    function stopOrdinaryTimer() {
        if (!timerRunning) return
        updateOrdinaryTime()
        if (!timerRunning) return
        ordinaryDeadline.stop()
        timerDeadline = 0
        timerPhase = "paused"
    }

    function resetOrdinaryTimer() {
        ordinaryDeadline.stop()
        ordinaryToastTimeout.stop()
        timerToastVisible = false
        timerDeadline = 0
        timerRemaining = timerConfigured * 1000
        timerPhase = "off"
    }

    Timer {
        id: ordinaryDeadline
        repeat: false
        onTriggered: {
            center.updateOrdinaryTime()
            if (center.timerRunning) center.armOrdinaryDeadline()
        }
    }
    Timer {
        id: ordinaryReadoutTick
        interval: 1000
        running: center.timerChipVisible
        repeat: true
        onTriggered: center.updateOrdinaryTime()
    }
    Timer {
        id: ordinaryToastTimeout
        interval: 6500
        onTriggered: center.timerToastVisible = false
    }
    Connections {
        target: Qt.application
        enabled: center.timerRunning
        function onStateChanged() { center.updateOrdinaryTime() }
    }

    function placePomoWindow() { pomoWindow.place(center, edge, settings.popupGap, "center") }
    function openPomoWindow() {
        pomodoroCard.setVisibleTime(Date.now())
        Shared.PopupCoordinator.request("control-center.pomodoro", pomoWindow, {
            open: target => { center.placePomoWindow(); target.open() }
        })
    }
    readonly property bool pomoChipVisible: pomodoroCard.runState === "running" && Qt.application.state !== Qt.ApplicationSuspended

    BackdropPopup {
        id: pomoWindow
        objectName: "pomodoroWindow"
        title: "Помодоро"
        property real reveal: 0
        anchor: center
        theme: center.theme
        font: center.settings.popupFont
        width: Math.min(320, Math.max(240, center.Screen.desktopAvailableWidth - 18))
        height: pomoWindowContent.implicitHeight + 24
        backdropItem: pomoWindowSurface
        enter: NumberAnimation { target: pomoWindow; property: "reveal"; to: 1; duration: center.shadeMotion ? center.settings.popupOpenDuration : 0; easing.type: Easing.OutCubic }
        exit: NumberAnimation { target: pomoWindow; property: "reveal"; to: 0; duration: center.shadeMotion ? center.settings.popupCloseDuration : 0; easing.type: Easing.InCubic }
        onVisibleChanged: {
            if (!visible) reveal = 0
            else {
                pomodoroCard.setVisibleTime(Date.now())
                Qt.callLater(() => { if (pomoWindow.visible) pomodoroCard.focusPrimary() })
            }
        }
        onHeightChanged: if (visible) center.placePomoWindow()

        Rectangle {
            id: pomoWindowSurface
            anchors.fill: parent
            radius: center.settings.popupRadius
            color: center.settings.popupColor
            border.width: 1
            border.color: center.settings.popupBorderColor
            opacity: pomoWindow.reveal
            palette.active.accent: center.settings.accentColor
            palette.inactive.accent: center.settings.accentColor

            ColumnLayout {
                id: pomoWindowContent
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.margins: 12
                spacing: 6
                ToolButton {
                    Layout.alignment: Qt.AlignRight
                    objectName: "pomodoroClose"
                    text: "×"
                    Accessible.name: "Закрыть Помодоро"
                    onClicked: pomoWindow.close()
                }
                PomodoroCard {
                    id: pomodoroCard
                    theme: center.theme
                    textColor: center.settings.popupTextColor
                    secondaryColor: center.settings.popupSecondaryTextColor
                    accentColor: center.settings.accentColor
                    titleFont: center.settings.popupTitleFont
                    bodyFont: center.settings.popupFont
                    smallFont: center.settings.popupSmallFont
                    objectName: "pomodoroSession"
                    Layout.fillWidth: true
                    panelVisible: pomoWindow.visible
                    barEdge: center.edge
                    hostScreen: center.Window.window?.screen ?? (Qt.application.screens[0] || null)
                }
            }
        }
    }

    BackdropPopup {
        id: ordinaryWindow
        objectName: "ordinaryTimerWindow"
        title: "Таймер"
        property real reveal: 0
        anchor: center
        theme: center.theme
        font: center.settings.popupFont
        width: Math.min(320, Math.max(240, center.Screen.desktopAvailableWidth - 18))
        height: ordinaryWindowContent.implicitHeight + 24
        backdropItem: ordinaryWindowSurface
        enter: NumberAnimation { target: ordinaryWindow; property: "reveal"; to: 1; duration: center.shadeMotion ? center.settings.popupOpenDuration : 0; easing.type: Easing.OutCubic }
        exit: NumberAnimation { target: ordinaryWindow; property: "reveal"; to: 0; duration: center.shadeMotion ? center.settings.popupCloseDuration : 0; easing.type: Easing.InCubic }
        onVisibleChanged: {
            if (!visible) reveal = 0
            else {
                center.updateOrdinaryTime()
                Qt.callLater(() => { if (ordinaryWindow.visible) ordinaryAction.forceActiveFocus() })
            }
        }
        onHeightChanged: if (visible) center.placeOrdinaryTimer()

        Rectangle {
            id: ordinaryWindowSurface
            anchors.fill: parent
            radius: center.settings.popupRadius
            color: center.settings.popupColor
            border.width: 1
            border.color: center.settings.popupBorderColor
            opacity: ordinaryWindow.reveal
            palette.active.accent: center.settings.accentColor
            palette.inactive.accent: center.settings.accentColor

            ColumnLayout {
                id: ordinaryWindowContent
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.margins: 12
                spacing: 8
                RowLayout {
                    Layout.fillWidth: true
                    Label {
                        Layout.fillWidth: true
                        text: "Таймер"
                        font: center.settings.popupTitleFont
                        color: center.settings.popupTextColor
                    }
                    ToolButton {
                        objectName: "ordinaryTimerClose"
                        text: "×"
                        Accessible.name: "Закрыть таймер"
                        onClicked: ordinaryWindow.close()
                    }
                }
                Label {
                    Layout.fillWidth: true
                    horizontalAlignment: Text.AlignHCenter
                    objectName: "ordinaryTimerWindowReadout"
                    text: center.timerClockText
                    font.pixelSize: 28
                    font.family: center.settings.popupFont.family
                    color: center.timerRunning ? center.settings.accentColor : center.settings.popupTextColor
                }
                Label {
                    visible: center.timerPhase === "done" || center.timerPhase === "paused"
                    Layout.fillWidth: true
                    horizontalAlignment: Text.AlignHCenter
                    text: center.timerPhase === "done" ? "Время вышло" : "Пауза"
                    font: center.settings.popupSmallFont
                    color: center.settings.popupSecondaryTextColor
                }
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 4
                    Repeater {
                        model: [1, 3, 5, 10, -1]
                        delegate: Button {
                            required property int modelData
                            readonly property int preset: modelData
                            Layout.fillWidth: true
                            text: preset > 0 ? String(preset) : "Своё"
                            Accessible.name: preset > 0 ? preset + " мин." : "Своё время"
                            highlighted: center.timerPreset === preset
                            enabled: !center.timerRunning
                            onClicked: center.chooseTimerPreset(preset)
                            Keys.onReturnPressed: event => { if (!event.isAutoRepeat && enabled) center.chooseTimerPreset(preset) }
                        }
                    }
                }
                RowLayout {
                    visible: center.timerPreset === -1
                    Layout.fillWidth: true
                    spacing: 4
                    SpinBox {
                        objectName: "ordinaryTimerMinutes"
                        Layout.fillWidth: true
                        from: 0; to: 720
                        value: center.timerMinutes
                        editable: true
                        enabled: !center.timerRunning
                        Accessible.name: "Минуты таймера"
                        onValueModified: center.changeTimerTime(value, center.timerSeconds)
                    }
                    Label { text: "мин"; color: center.settings.popupSecondaryTextColor }
                    SpinBox {
                        objectName: "ordinaryTimerSeconds"
                        Layout.fillWidth: true
                        from: 0; to: 59
                        value: center.timerSeconds
                        editable: true
                        enabled: !center.timerRunning && center.timerMinutes < 720
                        Accessible.name: "Секунды таймера"
                        onValueModified: center.changeTimerTime(center.timerMinutes, value)
                    }
                    Label { text: "с"; color: center.settings.popupSecondaryTextColor }
                }
                RowLayout {
                    Layout.fillWidth: true
                    Button {
                        id: ordinaryAction
                        objectName: "ordinaryTimerAction"
                        Layout.fillWidth: true
                        focusPolicy: Qt.StrongFocus
                        text: center.timerRunning ? "Остановить" : center.timerPhase === "paused" ? "Продолжить" : "Запустить"
                        enabled: center.timerRunning || center.timerConfigured > 0
                        function activate() {
                            if (center.timerRunning) center.stopOrdinaryTimer()
                            else center.startOrdinaryTimer()
                        }
                        onClicked: activate()
                        Keys.onReturnPressed: event => { if (!event.isAutoRepeat && enabled) activate() }
                    }
                    Button {
                        text: "Сбросить"
                        objectName: "ordinaryTimerReset"
                        focusPolicy: Qt.StrongFocus
                        enabled: center.timerPhase !== "off"
                        onClicked: center.resetOrdinaryTimer()
                        Keys.onReturnPressed: event => { if (!event.isAutoRepeat && enabled) center.resetOrdinaryTimer() }
                    }
                }
            }
        }
    }

    Window {
        id: ordinaryToast
        objectName: "controlCenterTimerToast"
        transientParent: null
        flags: Qt.Tool | Qt.FramelessWindowHint | Qt.WindowStaysOnTopHint | Qt.WindowDoesNotAcceptFocus
            | Qt.WindowTransparentForInput | Qt.NoDropShadowWindowHint
        modality: Qt.NonModal
        screen: center.Window.window?.screen ?? (Qt.application.screens[0] || null)
        width: Math.min(275, Math.max(170, center.Screen.desktopAvailableWidth - 32))
        height: 67
        x: center.Screen.virtualX + center.Screen.width - width - 16
        y: center.edge === "bottom" ? center.Screen.virtualY + 16
            : center.Screen.virtualY + Math.max(16, center.Screen.desktopAvailableHeight - height - 18)
        color: "transparent"
        title: "Таймер"
        visible: center.timerToastVisible
        Rectangle {
            anchors.fill: parent
            radius: center.theme.popup.radius
            color: center.settings.popupColor
            border.color: center.settings.popupBorderColor
            Column {
                anchors.left: parent.left
                anchors.leftMargin: 12
                anchors.verticalCenter: parent.verticalCenter
                spacing: 3
                Text {
                    text: "Таймер"
                    font: center.settings.popupTitleFont
                    color: center.settings.popupSecondaryTextColor
                }
                Text {
                    text: "Время вышло"
                    font: center.settings.popupFont
                    color: center.settings.popupTextColor
                }
            }
        }
    }


    Component.onDestruction: {
        if (displayHoldWorking) signalDisplayHoldStop()
        timerToastVisible = false
        popup.hide()
        ordinaryWindow.hide()
        btWindow.hide()
    }

    NetworkConnections { id: network }
    BluetoothMonitor {
        id: bluetooth
        watching: popup.visible
        onStatusChanged: Qt.callLater(center.syncBluetooth)
    }
    property var discovered: []
    property string scanError: ""
    readonly property bool scanning: bluetooth.busy || discovery.running
    function scanNearby() {
        if (scanning || !bluetooth.radioOn) return
        scanError = ""
        discovered = []
        bluetooth.scan()
        discovery.run()
    }
    Process {
        id: discovery
        active: false
        timeout: 18000
        encoding: "utf-8"
        command: [Environment.value("SystemRoot") + "/System32/WindowsPowerShell/v1.0/powershell.exe",
            "-NoProfile", "-NonInteractive", "-ExecutionPolicy", "Bypass", "-File",
            decodeURIComponent(String(Qt.resolvedUrl("Discover.ps1")).substring(8))]
        onFinished: code => {
            if (!bluetooth.radioOn || !popup.visible) return
            try { center.discovered = JSON.parse(String(output)).names }
            catch (e) { center.scanError = "Windows не удалось завершить поиск." }
        }
        onFailed: center.scanError = "Windows не удалось запустить поиск."
    }
    function syncBluetooth() {
        if (!popup.visible || !bluetooth.radioOn || popup.closing) {
            btWindow.hide()
            discovered = []
            scanError = ""
            if (discovery.running) discovery.kill()
            return
        }
        placePopup()
        if (!btWindow.visible) {
            btWindow.open()
            btWindow.windowWidth = btWindow.width
            popup.windowWidth = popup.width
        }
    }
    Shared.AnimatedPopup {
        id: btWindow
        title: "Bluetooth"
        anchor: center
        theme: center.theme
        font: center.settings.popupFont
        surfaceItem: btSurface
        width: Math.min(332, center.Screen.width - 16)
        height: devicesPanel.implicitHeight + 24
        x: center.bluetoothBeside ? popup.x + popup.width + center.bluetoothGap : popup.x + popup.width - width
        y: {
            const target = center.bluetoothBeside
                ? (center.edge === "bottom" ? popup.y + popup.height - height : popup.y)
                : (center.edge === "bottom" ? popup.y - height - center.bluetoothGap : popup.y + popup.height + center.bluetoothGap)
            const screen = center.Screen
            return Math.max(screen.virtualY + 8, Math.min(target, screen.virtualY + screen.desktopAvailableHeight - height - 8))
        }
        pinned: popup.window.active || popup.opening
        onVisibleChanged: {
            if (!visible && popup.visible && bluetooth.radioOn && !popup.closing) popup.close()
        }
        Rectangle {
            id: btSurface
            anchors.fill: parent
            color: center.settings.popupColor
            radius: center.settings.popupRadius
            border.color: center.settings.popupBorderColor
            Column {
                id: devicesPanel
                x: 12
                y: 12
                width: parent.width - 24
                spacing: 8
                RowLayout {
                    width: parent.width
                    Text {
                        Layout.fillWidth: true
                        text: "Bluetooth"
                        font: center.settings.popupTitleFont
                        color: center.settings.popupTextColor
                    }
                    Button {
                        text: center.scanning ? "Поиск…" : "Поиск"
                        enabled: !center.scanning
                        onClicked: { nearbyGroup.showDevices(); center.scanNearby() }
                    }
                }
                DeviceGroup { heading: "Подключено"; category: 0 }
                DeviceGroup { id: nearbyGroup; heading: "Поблизости"; category: 1 }
                DeviceGroup { heading: "Ранее подключённые"; category: 2 }
                Text {
                    width: parent.width
                    wrapMode: Text.Wrap
                    text: center.scanError || (bluetooth.error ? "Ошибка Bluetooth в Windows" : "")
                    visible: text.length > 0
                    color: center.settings.errorColor
                }
            }
        }
    }
    Process {
        id: dropLink
        property string address: ""
        active: false
        timeout: 12000
        function disconnectAddress(value: string) {
            if (running) return
            center.scanError = ""
            address = value
            command = [Environment.value("SystemRoot") + "/System32/WindowsPowerShell/v1.0/powershell.exe",
                "-NoProfile", "-NonInteractive", "-ExecutionPolicy", "Bypass", "-File",
                decodeURIComponent(String(Qt.resolvedUrl("Disconnect.ps1")).substring(8)), value]
            run()
        }
        onFinished: code => {
            if (code !== 0) center.scanError = "Windows не удалось отключить устройство."
            address = ""
        }
        onFailed: {
            center.scanError = "Не удалось отключить устройство."
            address = ""
        }
    }
    component DeviceLine: RowLayout {
        id: device
        required property string name
        property string targetAddress: ""
        property bool online: false
        property bool paired: false
        property bool direct: false
        property int level: -1
        width: parent.width - 8
        height: 40
        spacing: 6
        Text {
            Layout.fillWidth: true
            textFormat: Text.PlainText
            text: device.name || device.targetAddress
            elide: Text.ElideRight
            color: center.settings.popupTextColor
            font: center.settings.popupFont
            ToolTip.visible: overName.hovered
            ToolTip.text: text
            HoverHandler { id: overName }
        }
        Text {
            visible: device.online && device.level > 0 && device.level <= 100
            Layout.rightMargin: 10
            text: visible ? device.level + "%" : ""
            color: center.settings.popupSecondaryTextColor
            font: center.settings.popupSmallFont
        }
        Button {
            readonly property bool pending: device.targetAddress !== "" && (bluetooth.pending === device.targetAddress || dropLink.address === device.targetAddress)
            text: pending ? (device.online ? "Отключение…" : "Подключение…")
                : device.online ? "Отключить" : !device.paired ? "Сопряжение" : device.direct ? "Подключить" : "Управление"
            enabled: !pending && !dropLink.running && bluetooth.pending === ""
            font: center.settings.popupSmallFont
            Accessible.name: text + " " + device.name
            onClicked: {
                if (device.online) {
                    if (device.direct) bluetooth.disconnectDevice(device.targetAddress)
                    else dropLink.disconnectAddress(device.targetAddress)
                } else if (device.paired && device.direct) bluetooth.connectDevice(device.targetAddress)
                else center.openUrl("ms-settings:bluetooth")
            }
        }
    }
    component DeviceGroup: Column {
        id: group
        required property string heading
        required property int category
        readonly property bool expanded: header.checked
        function showDevices() { header.checked = true }
        readonly property var nativeNames: {
            const list = []
            for (let i = 0; i < nativeDevices.count; ++i) {
                const item = nativeDevices.itemAt(i)
                if (item) list.push(item.name.toLowerCase())
            }
            return list
        }
        width: parent.width
        spacing: 4
        Button {
            id: header
            width: parent.width
            checkable: true
            checked: group.category === 0
            onClicked: if (checked && group.category === 1 ) center.scanNearby()
            text: (checked ? "▾  " : "▸  ") + group.heading
            contentItem: Text {
                text: header.text
                color: center.settings.popupTextColor
                font: center.settings.popupTitleFont
                verticalAlignment: Text.AlignVCenter
            }
            background: Rectangle {
                radius: 7
                color: header.hovered ? center.settings.controlHoverColor : center.settings.controlColor
                implicitHeight: 34
            }
        }
        Flickable {
            width: parent.width
            visible: header.checked
            height: Math.min(120, rows.implicitHeight)
            clip: true
            contentHeight: rows.implicitHeight
            boundsBehavior: Flickable.StopAtBounds
            ScrollBar.vertical: ScrollBar {}
            Column {
                id: rows
                width: parent.width
                Column {
                    id: names
                    width: parent.width
                    Repeater {
                        id: nativeDevices
                        model: btWindow.visible && header.checked
                            ? (group.category === 1 ? bluetooth.nearby : bluetooth.devices) : null
                        delegate: DeviceLine {
                            required property bool connected
                            required property int battery
                            required property bool known
                            required property bool canConnect
                            required property string address
                            targetAddress: address
                            online: connected
                            level: battery
                            paired: known
                            direct: canConnect
                            visible: group.category === 0 ? connected : !connected
                        }
                    }
                    Repeater {
                        model: btWindow.visible && header.checked && group.category === 1 ? center.discovered : []
                        delegate: DeviceLine {
                            required property string modelData
                            name: modelData
                            visible: !group.nativeNames.includes(modelData.toLowerCase())
                        }
                    }
                }
                Text {
                    visible: names.implicitHeight === 0
                    text: center.scanning ? "Поиск…" : ["Нет подключённых устройств", "Поблизости нет устройств", "Нет сохранённых устройств"][group.category]
                    color: center.settings.popupSecondaryTextColor
                    font: center.settings.popupFont
                    padding: 8
                }
            }
        }
    }
    DoNotDisturb { id: dnd }
    AudioInput { id: microphone }
    AudioOutput { id: speakers }
    DisplayBrightness { id: screenBrightness; window: center.Window.window }
    BatteryMonitor { id: systemBattery }
    PowerSession { id: session }
    Process {
        id: flight
        property int state: -1
        property string action: "Read"
        property bool failedRead: false
        active: false
        timeout: 10000
        function request(mode: string) {
            if (running) return
            action = mode
            command = [Environment.value("SystemRoot") + "/System32/WindowsPowerShell/v1.0/powershell.exe",
                "-NoProfile", "-NonInteractive", "-ExecutionPolicy", "Bypass", "-File",
                decodeURIComponent(String(Qt.resolvedUrl("Airplane.ps1")).substring(8)), mode]
            run()
        }
        onFinished: code => {
            const result = String(output).trim()
            failedRead = code !== 0 || !/^[01]$/.test(result)
            state = failedRead ? -1 : Number(result)
        }
        onFailed: { failedRead = true; state = -1 }
    }
    Timer {
        running: popup.visible
        interval: 8000
        repeat: true
        triggeredOnStart: true
        onTriggered: flight.request("Read")
    }

    Hotkey {
        keys: center.settings.hotkey
        onActivated: center.togglePopup()
    }

    Connections {
        target: center.Window.window
        function onVisibleChanged() {
            if (!center.Window.window?.visible) {
                popup.hide()
                ordinaryWindow.hide()
                pomoWindow.hide()
            }
        }
        function onXChanged() {
            if (popup.visible) center.placePopup()
            if (ordinaryWindow.visible) center.placeOrdinaryTimer()
            if (pomoWindow.visible) center.placePomoWindow()
        }
        function onYChanged() {
            if (popup.visible) center.placePopup()
            if (ordinaryWindow.visible) center.placeOrdinaryTimer()
            if (pomoWindow.visible) center.placePomoWindow()
        }
    }

    Connections {
        target: popup
        function onHeightChanged() { if (popup.visible) center.placePopup() }
    }

    Row {
        id: statusContent
        anchors.left: parent.left
        anchors.verticalCenter: parent.verticalCenter
        spacing: 4

        Item {
            width: label.implicitWidth
            height: label.implicitHeight
            anchors.verticalCenter: parent.verticalCenter

            Text {
                id: label
                anchors.centerIn: parent
                text: center.settings.icon
                textFormat: Text.PlainText
                color: center.settings.textColor
                font.family: center.settings.iconFont.family
                font.weight: center.settings.iconFont.weight
                font.variableAxes: center.settings.iconFont.variableAxes
                font.pixelSize: center.settings.iconSize
            }

            MouseArea {
                objectName: "controlCenterGlyphClick"
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                acceptedButtons: Qt.LeftButton | Qt.RightButton
                onClicked: mouse => {
                    if (mouse.button === Qt.RightButton)
                        center.openCarouselFromCenter()
                    else center.togglePopup()
                }
                ToolTip.visible: containsMouse
                ToolTip.text: "Центр управления · ПКМ: быстрые виджеты"
                hoverEnabled: true
            }
        }
        ToolButton {
            id: ordinaryChip
            objectName: "ordinaryTimerChip"
            visible: center.timerChipVisible
            focusPolicy: Qt.StrongFocus
            anchors.verticalCenter: parent.verticalCenter
            padding: 0
            implicitWidth: chipText.implicitWidth + 10
            implicitHeight: Math.max(15, label.implicitHeight)
            Accessible.name: "Открыть таймер"
            Accessible.description: center.timerClockText
            onClicked: center.openOrdinaryTimer()
            Keys.onReturnPressed: event => { if (!event.isAutoRepeat) center.openOrdinaryTimer() }
            contentItem: Label {
                id: chipText
                text: center.timerClockText
                horizontalAlignment: Text.AlignHCenter
                verticalAlignment: Text.AlignVCenter
                font: center.settings.popupSmallFont
                color: center.settings.textColor
            }
            background: Rectangle {
                radius: height / 2
                color: Qt.alpha(center.settings.textColor, ordinaryChip.hovered ? 0.16 : 0.08)
                border.color: ordinaryChip.visualFocus ? center.settings.textColor : "transparent"
            }
        }
        ToolButton {
            id: pomoChip
            objectName: "pomodoroChip"
            visible: center.pomoChipVisible
            focusPolicy: Qt.StrongFocus
            anchors.verticalCenter: parent.verticalCenter
            padding: 0
            implicitWidth: pomoChipText.implicitWidth + 10
            implicitHeight: Math.max(15, label.implicitHeight)
            Accessible.name: "Открыть Помодоро"
            Accessible.description: pomodoroCard.phaseLabel(pomodoroCard.phase) + " · " + pomodoroCard.displayTime
            ToolTip.visible: hovered
            ToolTip.text: "Помодоро: " + Accessible.description
            onClicked: center.openPomoWindow()
            Keys.onReturnPressed: event => { if (!event.isAutoRepeat) center.openPomoWindow() }
            contentItem: Label {
                id: pomoChipText
                text: (pomodoroCard.phase === "focus" ? "П " : "☕ ") + pomodoroCard.displayTime
                horizontalAlignment: Text.AlignHCenter
                verticalAlignment: Text.AlignVCenter
                font: center.settings.popupSmallFont
                color: center.settings.textColor
            }
            background: Rectangle {
                radius: height / 2
                color: Qt.alpha(center.settings.textColor, pomoChip.hovered ? 0.16 : 0.08)
                border.color: pomoChip.visualFocus ? center.settings.textColor : "transparent"
            }
        }
    }

    signal systemActionRequested(string action)
    onSystemActionRequested: action => systemRoutes.openRoute(action)

    ControlCenterRoutes {
        id: systemRoutes
        objectName: "controlCenterRoutes"
        onOpening: popup.close()
    }
    property real controlHeightBudget: Math.max(64, Screen.desktopAvailableHeight - 122)
    readonly property bool shadeMotion: systemRoutes.windowsAnimations
        && theme["reduceMotion"] !== true && theme["reducedMotion"] !== true

    function scrollShade(position: real) {
        shadeFlick.contentY = Math.max(0, Math.min(position, shadeFlick.contentHeight - shadeFlick.height))
    }

    function revealShadeFocus(item: Item) {
        if (!popup.visible || !item) return
        let ancestor = item
        while (ancestor && ancestor !== shadeItems) ancestor = ancestor.parent
        if (!ancestor) return
        const y = item.mapToItem(shadeItems, 0, 0).y
        if (y < shadeFlick.contentY) scrollShade(y - 4)
        else if (y + item.height > shadeFlick.contentY + shadeFlick.height)
            scrollShade(y + item.height - shadeFlick.height + 4)
    }

    Connections {
        target: popup.window
        ignoreUnknownSignals: true
        function onActiveFocusItemChanged() {
            center.revealShadeFocus(popup.window?.activeFocusItem ?? null)
        }
    }

    Timer {
        id: dimFocusTimer; interval: 0
        onTriggered: if (popup.visible && displayDimCard.expanded && pager.current === 0) {
            displayDimCard.focusIntensity()
        }
    }

    component QuickGrid: GridLayout {
        required property int pageNumber
        x: pageNumber * width
        width: parent.width
        columns: 2
        uniformCellWidths: true
        columnSpacing: 7
        rowSpacing: 7
    }

    component AccessibleHeading: Label {
        property bool prominent: false
        Layout.fillWidth: true
        Layout.leftMargin: 14
        Layout.rightMargin: 14
        Layout.topMargin: prominent ? 13 : 4
        Accessible.role: Accessible.Heading
        color: prominent ? center.settings.popupTextColor : center.settings.popupSecondaryTextColor
        font.family: center.settings.popupFont.family
        font.pixelSize: prominent ? 22 : 12
        font.weight: prominent ? Font.DemiBold : Font.Medium
    }

    BackdropPopup {
        id: popup

        property real reveal: 0

        objectName: "popup"
        title: "Центр управления"
        width: Math.max(260, Math.min(center.settings.popupWidth, center.Screen.desktopAvailableWidth - 18))
        height: Math.min(center.controlHeightBudget, shadeItems.implicitHeight)
        anchor: center.popupFromCorner ? center.bar : center
        font: center.settings.popupFont
        theme: center.theme
        backdropItem: surface
        enter: NumberAnimation { target: popup; property: "reveal"; to: 1; duration: center.shadeMotion ? center.settings.popupOpenDuration : 0; easing.type: Easing.OutCubic }
        exit: NumberAnimation { target: popup; property: "reveal"; to: 0; duration: center.shadeMotion ? center.settings.popupCloseDuration : 0; easing.type: Easing.InCubic }
        pinned: btWindow.window.active || btWindow.opening
        onClosingChanged: if (closing) btWindow.close()
        onVisibleChanged: {
            if (!visible) { reveal = 0; displayDimCard.expanded = false }
            if (visible) {
                systemRoutes.checkMotion()
                center.updateOrdinaryTime()
                systemRoutes.readMetered()
                center.brightnessScreen = ""
                screenBrightness.refresh()
                pager.select(0, false, false)
                center.scrollShade(0)
                Qt.callLater(() => { if (popup.visible) shadeScroll.forceActiveFocus() })
            }
            Qt.callLater(center.syncBluetooth)
        }

        Rectangle {
            id: surface

            anchors.fill: parent
            radius: center.settings.popupRadius
            color: center.settings.popupColor
            palette.active.accent: center.settings.accentColor
            palette.inactive.accent: center.settings.accentColor
            border.width: 1
            border.color: center.settings.popupBorderColor
            opacity: popup.reveal
            transform: Translate { y: (popup.reveal - 1) * 16 }

            ScrollView {
                id: shadeScroll
                objectName: "controlCenterShade"
                anchors.fill: parent
                padding: 0
                focusPolicy: Qt.StrongFocus
                clip: true
                ScrollBar.horizontal.policy: ScrollBar.AlwaysOff
                ScrollBar.vertical.policy: ScrollBar.AsNeeded
                Keys.priority: Keys.AfterItem
                Keys.onPressed: event => {
                    const positions = {
                        [Qt.Key_Up]: shadeFlick.contentY - 36,
                        [Qt.Key_Down]: shadeFlick.contentY + 36,
                        [Qt.Key_PageUp]: shadeFlick.contentY - shadeFlick.height + 18,
                        [Qt.Key_PageDown]: shadeFlick.contentY + shadeFlick.height - 18,
                        [Qt.Key_Home]: 0,
                        [Qt.Key_End]: shadeFlick.contentHeight
                    }
                    if (positions[event.key] === undefined) return
                    event.accepted = true
                    center.scrollShade(positions[event.key])
                }

                Flickable {
                    id: shadeFlick
                    objectName: "controlCenterShadeFlickable"
                    contentWidth: width
                    contentHeight: shadeItems.implicitHeight
                    flickableDirection: Flickable.VerticalFlick
                    boundsBehavior: Flickable.StopAtBounds
                    clip: true

                    ColumnLayout {
                        id: shadeItems
                        width: shadeFlick.width
                        spacing: 8
                        AccessibleHeading {
                            text: "Быстрые настройки"
                            prominent: true
                        }
                        RowLayout {
                            Layout.leftMargin: 12
                            Layout.rightMargin: 12
                            visible: !Shared.PopupCoordinator.launcherReachable

                            Button {
                                objectName: "centerOpenCarousel"
                                text: qsTr("Карусель виджетов")
                                onClicked: center.openCarouselFromCenter()
                            }
                            Button {
                                objectName: "centerShowNavigationStrip"
                                text: qsTr("Показать полоску")
                                visible: Shared.PopupCoordinator.navigationStripBar === center.bar
                                    && !Shared.PopupCoordinator.navigationStripEnabled
                                onClicked: Shared.PopupCoordinator.launcherRequested("navigation.showStrip", center.bar, null)
                            }
                        }
                        Label {
                            objectName: "systemActionFeedback"
                            Layout.fillWidth: true
                            Layout.leftMargin: 12
                            Layout.rightMargin: 12
                            visible: !!systemRoutes.feedback
                            text: systemRoutes.feedback
                            font: center.settings.popupSmallFont
                            color: center.settings.errorColor
                            wrapMode: Text.Wrap
                            Accessible.role: Accessible.AlertMessage
                        }
                        Item {
                            id: pager
                            objectName: "quickPager"
                            Timer {
                                interval: 3500
                                repeat: true
                                running: popup.visible && pager.current === 1
                                onTriggered: systemRoutes.readMetered()
                            }
                            Layout.fillWidth: true
                            Layout.leftMargin: 12; Layout.rightMargin: 12
                            Layout.preferredHeight: Math.max(sheet0.implicitHeight, sheet1.implicitHeight)
                            clip: true
                            property int current: 0
                            readonly property int pages: 2
                            function clampX(x) { return Math.max(-(pages - 1) * width, Math.min(0, x)) }
                            function select(index, focusDot, animate = true) {
                                const next = Math.max(0, Math.min(pages - 1, index))
                                const destination = -next * width
                                settlePage.stop()
                                current = next
                                if (next !== 0) displayDimCard.expanded = false
                                if (center.shadeMotion && animate && popup.visible && Math.abs(track.x - destination) > 0.1) {
                                    settlePage.from = track.x
                                    settlePage.to = destination
                                    settlePage.duration = Math.round(230 + Math.min(45, Math.abs(track.x - destination) / width * 45))
                                    settlePage.start()
                                } else track.x = destination
                                if (focusDot && indicators.itemAt(next)) indicators.itemAt(next).forceActiveFocus()
                            }
                            onWidthChanged: { settlePage.stop(); track.x = -current * width }
                            Connections {
                                target: center
                                function onShadeMotionChanged() {
                                    if (!center.shadeMotion) pager.select(pager.current, false, false)
                                }
                            }
                            Keys.onLeftPressed: event => { event.accepted = true; select(current - 1, true) }
                            Keys.onRightPressed: event => { event.accepted = true; select(current + 1, true) }
                            NumberAnimation {
                                id: settlePage
                                objectName: "quickPageSettle"
                                target: track
                                property: "x"
                                easing.type: Easing.OutCubic
                            }
                            Item {
                                id: track; objectName: "quickPageTrack"
                                width: parent.width; height: parent.height
                                QuickGrid {
                                    id: sheet0; objectName: "quickPage0"; pageNumber: 0
                                    enabled: pager.current === 0
                                    visible: Math.abs(x + track.x) < width || enabled
                                    Accessible.ignored: !enabled
                                    Tile {
                                        objectName: "shadeToggleBluetooth"
                                        glyph: center.settings.icons.bluetooth
                                        title: qsTr("Bluetooth")
                                        subtitle: bluetooth.connected.length > 0 ? bluetooth.connected[0] : bluetooth.radioOn ? qsTr("Вкл.") : qsTr("Выкл.")
                                        on: bluetooth.radioOn
                                        onToggled: bluetooth.setRadio(!bluetooth.radioOn)
                                    }
                                    Tile {
                                        objectName: "shadeToggleNetwork"
                                        readonly property bool connected: network.primary.kind === "wifi"
                                        checkable: false
                                        glyph: center.settings.icons.wifi
                                        title: qsTr("Wi-Fi")
                                        subtitle: connected ? network.primary.ssid || network.primary.name || "Подключено" : "Список сетей"
                                        on: connected
                                        onToggled: center.systemActionRequested("wifi")
                                    }

                                    Tile {
                                        objectName: "shadeToggleDnd"
                                        enabled: dnd.available
                                        glyph: center.settings.icons.dnd
                                        title: qsTr("Не беспокоить")
                                        subtitle: dnd.status === "priority" ? qsTr("Только приоритетные") : dnd.status === "alarms" ? qsTr("Только будильники")
                                            : dnd.status === "disabled" ? qsTr("Выкл.") : qsTr("Недоступно")
                                        on: dnd.active
                                        onToggled: dnd.toggle(center.settings.dndMode)
                                    }


                                    Tile {
                                        objectName: "shadeToggleFlight"
                                        glyph: "\ue709"
                                        title: "Режим полёта"
                                        subtitle: flight.running && flight.action !== "Read" ? "Переключение…"
                                            : flight.failedRead ? "Недоступно" : flight.state < 0 ? "Проверка…" : on ? "Вкл." : "Выкл."
                                        on: flight.state === 1
                                        enabled: !flight.running && flight.state >= 0
                                        onToggled: flight.request(on ? "Off" : "On")
                                    }
                                    Tile {
                                        objectName: "displayHoldAction"; title: "Не гасить экран"; glyph: "\ue7f4"
                                        subtitle: center.displayHoldSubtitle; description: center.displayHoldError || subtitle
                                        on: center.displayHoldState === "active"
                                        enabled: center.displayHoldState !== "stopping" && (center.displayHoldWorking || center.displayHoldAvailable && !displaySession.running && !displayStopper.running)
                                        onToggled: center.toggleDisplayHold()
                                    }
                                    Tile {
                                        objectName: "dimTile"; title: "Приглушение"; glyph: "\ue706"; checkable: false
                                        subtitle: displayDimCard.statusText; on: displayDimCard.engaged
                                        onToggled: { displayDimCard.toggleExpand(); if (displayDimCard.expanded) dimFocusTimer.restart() }
                                    }
                                }
                                QuickGrid {
                                    id: sheet1; objectName: "quickPage1"; pageNumber: 1
                                    enabled: pager.current === 1
                                    visible: Math.abs(x + track.x) < width || enabled
                                    Accessible.ignored: !enabled
                                    Tile {
                                        objectName: "ordinaryTimerToggle"; title: "Таймер"; glyph: "\ue916"; checkable: false
                                        subtitle: center.timerRunning ? center.timerClockText : center.timerPhase === "done" ? "Готово" : center.timerPhase === "paused" ? "Пауза · " + center.timerClockText : "Выключен"
                                        on: center.timerRunning; onToggled: center.openOrdinaryTimer()
                                    }
                                    Tile {
                                        objectName: "pomodoroToggle"; title: "Помодоро"; glyph: "\ue823"; checkable: false
                                        on: pomodoroCard.runState === "running"
                                        subtitle: on ? pomodoroCard.phaseLabel(pomodoroCard.phase) + " · " + pomodoroCard.displayTime : pomodoroCard.runState === "paused" ? "Пауза · " + pomodoroCard.displayTime : "Работа / перерыв"
                                        onToggled: center.openPomoWindow()
                                    }
                                    Tile {
                                        objectName: "systemAction_screenshot"; title: "Снимок экрана"; glyph: "\ue722"; checkable: false
                                        subtitle: "Выбор области"; description: "Выбрать область в «Ножницах»"
                                        onToggled: center.systemActionRequested("screenshot")
                                    }
                                    Tile {
                                        objectName: "shadeToggleMic"
                                        enabled: microphone.available
                                        glyph: microphone.available && !microphone.muted ? center.settings.icons.microphone : center.settings.icons.microphoneOff
                                        title: qsTr("Микрофон")
                                        subtitle: !microphone.available ? "Нет микрофона" : microphone.muted ? "Выкл." : "Вкл."
                                        description: "Отключить или включить звук микрофона по умолчанию. Доступ приложений не меняется."
                                        on: microphone.available && !microphone.muted
                                        onToggled: microphone.toggleMute()
                                    }
                                    Tile {
                                        objectName: "systemAction_metered"; title: "Лимитная сеть"; glyph: "\ue701"
                                        subtitle: systemRoutes.costSubtitle
                                        on: systemRoutes.meteredStatus === "ok" && systemRoutes.meteredOn
                                        description: "Режим текущего Wi-Fi. Для Ethernet переключателя здесь нет. " + subtitle
                                        enabled: !systemRoutes.meteredBusy && systemRoutes.meteredStatus === "ok"
                                        onToggled: systemRoutes.toggleMetered()
                                    }
                                }

                            }
                            // A precision touchpad reports panning as wheel input on Windows.
                            MouseArea {
                                id: wheelPage
                                anchors.fill: parent
                                acceptedButtons: Qt.NoButton
                                scrollGestureEnabled: true
                                property real pending: 0
                                property double lastPanAt: 0
                                onWheel: event => {
                                    const pixel = event.pixelDelta.x !== 0 || event.pixelDelta.y !== 0
                                    const dx = pixel ? event.pixelDelta.x : event.angleDelta.x / 3
                                    const dy = pixel ? event.pixelDelta.y : event.angleDelta.y / 3
                                    if (event.phase === Qt.ScrollBegin || event.phase === Qt.ScrollEnd) pending = 0
                                    if (Math.abs(dx) <= Math.abs(dy)) { event.accepted = false; return }
                                    if (event.phase === Qt.ScrollMomentum) return
                                    const now = Date.now()
                                    if (pending * dx < 0 || now - lastPanAt > 230) pending = 0
                                    lastPanAt = now
                                    pending += dx
                                    if (Math.abs(pending) >= 38) {
                                        pager.select(pager.current + (pending < 0 ? 1 : -1), false)
                                        pending = 0
                                    }
                                }
                            }
                            DragHandler {
                                id: swipe; objectName: "quickPageSwipe"
                                target: null; xAxis.enabled: true; yAxis.enabled: false
                                acceptedButtons: Qt.LeftButton
                                property real originX: 0
                                property real firstDx: 0
                                property real finalDx: 0
                                property bool gotMovement: false
                                onTranslationChanged: {
                                    if (!active || activeTranslation.x === 0 && !gotMovement) return
                                    finalDx = activeTranslation.x
                                    if (!gotMovement) { firstDx = finalDx; gotMovement = true }
                                    if (center.shadeMotion)
                                        track.x = pager.clampX(originX + finalDx - firstDx)
                                }
                                onActiveChanged: {
                                    if (active) {
                                        settlePage.stop()
                                        originX = track.x
                                        gotMovement = false
                                        finalDx = 0
                                        return
                                    }
                                    const turn = Math.abs(finalDx) >= Math.max(27, Math.min(51, pager.width * 0.13))
                                    pager.select(pager.current + (turn ? (finalDx < 0 ? 1 : -1) : 0), false)
                                }
                                onCanceled: { finalDx = 0; pager.select(pager.current, false) }
                            }
                        }
                        RowLayout {
                            Layout.alignment: Qt.AlignHCenter
                            spacing: 0
                            Repeater {
                                id: indicators; model: pager.pages
                                delegate: ToolButton {
                                    id: dot
                                    required property int index
                                    objectName: "quickPageIndicator" + index
                                    implicitWidth: 29; implicitHeight: 26; padding: 0
                                    focusPolicy: Qt.StrongFocus
                                    Accessible.name: "Страница " + (index + 1) + " из " + pager.pages
                                    Accessible.description: pager.current === index ? "Текущая страница" : ""
                                    onClicked: pager.select(index, true)
                                    Keys.onReturnPressed: event => { if (!event.isAutoRepeat) pager.select(index, true) }
                                    Keys.onLeftPressed: pager.select(index - 1, true)
                                    Keys.onRightPressed: pager.select(index + 1, true)
                                    background: Rectangle {
                                        color: "transparent"; radius: 9
                                        border.color: dot.visualFocus ? center.settings.accentColor : "transparent"
                                    }
                                    contentItem: Item {
                                        Rectangle {
                                            anchors.centerIn: parent
                                            width: pager.current === dot.index ? 18 : 6; height: 6; radius: 3
                                            color: pager.current === dot.index ? center.settings.accentColor : center.settings.popupSecondaryTextColor
                                            opacity: pager.current === dot.index ? 1 : 0.55
                                            Behavior on width { enabled: center.shadeMotion; NumberAnimation { duration: 125 } }
                                        }
                                    }
                                }
                            }
                        }
                        Card {
                            visible: displayDimCard.expanded && pager.current === 0
                            implicitHeight: displayDimCard.implicitHeight + 16
                            DisplayDimCard {
                                id: displayDimCard
                                theme: center.theme
                                textColor: center.settings.popupTextColor
                                secondaryColor: center.settings.popupSecondaryTextColor
                                accentColor: center.settings.accentColor
                                titleFont: center.settings.popupTitleFont
                                bodyFont: center.settings.popupFont
                                smallFont: center.settings.popupSmallFont
                                anchors.left: parent.left
                                anchors.right: parent.right
                                anchors.top: parent.top
                                anchors.margins: 8
                                panelVisible: popup.visible && pager.current === 0
                            }
                        }

                        Card {
                            implicitHeight: soundLevels.implicitHeight + 12

                            ColumnLayout {
                                id: soundLevels

                                anchors.left: parent.left
                                anchors.right: parent.right
                                anchors.verticalCenter: parent.verticalCenter
                                anchors.leftMargin: 4
                                anchors.rightMargin: 10
                                spacing: 0

                                LevelRow {
                                    centerInk: true
                                    active: speakers.available
                                    glyph: center.volumeIcon(speakers.volume, speakers.muted)
                                    tip: speakers.muted ? qsTr("Включить звук") : qsTr("Выключить звук")
                                    value: speakers.volume
                                    selectable: speakers.devices.length > 0
                                    selectorTip: qsTr("Выбрать устройство вывода")
                                    onMoved: value => speakers.setVolume(value)
                                    onGlyphClicked: speakers.toggleMute()
                                    onSelectorClicked: button => center.toggleMenu(speakerMenu, button)
                                }

                                LevelRow {
                                    visible: microphone.available
                                    glyph: microphone.muted ? center.settings.icons.microphoneOff : center.settings.icons.microphone
                                    tip: microphone.muted ? qsTr("Включить микрофон") : qsTr("Выключить микрофон")
                                    value: microphone.volume
                                    selectable: microphone.devices.length > 0
                                    selectorTip: qsTr("Выбрать микрофон")
                                    onMoved: value => microphone.setVolume(value)
                                    onGlyphClicked: microphone.toggleMute()
                                    onSelectorClicked: button => center.toggleMenu(microphoneMenu, button)
                                }
                            }
                        }
                        Card {
                            implicitHeight: displayLevels.implicitHeight + 12

                            ColumnLayout {
                                id: displayLevels

                                anchors.left: parent.left
                                anchors.right: parent.right
                                anchors.verticalCenter: parent.verticalCenter
                                anchors.leftMargin: 4
                                anchors.rightMargin: 10
                                spacing: 0

                                LevelRow {
                                    visible: center.primaryReady && !center.otherScreenShown
                                    active: screenBrightness.available
                                    glyph: center.settings.icons.brightness
                                    tip: "Яркость основного экрана"
                                    value: Math.max(0, screenBrightness.brightness)
                                    selectable: screenBrightness.displays.count > 0
                                    selectorTip: qsTr("Выбрать экран")
                                    onMoved: value => screenBrightness.setBrightness(value)
                                    onSelectorClicked: button => center.toggleMenu(screenMenu, button)
                                }

                                Repeater {
                                    id: screenRows

                                    model: screenBrightness.displays

                                    delegate: LevelRow {
                                        id: screenRow

                                        required property int monitor
                                        required property string name
                                        required property string subtitle
                                        required property int brightness

                                        objectName: subtitle
                                        visible: center.primaryReady && subtitle === center.brightnessScreen && brightness >= 0
                                        active: brightness >= 0
                                        glyph: center.settings.icons.brightness
                                        tip: qsTr("Яркость: %1").arg(name)
                                        value: Math.max(0, brightness)
                                        selectable: true
                                        selectorTip: qsTr("Выбрать экран")
                                        onMoved: value => screenBrightness.setDisplayBrightness(screenRow.monitor, value)
                                        onSelectorClicked: button => center.toggleMenu(screenMenu, button)
                                    }
                                }
                            }
                        }
                        Card {
                            objectName: "shadeSessionDetails"
                            implicitHeight: 40

                            Rectangle {
                                width: parent.width
                                height: 1
                                color: center.settings.popupDividerColor
                            }

                            Row {
                                anchors.left: parent.left
                                anchors.leftMargin: 15
                                anchors.verticalCenter: parent.verticalCenter
                                visible: systemBattery.available || center.phoneLevel>0
                                spacing: 6

                                Glyph {
                                    anchors.verticalCenter: parent.verticalCenter
                                    visible: systemBattery.available
                                    text: center.batteryIcon(systemBattery.data.percent, systemBattery.data.charging)
                                    font.pixelSize: 16
                                }

                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    visible: systemBattery.available
                                    text: systemBattery.data.charging ? qsTr("%1%, заряжается").arg(systemBattery.data.percent) : `${systemBattery.data.percent}%`
                                    color: center.settings.popupSecondaryTextColor
                                    font: center.settings.popupSmallFont
                                }
                                Glyph {
                                    visible: center.phoneLevel>0
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: center.batteryIcon(center.phoneLevel,false)
                                    font.pixelSize: 16
                                }
                                Text {
                                    visible: center.phoneLevel>0
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: center.phoneLevel+"%"
                                    color: center.settings.popupSecondaryTextColor
                                    font: center.settings.popupSmallFont
                                }
                            }

                            Text {
                                anchors.right: parent.right
                                anchors.rightMargin: 15
                                anchors.verticalCenter: parent.verticalCenter
                                text: center.uptimeText(session.uptime)
                                color: center.settings.popupSecondaryTextColor
                                font: center.settings.popupSmallFont
                            }
                        }
                        Item { Layout.preferredHeight: 5 }
                    }
                }
            }

            SourceMenu {
                id: screenMenu

                Instantiator {
                    model: screenBrightness.displays

                    delegate: SourceItem {
                        required property int monitor
                        required property string name
                        required property string subtitle

                        text: `${name} · ${subtitle}`
                        current: center.otherScreenShown ? subtitle === center.brightnessScreen : monitor === screenBrightness.monitor
                        onTriggered: center.brightnessScreen = monitor === screenBrightness.monitor ? "" : subtitle
                    }

                    onObjectAdded: (index, object) => screenMenu.insertItem(index, object as SourceItem)
                    onObjectRemoved: (index, object) => screenMenu.removeItem(object as SourceItem)
                }
            }

            SourceMenu {
                id: speakerMenu

                Instantiator {
                    model: speakers.devices

                    delegate: SourceItem {
                        required property var modelData

                        text: modelData.name
                        current: modelData.current
                        onTriggered: speakers.setDevice(modelData.id)
                    }

                    onObjectAdded: (index, object) => speakerMenu.insertItem(index, object as SourceItem)
                    onObjectRemoved: (index, object) => speakerMenu.removeItem(object as SourceItem)
                }
            }

            SourceMenu {
                id: microphoneMenu

                Instantiator {
                    model: microphone.devices

                    delegate: SourceItem {
                        required property var modelData

                        text: modelData.name
                        current: modelData.current
                        onTriggered: microphone.setDevice(modelData.id)
                    }

                    onObjectAdded: (index, object) => microphoneMenu.insertItem(index, object as SourceItem)
                    onObjectRemoved: (index, object) => microphoneMenu.removeItem(object as SourceItem)
                }
            }

        }
    }
}
