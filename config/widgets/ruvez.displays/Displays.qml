pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Yasb
import Yasb.Bar
import Yasb.Common
import Yasb.Themes
import "../ruvez.shared" as Shared
import "displays-logic.js" as Logic

Item {
    id: root

    component Icons: QtObject {
        property string extend
        property string clone
        property string single
        property string unknown
        property string swap
        property string brightness
        property string contrast
        property string chevronClosed
        property string chevronOpen
    }

    component Settings: QtObject {
        required property Theme theme

        property string title: qsTr("Экраны")
        property bool tooltip: true
        property string hotkey: ""
        property color textColor: theme.colors.text
        property color warningColor: theme.colors.warning
        property font iconFont
        iconFont.family: theme.bar.iconFont.family
        iconFont.weight: theme.bar.iconFont.weight
        iconFont.variableAxes: theme.bar.iconFont.variableAxes
        property int iconSize: theme.bar.iconFont.pixelSize
        readonly property Icons icons: Icons {
            extend: ""
            clone: ""
            single: ""
            unknown: ""
            swap: "\ue8ab"
            brightness: "\ue706"
            contrast: "\ue793"
            chevronClosed: "\ue76c"
            chevronOpen: "\ue70d"
        }
        property int popupWidth: 360
        property color popupColor: theme.popup.background
        property color popupBorderColor: theme.popup.border
        property color popupTextColor: theme.colors.text
        property color popupSecondaryTextColor: theme.colors.textSecondary
        property color popupDividerColor: theme.colors.divider
        property color popupHoverColor: theme.colors.hover
        property color tileColor: theme.colors.card
        property color tileCurrentColor: theme.colors.accent
        property color tileCurrentTextColor: theme.colors.textOnAccent
        property color cardColor: theme.colors.card
        property color cardBorderColor: theme.colors.cardBorder
        property color errorColor: theme.colors.critical
        property real itemRadius: 6
        property real popupRadius: theme.popup.radius
        property real popupGap: theme.popup.gap
        property int popupOpenDuration: theme.popup.openDuration
        property int popupCloseDuration: theme.popup.closeDuration
        property font popupFont
        popupFont.family: theme.popup.font.family
        popupFont.pixelSize: 13
        property font popupNameFont
        popupNameFont.family: theme.popup.font.family
        popupNameFont.pixelSize: 13
        popupNameFont.weight: 600
        property font popupTitleFont
        popupTitleFont.family: theme.popup.font.family
        popupTitleFont.pixelSize: 16
        popupTitleFont.weight: 600
        property font popupSmallFont
        popupSmallFont.family: theme.popup.font.family
        popupSmallFont.pixelSize: 12
        property font popupIconFont
        popupIconFont.family: theme.popup.iconFont.family
        popupIconFont.weight: theme.popup.iconFont.weight
        popupIconFont.variableAxes: theme.popup.iconFont.variableAxes
        property int popupIconSize: 16
    }

    required property BarBase bar
    readonly property Theme theme: bar.theme
    readonly property Settings settings: Settings {
        theme: root.theme
    }
    readonly property string edge: bar.edge

    readonly property string prefsId: "ruvez.displays"
    readonly property PrefsReader stored: PrefsReader {
        addon: root.prefsId
    }
    readonly property var prefsValues: stored.values

    function prefsReload() {
        stored.reload()
    }
    readonly property string prefsTitle: qsTr("Экраны")
    readonly property var prefsItems: Logic.prefsItems(displayState)
    readonly property bool hoverHighlight: true

    readonly property var displayState: Logic.withAliases(DisplaysState.state, DisplaysState.aliases)
    readonly property var monitors: Logic.monitorsOf(displayState)
    property var cardIds: []
    onMonitorsChanged: {
        const ids = monitors.map(monitor => monitor.id)
        if (ids.join("
") !== cardIds.join("
"))
            cardIds = ids
    }
    readonly property int activeCount: Logic.activeMonitors(displayState).length
    property string renaming: ""
    readonly property var tiles: Logic.tiles(displayState)
    readonly property string currentLayout: Logic.current(displayState)
    readonly property var swapPair: Logic.swapPair(displayState, prefsValues.swapFirst, prefsValues.swapSecond)
    readonly property var swap: Logic.swapTarget(displayState, prefsValues.swapFirst, prefsValues.swapSecond)
    readonly property string glyph: Logic.iconFor(displayState, settings.icons, DisplaysState.error)
    readonly property color iconColor: DisplaysState.error !== "" ? settings.warningColor : settings.textColor

    function placePopup() {
        const start = mapToGlobal(0, 0)
        const gap = settings.popupGap
        let px = edge === "left" ? start.x + width + gap
            : edge === "right" ? start.x - popup.width - gap : start.x + (width - popup.width) / 2
        let py = edge === "top" ? start.y + height + gap
            : edge === "bottom" ? start.y - popup.height - gap : start.y + (height - popup.height) / 2
        const screen = root.Screen
        px = Math.max(screen.virtualX + 8, Math.min(px, screen.virtualX + screen.width - popup.width - 8))
        py = Math.max(screen.virtualY + 8, Math.min(py, screen.virtualY + screen.desktopAvailableHeight - popup.height - 8))
        popup.x = Math.round(px)
        popup.y = Math.round(py)
    }

    function togglePopup() {
        Shared.PopupCoordinator.toggle("ruvez.displays", popup, {open: root.openOrdinaryPopup, canDismiss: function(surface) { return !surface.pinned }})
    }

    function openOrdinaryPopup(_popup) {
        DisplaysState.refresh()
        placePopup()
        popup.open()
    }

    function startRename(id: string) {
        renaming = id
    }

    function isMenuKey(event: var): bool {
        return event.key === Qt.Key_Menu || (event.key === Qt.Key_F10 && (event.modifiers & Qt.ShiftModifier))
    }

    function choose(layout: string) {
        if (DisplaysState.canChange && layout !== currentLayout)
            DisplaysState.apply(layout)
    }

    function swapLayouts() {
        if (DisplaysState.canChange)
            DisplaysState.apply(swap.layout)
    }

    readonly property bool onMainScreen: root.Screen.virtualX === 0 && root.Screen.virtualY === 0

    function showPending() {
        const pending = DisplaysState.pending
        if (pending === null || pending.deadline === DisplaysState.shownDeadline || !onMainScreen)
            return
        DisplaysState.shownDeadline = pending.deadline
        DisplaysState.error = ""
        if (DisplaysState.openPopups > 0 || !root.Window.window?.visible)
            return
        Shared.PopupCoordinator.request("ruvez.displays", popup, {
            open: function(surface) {
                if (DisplaysState.pending?.deadline !== pending.deadline || !root.Window.window?.visible)
                    return
                root.placePopup()
                surface.open()
            },
            canDismiss: function(surface) { return !surface.pinned }
        })
    }

    Connections {
        target: DisplaysState
        function onPendingChanged() { root.showPending() }
    }

    implicitWidth: glyph !== "" ? icon.implicitWidth : drawn.implicitWidth
    implicitHeight: icon.implicitHeight
    activeFocusOnTab: true
    Accessible.role: Accessible.Button
    Accessible.name: Logic.layoutName(displayState)
    Accessible.onPressAction: togglePopup()
    Keys.onReturnPressed: togglePopup()
    Keys.onSpacePressed: togglePopup()

    property bool counted: false
    function setCounted(open: bool) {
        if (open === counted)
            return
        counted = open
        DisplaysState.openPopups += open ? 1 : -1
    }

    Component.onDestruction: {
        popup.hide()
        setCounted(false)
    }
    Component.onCompleted: Qt.callLater(root.showPending)

    DisplayBrightness {
        id: screenLevels

        window: root.Window.window
    }

    Hotkey {
        keys: root.settings.hotkey
        onActivated: root.togglePopup()
    }

    Connections {
        target: root.Window.window
        function onVisibleChanged() {
            if (!root.Window.window?.visible)
                popup.hide()
            else
                Qt.callLater(root.showPending)
        }
        function onXChanged() { if (popup.visible) root.placePopup() }
        function onYChanged() { if (popup.visible) root.placePopup() }
    }

    Connections {
        target: popup
        function onHeightChanged() { if (popup.visible) root.placePopup() }
    }

    Text {
        id: icon

        anchors.centerIn: parent
        visible: root.glyph !== ""
        text: root.glyph
        textFormat: Text.PlainText
        color: root.iconColor
        font.family: root.settings.iconFont.family
        font.weight: root.settings.iconFont.weight
        font.variableAxes: root.settings.iconFont.variableAxes
        font.pixelSize: root.settings.iconSize
    }

    LayoutIcon {
        id: drawn

        anchors.centerIn: parent
        visible: root.glyph === ""
        shape: Logic.iconShape(root.displayState, DisplaysState.error)
        color: root.iconColor
        size: root.settings.iconSize
    }

    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        cursorShape: Qt.PointingHandCursor
        onClicked: mouse => {
            if (mouse.button === Qt.RightButton)
                root.swapLayouts()
            else
                root.togglePopup()
        }
    }

    component LevelRow: RowLayout {
        id: level

        property string glyph
        property string name
        property int value: -1

        signal moved(int value)

        Layout.fillWidth: true
        spacing: 8

        Text {
            Layout.preferredWidth: 20
            horizontalAlignment: Text.AlignHCenter
            text: level.glyph
            textFormat: Text.PlainText
            color: root.settings.popupTextColor
            opacity: 0.75
            font.family: root.settings.popupIconFont.family
            font.weight: root.settings.popupIconFont.weight
            font.variableAxes: root.settings.popupIconFont.variableAxes
            font.pixelSize: root.settings.popupIconSize
        }

        Slider {
            Layout.fillWidth: true
            from: 0
            to: 100
            value: Math.max(0, level.value)
            enabled: level.value >= 0
            onMoved: level.moved(Math.round(value))
            Accessible.name: level.name
        }

        Text {
            Layout.preferredWidth: 28
            horizontalAlignment: Text.AlignRight
            text: level.value >= 0 ? level.value : ""
            textFormat: Text.PlainText
            color: root.settings.popupTextColor
            font: root.settings.popupFont
        }
    }

    component SectionLabel: Text {
        Layout.fillWidth: true
        Layout.leftMargin: 16
        Layout.rightMargin: 16
        Layout.topMargin: 12
        textFormat: Text.PlainText
        color: root.settings.popupSecondaryTextColor
        font: root.settings.popupSmallFont
    }

    component SettingName: Text {
        Layout.preferredWidth: 104
        textFormat: Text.PlainText
        elide: Text.ElideRight
        color: root.settings.popupSecondaryTextColor
        font: root.settings.popupFont
    }

    component SettingBox: ComboBox {
        id: box

        Layout.fillWidth: true
        popup.popupType: Popup.Window
        popup.background: Rectangle {
            radius: root.theme.popup.radius
            color: root.theme.popup.background
            border.color: root.theme.popup.border
        }
        font: root.settings.popupFont
        popup.onAboutToShow: box.popup.contentItem.Window.window?.raise()
        popup.onOpened: Qt.callLater(() => box.popup.contentItem.Window.window?.raise())
    }

    BackdropPopup {
        id: popup

        property real reveal: 0

        title: root.settings.title
        width: root.settings.popupWidth
        height: popupContent.implicitHeight
        anchor: root
        font: root.settings.popupFont
        theme: root.theme
        pinned: !DisplaysState.canChange || root.renaming !== ""
        backdropItem: surface
        enter: NumberAnimation { target: popup; property: "reveal"; to: 1; duration: root.settings.popupOpenDuration; easing.type: Easing.OutCubic }
        exit: NumberAnimation { target: popup; property: "reveal"; to: 0; duration: root.settings.popupCloseDuration; easing.type: Easing.InCubic }
        onVisibleChanged: {
            root.setCounted(visible)
            if (!visible) {
                reveal = 0
                root.renaming = ""
            }
        }

        Rectangle {
            id: surface

            anchors.fill: parent
            radius: root.settings.popupRadius
            color: root.settings.popupColor
            border.width: 1
            border.color: root.settings.popupBorderColor
            opacity: popup.reveal
            scale: 0.85 + popup.reveal * 0.15
            transformOrigin: root.edge === "bottom" ? Item.Bottom : Item.Top

            ColumnLayout {
                id: popupContent

                width: parent.width
                spacing: 0

                Text {
                    Layout.fillWidth: true
                    Layout.leftMargin: 16
                    Layout.rightMargin: 16
                    Layout.topMargin: 12
                    Layout.bottomMargin: 10
                    text: root.settings.title
                    textFormat: Text.PlainText
                    color: root.settings.popupTextColor
                    font: root.settings.popupTitleFont
                }

                LoadingLine {
                    Layout.fillWidth: true
                    running: DisplaysState.busy
                    trackColor: root.settings.popupDividerColor
                }

                Text {
                    Layout.fillWidth: true
                    Layout.leftMargin: 16
                    Layout.rightMargin: 16
                    Layout.topMargin: 10
                    visible: DisplaysState.error !== ""
                    text: DisplaysState.error
                    textFormat: Text.PlainText
                    wrapMode: Text.Wrap
                    color: root.settings.errorColor
                    font: root.settings.popupSmallFont
                }

                Text {
                    Layout.fillWidth: true
                    Layout.leftMargin: 16
                    Layout.rightMargin: 16
                    Layout.topMargin: 10
                    visible: root.displayState === null && DisplaysState.error === ""
                    text: qsTr("Получение данных об экранах…")
                    textFormat: Text.PlainText
                    color: root.settings.popupSecondaryTextColor
                    font: root.settings.popupSmallFont
                }

                SectionLabel {
                    visible: root.tiles.length > 0
                    text: qsTr("Режим")
                }

                GridLayout {
                    Layout.fillWidth: true
                    Layout.leftMargin: 12
                    Layout.rightMargin: 12
                    Layout.topMargin: 6
                    visible: root.tiles.length > 0
                    columns: root.tiles.length <= 4 ? Math.max(1, root.tiles.length) : 3
                    columnSpacing: 6
                    rowSpacing: 6

                    Repeater {
                        model: root.tiles

                        delegate: Rectangle {
                            id: tile

                            required property var modelData
                            readonly property bool current: modelData.value === root.currentLayout
                            readonly property bool inPair: modelData.value === root.swapPair.first
                                || modelData.value === root.swapPair.second
                            readonly property color inkColor: current ? root.settings.tileCurrentTextColor
                                : root.settings.popupTextColor

                            Layout.fillWidth: true
                            Layout.preferredWidth: 1
                            implicitHeight: 64
                            radius: root.settings.itemRadius
                            color: current ? root.settings.tileCurrentColor
                                : tileArea.containsMouse || activeFocus
                                    ? Qt.tint(root.settings.tileColor, root.settings.popupHoverColor)
                                : root.settings.tileColor
                            border.width: activeFocus ? 2 : 0
                            border.color: root.settings.popupTextColor
                            enabled: DisplaysState.canChange || current
                            opacity: enabled ? 1 : 0.6
                            Accessible.role: Accessible.Button
                            Accessible.name: modelData.title
                            Accessible.description: modelData.monitor ? qsTr("Shift+F10: переименовать монитор") : ""
                            ToolTip.text: modelData.monitor ? modelData.title + "\n" + qsTr("ПКМ: переименовать")
                                : modelData.title
                            ToolTip.visible: tileArea.containsMouse
                            ToolTip.delay: 500
                            Accessible.onPressAction: root.choose(modelData.value)
                            activeFocusOnTab: true
                            Keys.onReturnPressed: root.choose(modelData.value)
                            Keys.onSpacePressed: root.choose(modelData.value)
                            Keys.onPressed: event => {
                                if (modelData.monitor && root.isMenuKey(event)) {
                                    root.startRename(modelData.monitor)
                                    event.accepted = true
                                }
                            }

                            Row {
                                anchors.horizontalCenter: parent.horizontalCenter
                                anchors.top: parent.top
                                anchors.topMargin: 12
                                spacing: 3

                                Repeater {
                                    model: tile.modelData.screens

                                    delegate: Rectangle {
                                        required property bool modelData

                                        width: 14
                                        height: 10
                                        radius: 2
                                        color: "transparent"
                                        border.width: 1.5
                                        border.color: tile.inkColor
                                        opacity: modelData ? 1 : 0.3
                                    }
                                }
                            }

                            Text {
                                anchors.left: parent.left
                                anchors.right: parent.right
                                anchors.bottom: parent.bottom
                                anchors.margins: 6
                                anchors.bottomMargin: 8
                                horizontalAlignment: Text.AlignHCenter
                                text: tile.modelData.label
                                textFormat: Text.PlainText
                                elide: Text.ElideRight
                                color: tile.inkColor
                                font: root.settings.popupSmallFont
                            }

                            Text {
                                anchors.top: parent.top
                                anchors.right: parent.right
                                anchors.margins: 5
                                visible: tile.inPair
                                text: root.settings.icons.swap
                                textFormat: Text.PlainText
                                color: tile.inkColor
                                opacity: 0.8
                                font.family: root.settings.popupIconFont.family
                                font.weight: root.settings.popupIconFont.weight
                                font.variableAxes: root.settings.popupIconFont.variableAxes
                                font.pixelSize: 10
                            }

                            MouseArea {
                                id: tileArea

                                anchors.fill: parent
                                hoverEnabled: true
                                enabled: DisplaysState.canChange
                                cursorShape: Qt.PointingHandCursor
                                acceptedButtons: Qt.LeftButton | Qt.RightButton
                                onClicked: mouse => {
                                    if (mouse.button === Qt.RightButton) {
                                        if (tile.modelData.monitor)
                                            root.startRename(tile.modelData.monitor)
                                    } else {
                                        root.choose(tile.modelData.value)
                                    }
                                }
                            }
                        }
                    }
                }

                SectionLabel {
                    visible: root.monitors.length > 0
                    text: qsTr("Мониторы")
                }

                Repeater {
                    model: root.cardIds

                    delegate: Rectangle {
                        id: card

                        required property string modelData
                        readonly property var monitor: Logic.find(root.displayState, modelData)
                            ?? { id: modelData, name: "", active: false, hmonitor: 0 }

                        Layout.fillWidth: true
                        Layout.leftMargin: 12
                        Layout.rightMargin: 12
                        Layout.topMargin: 6
                        implicitHeight: cardContent.implicitHeight + 20
                        radius: root.settings.itemRadius
                        color: monitor.active ? root.settings.cardColor : "transparent"
                        border.width: 1
                        border.color: root.settings.cardBorderColor

                        ColumnLayout {
                            id: cardContent

                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.top: parent.top
                            anchors.margins: 10
                            spacing: 2

                            RowLayout {
                                Layout.fillWidth: true

                                ColumnLayout {
                                    Layout.fillWidth: true
                                    spacing: 0

                                    RowLayout {
                                        Layout.fillWidth: true
                                        spacing: 6

                                        Text {
                                            id: cardName

                                            Layout.preferredWidth: Math.ceil(implicitWidth)
                                            Layout.maximumWidth: Math.ceil(implicitWidth)
                                            text: Logic.displayName(root.displayState, card.monitor)
                                            textFormat: Text.PlainText
                                            elide: Text.ElideRight
                                            color: card.monitor.active ? root.settings.popupTextColor
                                                : root.settings.popupSecondaryTextColor
                                            font: root.settings.popupNameFont
                                            ToolTip.text: Logic.cardTip(root.displayState, card.monitor)
                                            ToolTip.visible: nameHover.hovered
                                            ToolTip.delay: 800
                                            activeFocusOnTab: true
                                            Accessible.role: Accessible.Button
                                            Accessible.name: qsTr("Переименовать %1").arg(text)
                                            Accessible.onPressAction: root.startRename(card.modelData)
                                            Keys.onReturnPressed: root.startRename(card.modelData)
                                            Keys.onSpacePressed: root.startRename(card.modelData)
                                            Keys.onPressed: event => {
                                                if (root.isMenuKey(event)) {
                                                    root.startRename(card.modelData)
                                                    event.accepted = true
                                                }
                                            }

                                            HoverHandler {
                                                id: nameHover
                                            }

                                            Rectangle {
                                                anchors.left: parent.left
                                                anchors.bottom: parent.bottom
                                                width: Math.min(parent.width, parent.contentWidth)
                                                height: 1.5
                                                visible: parent.activeFocus
                                                color: parent.color
                                            }

                                            TapHandler {
                                                acceptedButtons: Qt.RightButton
                                                onTapped: root.startRename(card.modelData)
                                            }
                                        }

                                        Text {
                                            Layout.fillWidth: true
                                            Layout.preferredWidth: 0
                                            visible: (card.monitor.alias ?? "") !== ""
                                            text: "(" + card.monitor.name + ")"
                                            textFormat: Text.PlainText
                                            elide: Text.ElideRight
                                            color: root.settings.popupSecondaryTextColor
                                            font: root.settings.popupFont
                                        }
                                    }

                                    Text {
                                        Layout.fillWidth: true
                                        text: Logic.subtitle(root.displayState, card.monitor)
                                        textFormat: Text.PlainText
                                        elide: Text.ElideRight
                                        color: root.settings.popupSecondaryTextColor
                                        font: root.settings.popupSmallFont
                                    }
                                }

                                Switch {
                                    id: monitorSwitch

                                    visible: root.monitors.length >= 3
                                    checked: card.monitor.active
                                    enabled: DisplaysState.canChange && !(card.monitor.active && root.activeCount <= 1)
                                    Accessible.name: qsTr("Использовать %1").arg(card.monitor.name)
                                    onToggled: {
                                        DisplaysState.apply(Logic.customLayout(root.displayState, card.monitor.id,
                                            monitorSwitch.checked))
                                        monitorSwitch.checked = Qt.binding(() => card.monitor.active)
                                    }
                                }
                            }

                            ColumnLayout {
                                id: renameRow

                                readonly property bool open: root.renaming === card.modelData

                                Layout.fillWidth: true
                                Layout.topMargin: 6
                                visible: open
                                spacing: 6
                                onOpenChanged: {
                                    if (open) {
                                        renameField.text = card.monitor.alias ?? ""
                                        renameField.selectAll()
                                        Qt.callLater(() => renameField.forceActiveFocus())
                                    }
                                }

                                function save() {
                                    DisplaysState.rename(card.modelData, renameField.text)
                                    root.renaming = ""
                                    cardName.forceActiveFocus()
                                }

                                function cancel() {
                                    root.renaming = ""
                                    cardName.forceActiveFocus()
                                }

                                TextField {
                                    id: renameField

                                    Layout.fillWidth: true
                                    font: root.settings.popupFont
                                    placeholderText: card.monitor.name
                                    maximumLength: 20
                                    ContextMenu.menu: null
                                    Accessible.name: qsTr("Новое имя: %1").arg(card.monitor.name)
                                    onAccepted: renameRow.save()
                                    Keys.onShortcutOverride: event => event.accepted = event.key === Qt.Key_Escape
                                    Keys.onEscapePressed: renameRow.cancel()
                                }

                                RowLayout {
                                    Layout.alignment: Qt.AlignRight
                                    spacing: 8

                                    Button {
                                        visible: (card.monitor.alias ?? "") !== ""
                                        text: qsTr("Имя из Windows")
                                        font: root.settings.popupFont
                                        onClicked: {
                                            renameField.text = ""
                                            renameRow.save()
                                        }
                                    }

                                    Button {
                                        text: qsTr("Отмена")
                                        font: root.settings.popupFont
                                        onClicked: renameRow.cancel()
                                    }

                                    Button {
                                        text: qsTr("Сохранить")
                                        highlighted: true
                                        font: root.settings.popupFont
                                        onClicked: renameRow.save()
                                    }
                                }
                            }

                            Repeater {
                                model: screenLevels.displays

                                delegate: ColumnLayout {
                                    id: levels

                                    required property int monitor
                                    required property string name
                                    required property int brightness
                                    required property int contrast

                                    Layout.fillWidth: true
                                    Layout.topMargin: 4
                                    visible: card.monitor.active && card.monitor.hmonitor !== 0 && monitor === card.monitor.hmonitor
                                    spacing: 0

                                    LevelRow {
                                        glyph: root.settings.icons.brightness
                                        name: qsTr("Яркость: %1").arg(levels.name)
                                        value: levels.brightness
                                        onMoved: value => screenLevels.setDisplayBrightness(levels.monitor, value)
                                    }

                                    LevelRow {
                                        visible: levels.contrast >= 0
                                        glyph: root.settings.icons.contrast
                                        name: qsTr("Контрастность: %1").arg(levels.name)
                                        value: levels.contrast
                                        onMoved: value => screenLevels.setDisplayContrast(levels.monitor, value)
                                    }
                                }
                            }

                            DisplaysSection {
                                id: settingsSection

                                readonly property var display: Logic.displayOf(root.displayState, card.monitor.id)
                                readonly property var controls: Logic.controlsFor(card.monitor)
                                readonly property bool waiting: DisplaysState.pending !== null
                                    && DisplaysState.pending.id === card.monitor.id
                                readonly property var table: Logic.modeTable(display)
                                readonly property int resolutionIndex: table.findIndex(entry =>
                                    entry.width === display?.width && entry.height === display?.height)
                                readonly property var resolution: resolutionIndex >= 0 ? table[resolutionIndex] : null
                                readonly property var rates: resolution ? resolution.rates : []

                                Layout.fillWidth: true
                                Layout.topMargin: 6
                                visible: controls.settings && !waiting
                                enabled: DisplaysState.canChange
                                title: qsTr("Настройки экрана")
                                open: DisplaysState.openSections[card.monitor.id] === true
                                textColor: root.settings.popupTextColor
                                hoverColor: root.settings.popupHoverColor
                                font: root.settings.popupFont
                                iconFont: root.settings.popupIconFont
                                chevronClosed: root.settings.icons.chevronClosed
                                chevronOpen: root.settings.icons.chevronOpen
                                onToggled: DisplaysState.setSectionOpen(card.monitor.id, !open)

                                RowLayout {
                                    Layout.fillWidth: true
                                    spacing: 8

                                    SettingName {
                                        text: qsTr("Разрешение")
                                    }

                                    SettingBox {
                                        id: resolutionBox

                                        model: settingsSection.table
                                        textRole: "label"
                                        currentIndex: settingsSection.resolutionIndex
                                        Accessible.name: qsTr("Разрешение: %1").arg(card.monitor.name)
                                        onActivated: index => {
                                            const entry = settingsSection.table[index]
                                            const rate = Logic.rateFor(entry, settingsSection.display.rate)
                                            if (entry.width !== settingsSection.display.width
                                                    || entry.height !== settingsSection.display.height)
                                                DisplaysState.setMode(card.monitor.id, entry.width, entry.height, rate,
                                                    Logic.modeLabel(entry.width, entry.height, rate, entry.rates))
                                            resolutionBox.currentIndex = Qt.binding(() => settingsSection.resolutionIndex)
                                        }
                                    }
                                }

                                RowLayout {
                                    Layout.fillWidth: true
                                    spacing: 8

                                    SettingName {
                                        text: qsTr("Частота обновления")
                                    }

                                    SettingBox {
                                        id: rateBox

                                        model: settingsSection.rates.map(rate => Logic.rateLabel(rate, settingsSection.rates))
                                        currentIndex: settingsSection.rates.indexOf(settingsSection.display?.rate ?? 0)
                                        Accessible.name: qsTr("Частота обновления: %1").arg(card.monitor.name)
                                        onActivated: index => {
                                            const rate = settingsSection.rates[index]
                                            const display = settingsSection.display
                                            if (rate !== display.rate)
                                                DisplaysState.setMode(card.monitor.id, display.width, display.height, rate,
                                                    Logic.modeLabel(display.width, display.height, rate, settingsSection.rates))
                                            rateBox.currentIndex = Qt.binding(() =>
                                                settingsSection.rates.indexOf(settingsSection.display?.rate ?? 0))
                                        }
                                    }
                                }

                                RowLayout {
                                    Layout.fillWidth: true
                                    visible: settingsSection.controls.hdr
                                    spacing: 8

                                    SettingName {
                                        Layout.fillWidth: true
                                        text: qsTr("HDR")
                                    }

                                    Switch {
                                        id: hdrSwitch

                                        checked: settingsSection.display?.hdrOn === true
                                        Accessible.name: qsTr("HDR: %1").arg(card.monitor.name)
                                        onToggled: {
                                            DisplaysState.setHdr(card.monitor.id, hdrSwitch.checked, card.monitor.name)
                                            hdrSwitch.checked = Qt.binding(() => settingsSection.display?.hdrOn === true)
                                        }
                                    }
                                }

                                RowLayout {
                                    Layout.fillWidth: true
                                    spacing: 8

                                    SettingName {
                                        text: qsTr("Ориентация")
                                    }

                                    SettingBox {
                                        id: orientationBox

                                        readonly property var choices: Logic.orientations()

                                        model: choices
                                        textRole: "label"
                                        currentIndex: choices.findIndex(choice =>
                                            choice.value === (settingsSection.display?.rotation ?? 0))
                                        Accessible.name: qsTr("Ориентация: %1").arg(card.monitor.name)
                                        onActivated: index => {
                                            const choice = orientationBox.choices[index]
                                            if (choice.value !== settingsSection.display.rotation)
                                                DisplaysState.setRotation(card.monitor.id, choice.value, choice.label)
                                            orientationBox.currentIndex = Qt.binding(() => orientationBox.choices.findIndex(
                                                entry => entry.value === (settingsSection.display?.rotation ?? 0)))
                                        }
                                    }
                                }

                                Button {
                                    Layout.alignment: Qt.AlignRight
                                    visible: settingsSection.controls.makeMain
                                    text: qsTr("Сделать основным экраном")
                                    font: root.settings.popupFont
                                    onClicked: DisplaysState.makeMain(card.monitor.id, card.monitor.name)
                                }
                            }

                            ColumnLayout {
                                Layout.fillWidth: true
                                Layout.topMargin: 6
                                visible: settingsSection.waiting
                                spacing: 6

                                Text {
                                    Layout.fillWidth: true
                                    text: qsTr("Сохранить настройки экрана?")
                                    textFormat: Text.PlainText
                                    wrapMode: Text.Wrap
                                    color: root.settings.popupTextColor
                                    font: root.settings.popupNameFont
                                }

                                Text {
                                    Layout.fillWidth: true
                                    text: DisplaysState.pending?.label ?? ""
                                    textFormat: Text.PlainText
                                    elide: Text.ElideRight
                                    color: root.settings.popupSecondaryTextColor
                                    font: root.settings.popupSmallFont
                                }

                                RowLayout {
                                    Layout.alignment: Qt.AlignRight
                                    spacing: 8

                                    Button {
                                        text: qsTr("Сохранить")
                                        highlighted: true
                                        font: root.settings.popupFont
                                        onClicked: DisplaysState.keep()
                                    }

                                    Button {
                                        text: qsTr("Отменить (%1)").arg(DisplaysState.countdown.seconds)
                                        font: root.settings.popupFont
                                        onClicked: DisplaysState.revert()
                                    }
                                }
                            }
                        }
                    }
                }

                Item {
                    implicitHeight: 12
                }
            }
        }
    }

    DisplaysTooltip {
        bar: root.bar
        text: root.settings.tooltip ? Logic.tooltip(root.displayState, root.swap) : ""
    }
}
