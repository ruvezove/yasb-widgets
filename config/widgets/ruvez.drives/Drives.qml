pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Yasb
import Yasb.Bar
import Yasb.Common
import Yasb.Themes
import "../ruvez.shared" as Shared
import "drives-logic.js" as Logic

Item {
    id: root
    property var selectedDisk: null
    property var healthRows: []
    property string healthStatus: ""
    function returnToDrives() {
        const context = details.launcherContext
        Shared.PopupCoordinator.request("drives.main", popup, popupOptions(context))
    }

    function readHealth(disk: var) {
        selectedDisk = disk
        healthRows = []
        healthStatus = "Чтение данных диска…"
        if (disk.number < 0) {
            healthStatus = "Устройство не предоставляет данные S.M.A.R.T."
            return
        }
        smartReader.command = [decodeURIComponent(String(Qt.resolvedUrl("Smart.exe")).substring(8)), String(disk.number)]
        smartReader.run()
    }

    function inspectDisk(disk: var) {
        if (!disk || smartReader.running) return
        if (details.visible && !details.closing && Shared.PopupCoordinator.owner === "drives.smart") {
            readHealth(disk)
            return
        }
        const context = popup.launcherContext
        Shared.PopupCoordinator.request("drives.smart", details, {
            open: target => {
                if (!target.prepareLauncher(context))
                    target.place(root, root.edge, root.settings.popupGap, "center")
                target.open()
                if (target.visible) readHealth(disk)
            }
        })
    }
    Process {
        id: smartReader
        active:false
        timeout:12000
        encoding:"utf-8"
        onFinished: code=>{
            if (!details.visible) return
            try{
                const result=JSON.parse(String(output))
                root.healthRows=result.rows
                root.healthStatus=result.status
                healthList.positionViewAtBeginning()
            }catch(e){ root.healthStatus="Не удалось прочитать данные диска." }
        }
        onFailed: if (details.visible) root.healthStatus="Не удалось прочитать данные диска."
    }
    Shared.AnimatedPopup {
        id:details
        title:"S.M.A.R.T."
        anchor:root
        theme:root.theme
        font:root.settings.popupFont
        width:Math.min(526,root.Screen.width-36)
        height:Math.min(636,root.Screen.desktopAvailableHeight-64)
        surfaceItem:sheet
        onVisibleChanged: if (!visible) {
            root.selectedDisk = null
            root.healthRows = []
            root.healthStatus = ""
            if (smartReader.running) smartReader.kill()
        }
        Rectangle {
            id:sheet
            anchors.fill:parent
            radius:root.settings.popupRadius
            color:root.settings.popupColor
            border.color:root.settings.popupBorderColor
            ColumnLayout {
                anchors.fill:parent
                anchors.margins:16
                spacing:8
                RowLayout {
                    Label {text:"S.M.A.R.T.";font:root.settings.popupTitleFont;Layout.fillWidth:true}
                    Button {text:"Обновить";enabled:!smartReader.running;onClicked:root.inspectDisk(root.selectedDisk)}
                    Button {text:"Назад";onClicked:root.returnToDrives()}
                }
                ComboBox {
                    Layout.fillWidth:true
                    model: details.visible ? root.report.disks.map(d=>d.model) : []
                    enabled:!smartReader.running
                    currentIndex:root.report.disks.findIndex(d=>d.number===root.selectedDisk?.number)
                    onActivated:i=>root.inspectDisk(root.report.disks[i])
                }
                Label {text:root.healthStatus; color:root.theme.colors.accent; Layout.fillWidth:true; wrapMode:Text.Wrap}
                Label {text:root.selectedDisk?.activity || "";visible:!!text;Layout.fillWidth:true;wrapMode:Text.Wrap;font:root.settings.popupSmallFont}
                ListView {
                    id:healthList
                    Layout.fillWidth:true
                    Layout.fillHeight:true
                    clip:true
                    model:root.healthRows
                    ScrollBar.vertical:ScrollBar {}
                    delegate:Rectangle {
                        id:stat
                        required property var modelData
                        required property int index
                        readonly property bool raw:modelData.label.startsWith("0x")
                        width:healthList.width-12
                        height:raw?23:31
                        radius:5
                        color:index%2?"transparent":root.theme.colors.card
                        RowLayout {
                            anchors.fill:parent
                            anchors.leftMargin:7
                            anchors.rightMargin:7
                            Label {text:stat.modelData.label;Layout.fillWidth:true;font.pixelSize:stat.raw?11:13}
                            Label {text:stat.modelData.value;font.family:"Consolas";font.pixelSize:stat.raw?12:13;font.bold:!stat.raw}
                        }
                    }
                }
            }
        }
    }

    readonly property bool hoverHighlight: true

    component Icons: QtObject {
        property string drive
        property string warning
        property string critical
        property string healthy
    }

    component Settings: QtObject {
        required property Theme theme
        readonly property var purr: theme["purrlescence"] ?? null

        property string barVolume: "C"
        property int updateInterval: 60000
        property int popupInterval: 5000
        property string lhmUrl: "http://localhost:8085/data.json"
        property real nvmeWarnTemp: 70
        property real nvmeCritTemp: 80
        property real ssdWarnTemp: 60
        property real ssdCritTemp: 70
        property real hddWarnTemp: 50
        property real hddCritTemp: 55
        property real lifeWarn: 20
        property real lifeCrit: 10
        property real spareMargin: 10
        property real usedWarn: 90
        property real usedCrit: 95
        property color textColor: theme.colors.textSecondary
        property color alertTextColor: theme.colors.text
        property color warningColor: theme.colors.warning
        property color criticalColor: theme.colors.critical
        property color usageColor: theme.colors.accent
        property color trackColor: theme.colors.divider
        property font font
        property font iconFont
        iconFont.family: theme.bar.iconFont.family
        iconFont.weight: theme.bar.iconFont.weight
        iconFont.variableAxes: theme.bar.iconFont.variableAxes
        property int iconSize: theme.bar.iconFont.pixelSize
        readonly property Icons icons: Icons {
            drive: "\ueda2"
            warning: "\ue7ba"
            critical: "\uea39"
            healthy: "\ue73e"
        }
        property real itemRadius: purr?.itemRadius ?? 4
        property real cardRadius: purr?.radius ?? 8
        property int rowSpacing: purr?.rowSpacing ?? 8
        property int popupPadding: purr?.popupPadding ?? 12
        property int popupWidth: 380
        property color popupColor: theme.popup.background
        property color popupBorderColor: theme.popup.border
        property color popupTextColor: theme.colors.text
        property color popupSecondaryTextColor: theme.colors.textSecondary
        property color popupDividerColor: theme.colors.divider
        property color popupHoverColor: theme.colors.hover
        property color cardColor: theme.colors.card
        property color cardBorderColor: theme.colors.cardBorder
        property real popupRadius: theme.popup.radius
        property real popupGap: theme.popup.gap
        property int popupOpenDuration: theme.popup.openDuration
        property int popupCloseDuration: theme.popup.closeDuration
        property font popupFont
        popupFont.family: theme.popup.font.family
        popupFont.pixelSize: 13
        property font popupStrongFont
        popupStrongFont.family: theme.popup.font.family
        popupStrongFont.pixelSize: 13
        popupStrongFont.weight: 600
        property font popupSmallFont
        popupSmallFont.family: theme.popup.font.family
        popupSmallFont.pixelSize: 12
        property font popupTitleFont
        popupTitleFont.family: theme.popup.font.family
        popupTitleFont.pixelSize: 16
        popupTitleFont.weight: 600
        property font popupIconFont
        popupIconFont.family: theme.popup.iconFont.family
        popupIconFont.weight: theme.popup.iconFont.weight
        popupIconFont.variableAxes: theme.popup.iconFont.variableAxes
    }

    required property BarBase bar
    readonly property Theme theme: bar.theme
    readonly property Settings settings: Settings {
        theme: root.theme
    }

    readonly property string edge: bar.edge
    readonly property bool shown: true

    readonly property string prefsId: "ruvez.drives"
    readonly property PrefsReader stored: PrefsReader {
        addon: root.prefsId
    }
    readonly property var prefsValues: stored.values

    function prefsReload() {
        stored.reload()
    }
    readonly property string prefsTitle: qsTr("Диски")

    readonly property var ownSettings: Logic.ownSettings({
        barVolume: settings.barVolume, updateInterval: settings.updateInterval,
        popupInterval: settings.popupInterval, lhmUrl: settings.lhmUrl,
        nvmeWarnTemp: settings.nvmeWarnTemp, nvmeCritTemp: settings.nvmeCritTemp,
        ssdWarnTemp: settings.ssdWarnTemp, ssdCritTemp: settings.ssdCritTemp,
        hddWarnTemp: settings.hddWarnTemp, hddCritTemp: settings.hddCritTemp,
        lifeWarn: settings.lifeWarn, lifeCrit: settings.lifeCrit, spareMargin: settings.spareMargin,
        usedWarn: settings.usedWarn, usedCrit: settings.usedCrit,
    })
    readonly property var defaults: Logic.resolveSettings({}, ownSettings)
    readonly property var resolved: Logic.resolveSettings(prefsValues, ownSettings)
    readonly property string lhmUrl: Logic.lhmAddress(prefsValues, settings.lhmUrl, resolved)

    readonly property var prefsItems: [
        { label: qsTr("Диск на панели"), key: "barVolume", type: "choice", default: defaults.barVolume,
          choices: Logic.volumeChoices(report.disks, resolved.barVolume, qsTr("не найден")) },
        { label: qsTr("Почти заполнен от"), key: "usedWarn", type: "number", min: 50, max: 100, step: 1, unit: "%",
          default: defaults.usedWarn },
        { label: qsTr("Переполнен от"), key: "usedCrit", type: "number", min: 50, max: 100, step: 1, unit: "%",
          default: defaults.usedCrit },
        { label: qsTr("Опрос LibreHardwareMonitor"), key: "lhm", type: "toggle", default: defaults.lhm,
          hint: qsTr("Для температуры и износа включите Remote Web Server в LibreHardwareMonitor.") },
        { label: qsTr("Порт сервера"), key: "lhmPort", type: "number", min: 1, max: 65535, step: 1,
          default: defaults.lhmPort },
        { label: qsTr("Нагрев NVMe от"), key: "nvmeWarnTemp", type: "number", min: 30, max: 100, step: 1,
          unit: "°C", default: defaults.nvmeWarnTemp,
          hint: qsTr("Для дисков без собственных порогов.") },
        { label: qsTr("Перегрев NVMe от"), key: "nvmeCritTemp", type: "number", min: 30, max: 100, step: 1,
          unit: "°C", default: defaults.nvmeCritTemp },
        { label: qsTr("Нагрев SSD от"), key: "ssdWarnTemp", type: "number", min: 30, max: 100, step: 1,
          unit: "°C", default: defaults.ssdWarnTemp },
        { label: qsTr("Перегрев SSD от"), key: "ssdCritTemp", type: "number", min: 30, max: 100, step: 1,
          unit: "°C", default: defaults.ssdCritTemp },
        { label: qsTr("Нагрев HDD от"), key: "hddWarnTemp", type: "number", min: 30, max: 100, step: 1,
          unit: "°C", default: defaults.hddWarnTemp },
        { label: qsTr("Перегрев HDD от"), key: "hddCritTemp", type: "number", min: 30, max: 100, step: 1,
          unit: "°C", default: defaults.hddCritTemp },
        { label: qsTr("Износ: ресурс ниже"), key: "lifeWarn", type: "number", min: 0, max: 100, step: 1, unit: "%",
          default: defaults.lifeWarn, hint: qsTr("Остаток ресурса по данным LibreHardwareMonitor.") },
        { label: qsTr("Критический износ: ресурс ниже"), key: "lifeCrit", type: "number", min: 0, max: 100, step: 1, unit: "%",
          default: defaults.lifeCrit },
        { label: qsTr("Запас до порога резерва"), key: "spareMargin", type: "number", min: 0, max: 100, step: 1, unit: "%",
          default: defaults.spareMargin, hint: qsTr("Предупреждение при приближении к порогу резерва самого диска.") },
        { label: qsTr("Проверять каждые"), key: "updateSeconds", type: "number", min: 10, max: 3600, step: 10,
          unit: qsTr("с"), default: defaults.updateSeconds },
        { label: qsTr("При открытом окне — каждые"), key: "popupSeconds", type: "number", min: 1, max: 60, step: 1,
          unit: qsTr("с"), default: defaults.popupSeconds },
    ]

    readonly property var thresholds: ({
        nvmeWarnTemp: resolved.nvmeWarnTemp, nvmeCritTemp: resolved.nvmeCritTemp,
        ssdWarnTemp: resolved.ssdWarnTemp, ssdCritTemp: resolved.ssdCritTemp,
        hddWarnTemp: resolved.hddWarnTemp, hddCritTemp: resolved.hddCritTemp,
        lifeWarn: resolved.lifeWarn, lifeCrit: resolved.lifeCrit, spareMargin: resolved.spareMargin,
        usedWarn: resolved.usedWarn, usedCrit: resolved.usedCrit,
    })
    readonly property var report: Logic.evaluate(
        Logic.join(Logic.parseWindows(DrivesState.windowsData), DrivesState.lhmDrives), thresholds)
    readonly property var barVolume: Logic.findVolume(report.disks, resolved.barVolume)
    readonly property color stateColor: report.state === "critical" ? settings.criticalColor
        : report.state === "warning" ? settings.warningColor : settings.textColor
    readonly property color barBehind: Qt.alpha(settings.theme.bar.background, 1)
    readonly property color labelColor: report.state !== "warning" && report.state !== "critical" ? settings.textColor
        : Logic.readable(stateColor, barBehind, 4.5, settings.alertTextColor)
    readonly property color iconColor: Logic.readable(stateColor, barBehind, 3, settings.alertTextColor)
    readonly property string summary: report.state === "ok" ? qsTr("Диски в норме") : Logic.firstReason(report)

    function refresh() {
        DrivesState.refresh()
    }

    property bool countedVisible: false
    property bool countedOpen: false
    function syncCounts(gone: bool) {
        const shownNow = !gone && root.visible
        if (shownNow !== countedVisible) {
            countedVisible = shownNow
            DrivesState.visibleWidgets += shownNow ? 1 : -1
        }
        const openNow = !gone && popup.visible
        if (openNow !== countedOpen) {
            countedOpen = openNow
            DrivesState.openPopups += openNow ? 1 : -1
        }
    }
    onVisibleChanged: syncCounts(false)

    function openVolume(letter: string) {
        Qt.openUrlExternally("file:///" + letter + ":/")
    }

    function placePopup() {
        if (popup.repositionLauncher()) return
        popup.side = edge === "bottom" ? "above" : edge === "right" ? "left" : edge === "left" ? "right" : "below"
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

    function popupOptions(context: var): var {
        return {open: target => {
            root.refresh()
            if (!target.prepareLauncher(context)) root.placePopup()
            target.open()
        }}
    }

    function togglePopup() {
        Shared.PopupCoordinator.toggle("drives.main", popup, popupOptions())
    }

    function openGroupedPopup(context) {
        Shared.PopupCoordinator.request("drives.main", popup, popupOptions(context))
    }

    implicitWidth: row.implicitWidth
    implicitHeight: row.implicitHeight
    activeFocusOnTab: true
    Accessible.role: Accessible.Button
    Accessible.name: [Logic.barLabel(barVolume), summary].filter(part => part !== "").join(", ")
    Accessible.onPressAction: togglePopup()
    Keys.onReturnPressed: togglePopup()
    Keys.onSpacePressed: togglePopup()

    function pollWith() {
        DrivesState.lhmUrl = lhmUrl
        DrivesState.updateInterval = resolved.updateSeconds * 1000
        DrivesState.popupInterval = resolved.popupSeconds * 1000
    }
    onLhmUrlChanged: pollWith()
    onResolvedChanged: pollWith()
    Component.onCompleted: {
        pollWith()
        syncCounts(false)
    }
    Component.onDestruction: {
        details.hide()
        popup.hide()
        syncCounts(true)
    }

    Connections {
        target: root.Window.window
        function onVisibleChanged() {
            if (!root.Window.window?.visible) {
                details.hide()
                popup.hide()
            }
        }
        function onXChanged() { if (popup.visible) root.placePopup() }
        function onYChanged() { if (popup.visible) root.placePopup() }
    }

    Connections {
        target: popup
        function onVisibleChanged() { root.syncCounts(false) }
        function onHeightChanged() { if (popup.visible) root.placePopup() }
    }

    Row {
        id: row

        height: parent.height
        spacing: 6

        Text {
            anchors.verticalCenter: parent.verticalCenter
            text: root.report.state === "critical" ? root.settings.icons.critical
                : root.report.state === "warning" ? root.settings.icons.warning : root.settings.icons.drive
            textFormat: Text.PlainText
            color: root.iconColor
            font.family: root.settings.iconFont.family
            font.weight: root.settings.iconFont.weight
            font.variableAxes: root.settings.iconFont.variableAxes
            font.pixelSize: root.settings.iconSize
        }

        Label {
            anchors.verticalCenter: parent.verticalCenter
            visible: text !== ""
            text: Logic.barLabel(root.barVolume)
            textFormat: Text.PlainText
            color: root.labelColor
            font: root.settings.font
        }
    }

    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        cursorShape: Qt.PointingHandCursor
        onClicked: mouse => {
            if (mouse.button === Qt.RightButton)
                root.openVolume(root.barVolume?.letter ?? root.resolved.barVolume)
            else
                root.togglePopup()
        }
    }

    DrivesTooltip {
        bar: root.bar
        text: [root.barVolume ? Logic.volumeName(root.barVolume) + " " + Logic.volumeText(root.barVolume) : "", root.summary]
            .filter(part => part !== "").join(" · ")
    }

    Shared.AnimatedPopup {
        id: popup

        title: qsTr("Диски")
        width: root.settings.popupWidth
        height: Math.min(popupContent.implicitHeight, root.Screen.desktopAvailableHeight - 40)
        anchor: root
        font: root.settings.popupFont
        theme: root.theme
        surfaceItem: surface

        Rectangle {
            id: surface

            anchors.fill: parent
            radius: root.settings.popupRadius
            color: root.settings.popupColor
            border.width: 1
            border.color: root.settings.popupBorderColor

            ColumnLayout {
                id: popupContent

                anchors.fill: parent
                spacing: 0

                ColumnLayout {
                    Layout.fillWidth: true
                    Layout.margins: root.settings.popupPadding
                    spacing: 2

                    Text {
                        Layout.fillWidth: true
                        text: qsTr("Диски")
                        textFormat: Text.PlainText
                        color: root.settings.popupTextColor
                        font: root.settings.popupTitleFont
                    }

                    Button {
                        Layout.fillWidth: true
                        text: "S.M.A.R.T. и активность"
                        enabled: !smartReader.running && root.report.disks.length>0
                        onClicked: root.inspectDisk(root.report.disks[0])
                    }
                }

                LoadingLine {
                    Layout.fillWidth: true
                    running: DrivesState.windowsReader.running
                    trackColor: root.settings.popupDividerColor
                }

                Flickable {
                    id: list

                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    Layout.minimumHeight: 0
                    Layout.preferredHeight: cards.implicitHeight + 2 * root.settings.popupPadding
                    clip: true
                    contentHeight: cards.implicitHeight + 2 * root.settings.popupPadding
                    boundsBehavior: Flickable.StopAtBounds
                    ScrollBar.vertical: ScrollBar {}

                    ColumnLayout {
                        id: cards

                        x: root.settings.popupPadding
                        y: root.settings.popupPadding
                        width: list.width - 2 * root.settings.popupPadding
                        spacing: root.settings.rowSpacing

                        Repeater {
                            model: popup.visible ? root.report.disks : []

                            DiskCard {
                                required property var modelData

                                Layout.fillWidth: true
                                disk: modelData
                                settings: root.settings
                                theme: root.theme
                                onInspect: root.inspectDisk(modelData)
                                onOpenVolume: letter => root.openVolume(letter)
                            }
                        }

                        Text {
                            Layout.fillWidth: true
                            visible: root.report.disks.length === 0
                            wrapMode: Text.Wrap
                            text: DrivesState.windowsReader.running ? qsTr("Получение данных…")
                                : DrivesState.windowsReader.error ? qsTr("Не удалось получить список дисков") : qsTr("Диски не найдены")
                            textFormat: Text.PlainText
                            color: root.settings.popupSecondaryTextColor
                            font: root.settings.popupFont
                        }
                    }
                }
            }
        }
    }
}
