pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import QtQuick.Dialogs as Dialogs
import QtCore as Core
import Yasb
import Yasb.Bar
import Yasb.Common
import Yasb.Themes
import "../ruvez.shared" as Shared
import "Msu2Logic.js" as Logic

Item {
    id: root
    required property BarBase bar
    readonly property Theme theme: bar.theme
    readonly property string dataFolder: Environment.value("LOCALAPPDATA").replace(/\\/g, "/") + "/YASB/"
    readonly property string folder: "file:///" + dataFolder
    readonly property var modes: ["System","Disks","Network","Clock","Polling","Music","Visualiser","Micro","System & Temp","Network & Stat","Clock & AI","Photo","Cycle","Bypass","Display"]
    readonly property var modeLabels: ["Система","Диски","Сеть","Часы","Опрос мыши","Музыка","Визуализатор","Микрофон","Система и температура","Сеть и статистика","Часы и ИИ","Фото","Цикл","Дублирование","Второй экран"]
    readonly property var orientations: ["Альбомная","Книжная","Альбомная (перев.)","Книжная (перев.)"]
    readonly property var effects: ["Off","Orbit","Pixel","Slime","Rain","Comet","Pulse"]
    readonly property var effectLabels: ["Нет","Орбита","Пиксели","Слизь","Дождь","Комета","Пульс"]
    readonly property string screenHelper: Logic.windowsFile(Qt.resolvedUrl("Screen.exe"))
    readonly property string rateTarget: prefs.unlimited ? "без ограничения" : "цель: " + prefs.fps + " кадр/с"
    readonly property bool visualiser: prefs.mode === "Visualiser"
    readonly property var musicScenes: [
        { key: "Spectrum", label: "Спектр без сглаживания" },
        { key: "Mirror", label: "Зеркальный спектр" },
        { key: "Scope", label: "Осциллограф" },
        { key: "Retro", label: "Ретро-светодиоды" },
        { key: "Tunnel", label: "Трёхмерный тоннель" },
        { key: "Cube", label: "Каркасный 3D-куб" },
        { key: "Starflight", label: "Полёт среди звёзд" },
        { key: "Kaleidoscope", label: "Калейдоскоп" },
        { key: "Plasma", label: "Ленты плазмы" },
        { key: "Spiral", label: "Призматическая спираль" },
        { key: "Shards", label: "Осколки сигнала" },
        { key: "Terrain", label: "Спектральный рельеф" },
        { key: "Orbits", label: "Орбиты" },
        { key: "Wavefield", label: "Волна частиц" }
    ]
    readonly property int musicSceneIndex: Math.max(0, root.musicScenes.findIndex(scene => scene.key === prefs.musicScene))
    readonly property var musicScene: root.musicScenes[root.musicSceneIndex]
    readonly property bool musicMotion: root.visualiser
        && !["Spectrum", "Mirror", "Scope", "Retro"].includes(root.musicScene.key)
    readonly property bool frequencyScene: root.visualiser && !root.musicMotion && root.musicScene.key !== "Scope"
    readonly property string devicePalette: [theme.colors.accent, theme.colors.text, theme.colors.textSecondary,
        theme.colors.background].map(Logic.rgbHex).join(":")
    onDevicePaletteChanged: if (root.visualiser && sender?.running) applyTiming.restart()
    readonly property bool portrait: prefs.orientation % 2 === 1
    readonly property var dimensions: Logic.dimensions(prefs.pixels, prefs.orientation)
    readonly property string resolution: dimensions.width + " × " + dimensions.height
    readonly property bool mirror: prefs.mode === "Bypass" || prefs.mode === "Display"
    readonly property bool adjustablePoll: !mirror && !visualiser && prefs.mode !== "Photo" && prefs.mode !== "Micro"
    readonly property string modeHint: {
        switch (prefs.mode) {
        case "Display": return "Использует второй рабочий стол Windows. Для MttVDD может потребоваться подтверждение."
        case "Bypass": return "Повторяет изображение основного экрана."
        case "Polling": return "Измеряет частоту опроса, пока вы двигаете мышью."
        case "Micro": return "Показывает пиковый уровень основного микрофона Windows в дБFS."
        case "Visualiser": return root.musicScene.key === "Terrain"
            ? "Слева низкие частоты, справа высокие. Вглубь уходят недавние уровни."
            : "Реагирует на звук, который воспроизводит Windows, а не на микрофон."
        case "Clock & AI": return "Показывает остаток пятичасового лимита в локальном приложении Codex."
        case "Cycle": return "По очереди показывает встроенные экраны."
        case "Photo": return "Показывает изображение с компьютера."
        default: return ""
        }
    }

    property bool devicePresent: false
    property bool presencePending: false
    visible: devicePresent
    property bool changing: false
    property bool connected: false
    property string activeMode: ""
    property string streamSession: ""
    property var spectrumInfo: null
    onStreamSessionChanged: spectrumInfo = null
    onConnectedChanged: if (!connected) spectrumInfo = null
    property double stopDeadline: 0
    property string status: "Connecting:"
    property string actual: ""
    readonly property string badge: connected ? "Работает" : !prefs.streaming ? "Пауза"
        : status === "Disconnected" ? "Не подключён" : status === "Choose a photo" ? "Нужно фото"
        : status === "Connecting:" ? "Подключение" : "Ожидание"

    implicitWidth: devicePresent ? barLabel.implicitWidth + 12 : 0
    implicitHeight: devicePresent ? barLabel.implicitHeight : 0
    activeFocusOnTab: devicePresent
    Accessible.role: Accessible.Button
    Accessible.name: "Мини-экран MSU2, " + badge
    Accessible.onPressAction: togglePopup()
    Keys.onReturnPressed: event => { if (!event.isAutoRepeat) root.togglePopup() }
    Keys.onSpacePressed: event => { if (!event.isAutoRepeat) root.togglePopup() }

    Core.Settings {
        id: prefs
        location: Qt.url(root.folder + "MSU2.ini")
        category: "Display"
        property bool streaming: true
        property string mode: "System"
        property int orientation: 0
        property int seconds: 10
        property bool experimental: false
        property string effect: "Pixel"
        property int fps: 1
        property bool unlimited: false
        property int motionSpeed: 100
        property int spectrumBands: 12
        property string musicScene: "Spectrum"
        property int pollFrames: 1
        property int pixels: 160
        property string photo: ""
    }

    function setStreaming(value: bool) {
        if (prefs.streaming === value) return
        prefs.streaming = value
        restartStream()
    }

    function restartStream() {
        applyTiming.stop()
        prefs.sync()
        changing = true
        connected = false
        actual = ""
        status = !devicePresent ? "Disconnected" : prefs.streaming ? "Connecting:" : "Paused"
        if (sender.running) {
            root.stopDeadline = Date.now() + 1900
            if (!stopper.running) {
                stopper.command = [root.screenHelper, "stop", root.streamSession]
                stopper.run()
            }
        }
        retry.interval = 250
        retry.restart()
    }

    function placePopup(target: var) {
        if (target.repositionLauncher()) return
        target.place(root, bar.edge, theme.popup.gap, "center")
    }

    function screenPopupOptions(context: var): var {
        return {
            open: target => {
                if (!root.devicePresent) return
                if (!target.prepareLauncher(context)) root.placePopup(target)
                target.open()
            },
            canDismiss: target => !target.pinned
        }
    }

    function inheritedPopupContext(source: var): var {
        const screen = source.launcherContext?.screen
        return screen ? {screen, motion: source.launcherContext.motion} : null
    }

    function openMain() {
        if (devicePresent)
            Shared.PopupCoordinator.request("msu2.main", popup, screenPopupOptions(inheritedPopupContext(options)))
    }

    function openSettings() {
        if (devicePresent)
            Shared.PopupCoordinator.request("msu2.settings", options, screenPopupOptions(inheritedPopupContext(popup)))
    }

    function openGroupedPopup(context) {
        if (devicePresent) Shared.PopupCoordinator.request("msu2.main", popup, screenPopupOptions(context))
    }

    function togglePopup() {
        if (!devicePresent) return
        if (options.visible && !options.closing)
            Shared.PopupCoordinator.toggle("msu2.settings", options, screenPopupOptions())
        else
            Shared.PopupCoordinator.toggle("msu2.main", popup, screenPopupOptions())
    }

    Timer { id: applyTiming; interval: 450; onTriggered: root.restartStream() }
    Timer {
        id: retry
        interval: 250
        onTriggered: {
            if (sender.running) {
                if (root.changing && Date.now() >= root.stopDeadline)
                    sender.kill()
                restart()
                return
            }
            root.changing = false
            if (!root.devicePresent) return
            if (!prefs.streaming) { root.status = "Paused"; return }
            if (prefs.mode === "Photo" && !prefs.photo) { root.status = "Choose a photo"; return }
            root.activeMode = prefs.mode
            root.streamSession = Date.now().toString(36) + Math.random().toString(36).slice(2)
            const command = [root.screenHelper, prefs.mode, String(prefs.pixels),
                prefs.mode === "Photo" ? prefs.photo : "-", String(prefs.orientation), String(prefs.unlimited ? 0 : prefs.fps),
                String(prefs.pollFrames), String(prefs.seconds), prefs.effect, String(prefs.motionSpeed), root.streamSession,
                root.visualiser ? root.devicePalette : "-", String(prefs.spectrumBands)]
            if (root.visualiser) command.push(root.musicScene.key)
            sender.command = command
            root.status = "Connecting:"
            sender.run()
        }
    }


    function checkPresence() {
        if (presence.running) {
            presencePending = true
            return
        }
        presence.run()
    }

    function reconcilePresence() {
        if (presencePending) {
            presencePending = false
            presenceSettle.restart()
        }
    }

    function setDevicePresent(value: bool) {
        if (devicePresent === value) return
        devicePresent = value
        if (!value) {
            popup.hide()
            options.hide()
            if (picker.visible) picker.close()
        }
        restartStream()
    }

    Process {
        id: presence
        active: false
        timeout: 1800
        command: [root.screenHelper, "presence"]
        onFinished: code => {
            const reading = Logic.presenceReading(output, code)
            if (reading !== null) root.setDevicePresent(reading)
            root.reconcilePresence()
        }
        onFailed: root.reconcilePresence()
    }

    Timer {
        id: presenceSettle
        interval: 350
        onTriggered: root.checkPresence()
    }

    Timer {
        // Fallback for missed Windows device change notifications.
        running: true
        interval: 15000
        repeat: true
        triggeredOnStart: true
        onTriggered: root.checkPresence()
    }

    Timer {
        id: presenceFollowup
        interval: 1500
        onTriggered: root.checkPresence()
    }

    Connections {
        target: Shared.DeviceEvents
        function onDevicesChanged() {
            presenceSettle.restart()
            presenceFollowup.restart()
        }
    }

    Connections {
        target: root.Window.window
        function onVisibleChanged() {
            if (!root.Window.window?.visible) {
                popup.hide()
                if (!options.pinned) options.hide()
            }
        }
        function onXChanged() { root.reposition() }
        function onYChanged() { root.reposition() }
    }
    function reposition() {
        if (popup.visible) placePopup(popup)
        if (options.visible) placePopup(options)
    }

    Process {
        id: stopper
        active: false
        timeout: 1600
    }

    Process {
        id: sender
        active: false
        format: "lines"
        timeout: 0 // Screen.exe stops on parent exit or the explicit session stop event.
        onReceived: line => {
            if (root.devicePresent && !root.changing && prefs.streaming && Logic.connected(line)) {
                if (!root.connected) console.info("MSU2: first frame sent")
                root.connected = true
                root.status = Logic.lastLine(line)
            }
        }
        onFinished: code => {
            root.connected = false
            root.actual = ""
            if (!root.devicePresent || root.changing || !prefs.streaming) return
            const result = Logic.endStatus(output, code)
            root.status = result.message
            if (result.message === "Disconnected") presenceSettle.restart()
            if (result.retry > 0) {
                retry.interval = result.retry
                retry.restart()
            }
        }
        onFailed: {
            root.connected = false
            root.actual = ""
            if (!root.devicePresent || root.changing || !prefs.streaming) return
            root.status = "Reconnecting:"
            retry.interval = 3000
            retry.restart()
        }
    }

    Timer {
        running: (popup.visible || options.visible) && root.connected
        interval: 1200
        repeat: true
        onTriggered: {
            const path = root.dataFolder + "msu-rate.txt"
            root.actual = FileStore.exists(path) ? Logic.sentRate(FileStore.read(path)) : ""
        }
    }

    Component.onDestruction: {
        changing = true
        if (sender.running) sender.kill()
        popup.hide()
        options.hide()
    }
    Text {
        id: barLabel
        anchors.centerIn: parent
        text: "Мини-экран"
        color: root.theme.colors.text
        font: root.theme.bar.font
    }
    MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: root.togglePopup() }

    Dialogs.FileDialog {
        id: picker
        title: "Выбрать фото"
        nameFilters: ["Изображения (*.png *.jpg *.jpeg *.bmp)"]
        onAccepted: {
            const file = Logic.windowsFile(selectedFile)
            if (!file) return
            prefs.photo = file
            prefs.mode = "Photo"
            root.restartStream()
        }
    }

    readonly property string virtualPanel: Logic.windowsFile(Qt.resolvedUrl("VirtualPanel.exe"))
    readonly property bool usingVirtualDisplay: (prefs.streaming && prefs.mode === "Display") || (sender.running && activeMode === "Display")
    property string virtualState: "pending"
    property string virtualDisplayResult: ""
    property bool removeArmed: false
    property bool confirmDrop: false
    property string networkResult: ""

    Timer {
        interval: 3500
        repeat: true
        triggeredOnStart: true
        running: options.visible && options.presented && !virtualRemover.running
        onTriggered: if (!virtualStatus.running) virtualStatus.run()
    }
    Process {
        id: virtualStatus
        active: false
        timeout: 5000
        command: [root.virtualPanel, "status"]
        onFinished: code => {
            const result = Logic.lastLine(output)
            root.virtualState = code === 0 && (result === "present" || result === "missing") ? result : "error"
        }
        onFailed: root.virtualState = "error"
    }
    Process {
        id: virtualRemover
        active: false
        timeout: 120000
        command: [root.virtualPanel, "remove"]
        onFinished: code => {
            root.virtualDisplayResult = code === 0 ? "Виртуальный экран удалён."
                : code === 1223 ? "Удаление отменено."
                : code === 170 ? "Виртуальный экран ещё используется. Повторите попытку чуть позже."
                : "Windows не удалось удалить виртуальный экран."
            if (!virtualStatus.running) virtualStatus.run()
        }
        onFailed: root.virtualDisplayResult = "Не удалось запустить удаление виртуального экрана."
    }

    property string lastSample: ""
    property double lastWrite: 0
    BatteryMonitor { id: battery; updateInterval: 2500 }
    Loader {
        id: gpu
        active: prefs.streaming && sender.running && ["Polling","System","System & Temp","Cycle"].includes(prefs.mode)
        sourceComponent: GpuMonitor { updateInterval: 1000 }
    }
    Loader {
        id: audio
        active: prefs.streaming && sender.running && ["Music","Cycle"].includes(prefs.mode)
        sourceComponent: NowPlaying {}
    }
    NetworkConnections { id: net }
    Timer {
        id: samples
        interval: 1000
        repeat: true
        running: prefs.streaming && sender.running && !root.mirror && !root.visualiser && prefs.mode !== "Photo"
        triggeredOnStart: true
        onTriggered: {
            const g = gpu.item?.available ? gpu.item.data : null
            const b = battery.available ? battery.data : null
            const track = audio.item?.title || ""
            const sample = [g ? Math.round(g.utilization) : "", g?.mem_total > 0 ? Math.round(g.mem_used * 100 / g.mem_total) : "",
                g?.temp > 0 ? Math.round(g.temp) : "", b && Number.isFinite(b.rate) ? Number(b.rate).toFixed(1) : "", b?.percent ?? "", "",
                net.primary.kind === "wifi" && net.primary.signal > 0 ? Math.round(net.primary.signal) + "%" : "",
                track.replace(/[|\n\r]/g, " ").slice(0, 40)].join("|")
            if ((sample !== root.lastSample || Date.now() - root.lastWrite > 6000) && FileStore.write(root.dataFolder + "msu-data.txt", sample)) {
                root.lastSample = sample
                root.lastWrite = Date.now()
            }
        }
    }


    component DevicePopup: Shared.AnimatedPopup {
        id: window
        anchor: root
        theme: root.theme
        font: root.theme.popup.font
        useBackdrop: false
        startAfterFirstFrame: true
        initialScale: 0.96
        Timer {
            interval: 240
            running: window.visible && !window.presented && !window.closing
            onTriggered: {
                window.presented = true
                window.enter.restart()
            }
        }
    }
    component Option: Button {
        Layout.fillWidth: true
        Layout.minimumHeight: 34
    }
    component SettingsSection: ColumnLayout {
        property string title
        default property alias controls: area.data
        spacing: 7
        Layout.fillWidth: true
        Label {
            text: parent.title
            font.weight: Font.DemiBold
            color: root.theme.colors.textSecondary
        }
        ColumnLayout {
            id: area
            spacing: 7
            Layout.fillWidth: true
        }
    }
    DevicePopup {
        id: popup
        objectName: "msu2Popup"
        title: "Мини-экран MSU2"
        width: Math.min(370, root.Screen.desktopAvailableWidth - 24)
        height: Math.min(root.portrait ? 510 : 354, root.Screen.desktopAvailableHeight - 52)
        surfaceItem: surface
        Rectangle {
            id: surface
            anchors.fill: parent
            radius: root.theme.popup.radius
            color: root.theme.popup.background
            border.color: root.theme.popup.border
            ColumnLayout {
                anchors.fill: parent
                anchors.margins: 16
                spacing: 10
                RowLayout {
                    Layout.fillWidth: true
                    Label { text: "Мини-экран MSU2"; font.pixelSize: 18; font.bold: true; Layout.fillWidth: true }
                    Button { text: "Настройки"; onClicked: root.openSettings() }
                }
                Rectangle {
                    id: preview
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    Layout.minimumHeight: 96
                    color: root.theme.colors.backgroundSecondary
                    border.color: root.theme.popup.border
                    radius: root.theme.popup.radius
                    readonly property bool enabledPreview: popup.visible && popup.presented && root.connected && !root.mirror
                    property int displayedFrame: -1
                    property int loadingFrame: -1
                    property int serial: 0
                    property string displayedRevision: ""
                    property string loadingRevision: ""
                    readonly property string revisionPath: root.dataFolder + "MSU2.preview-revision"
                    onEnabledPreviewChanged: if (!enabledPreview) {
                        loadingFrame = -1
                        displayedFrame = -1
                        displayedRevision = ""
                        loadingRevision = ""
                        for (let i = 0; i < frames.count; ++i) {
                            const image = frames.itemAt(i)
                            if (image) image.source = ""
                        }
                    }
                    function refreshFrame() {
                        if (!enabledPreview || loadingFrame >= 0)
                            return
                        const revision = String(FileStore.read(revisionPath) || "").trim()
                        if (revision === displayedRevision)
                            return
                        const file = Logic.previewFile(revision)
                        if (!file)
                            return
                        const slot = displayedFrame === 0 ? 1 : 0
                        const image = frames.itemAt(slot)
                        if (!image)
                            return
                        loadingRevision = revision
                        loadingFrame = slot
                        image.source = root.folder + file + "?v=" + (++serial)
                    }
                    function finishFrame(slot: int, ready: bool) {
                        if (!enabledPreview || slot !== loadingFrame)
                            return
                        loadingFrame = -1
                        if (ready) {
                            const previous = displayedFrame
                            displayedRevision = loadingRevision
                            displayedFrame = slot
                            if (previous >= 0) frames.itemAt(previous).source = ""
                        }
                        loadingRevision = ""
                    }
                    Repeater {
                        id: frames
                        model: 2
                        delegate: Image {
                            required property int index
                            anchors.fill: parent
                            anchors.margins: 6
                            visible: preview.enabledPreview && preview.displayedFrame === index
                            smooth: false
                            cache: false
                            asynchronous: true
                            fillMode: Image.PreserveAspectFit
                            onStatusChanged: {
                                if (status === Image.Ready || status === Image.Error)
                                    preview.finishFrame(index, status === Image.Ready)
                            }
                        }
                    }
                    MouseArea {
                        id: spectrumPointer
                        anchors.fill: parent
                        hoverEnabled: true
                        acceptedButtons: Qt.NoButton
                        enabled: root.frequencyScene && preview.enabledPreview
                        readonly property int bandIndex: {
                            const info = root.spectrumInfo
                            if (!containsMouse || !info || preview.displayedFrame < 0)
                                return -1
                            const image = frames.itemAt(preview.displayedFrame)
                            if (!image || image.paintedWidth <= 0 || image.paintedHeight <= 0)
                                return -1
                            const point = image.mapFromItem(spectrumPointer, mouseX, mouseY)
                            const x = (point.x - (image.width - image.paintedWidth) / 2) * root.dimensions.width / image.paintedWidth
                            const y = (point.y - (image.height - image.paintedHeight) / 2) * root.dimensions.height / image.paintedHeight
                            if (y < 18 || y >= root.dimensions.height - (root.portrait ? 28 : 25))
                                return -1
                            return Logic.bandAt(x, root.dimensions.width, info.bands.length)
                        }
                        ToolTip.visible: bandIndex >= 0
                        ToolTip.delay: 180
                        ToolTip.text: bandIndex < 0 ? "" : "Полоса " + (bandIndex + 1) + " · "
                            + Logic.frequencyLabel(root.spectrumInfo.bands[bandIndex].low) + " – "
                            + Logic.frequencyLabel(root.spectrumInfo.bands[bandIndex].high)
                    }
                    Timer {
                        running: root.frequencyScene && preview.enabledPreview
                        interval: 600
                        repeat: true
                        triggeredOnStart: true
                        onTriggered: {
                            const path = root.dataFolder + "MSU2.spectrum.json"
                            root.spectrumInfo = FileStore.exists(path)
                                ? Logic.spectrumInfo(FileStore.read(path), root.streamSession, prefs.spectrumBands) : null
                        }
                    }
                    Label {
                        anchors.centerIn: parent
                        width: Math.min(260, parent.width - 24)
                        horizontalAlignment: Text.AlignHCenter
                        wrapMode: Text.Wrap
                        visible: !preview.enabledPreview || preview.displayedFrame < 0
                        text: root.connected ? (root.mirror ? "Предпросмотр скрыт" : "Ожидание кадра…") : Logic.localizedStatus(root.status)
                        color: root.theme.colors.textSecondary
                    }
                    Timer {
                        running: preview.enabledPreview
                        interval: 34
                        repeat: true
                        triggeredOnStart: true
                        onTriggered: preview.refreshFrame()
                    }
                    Timer {
                        running: preview.enabledPreview
                        interval: 1000
                        repeat: true
                        triggeredOnStart: true
                        onTriggered: if (preview.enabledPreview)
                            FileStore.write(root.dataFolder + "msu-preview-watch.txt", String(Date.now()))
                    }
                }
                RowLayout {
                    visible: root.frequencyScene
                    Layout.fillWidth: true
                    Label {
                        visible: !!root.spectrumInfo
                        color: root.theme.colors.textSecondary
                        text: root.spectrumInfo ? Logic.frequencyLabel(root.spectrumInfo.bands[0].low) : ""
                    }
                    Label {
                        Layout.fillWidth: true
                        horizontalAlignment: Text.AlignHCenter
                        elide: Text.ElideRight
                        color: root.theme.colors.textSecondary
                        text: root.spectrumInfo ? Logic.frequencyLabel(root.spectrumInfo.sampleRate) + " — частота дискретизации"
                            : "Ожидание данных о звуке"
                    }
                    Label {
                        visible: !!root.spectrumInfo
                        color: root.theme.colors.textSecondary
                        text: root.spectrumInfo
                            ? Logic.frequencyLabel(root.spectrumInfo.bands[root.spectrumInfo.bands.length - 1].high) : ""
                    }
                }
                Label {
                    Layout.fillWidth: true
                    font.weight: Font.DemiBold
                    elide: Text.ElideRight
                    text: (root.visualiser ? root.musicScene.label : (root.modeLabels[root.modes.indexOf(prefs.mode)] || "Экран")) + "  ·  " + (root.orientations[prefs.orientation] || "Альбомная")
                }
                RowLayout {
                    Layout.fillWidth: true
                    Label {
                        Layout.fillWidth: true
                        color: root.theme.colors.textSecondary
                        elide: Text.ElideRight
                        text: root.connected ? (root.actual ? root.actual + " кадр/с · " + root.rateTarget : Logic.localizedStatus(root.status)) : Logic.localizedStatus(root.status)
                    }
                    Label { text: root.resolution; color: root.theme.colors.textSecondary }
                }
            }
        }
    }
    DevicePopup {
        id: options
        objectName: "msu2Settings"
        title: "Настройки мини-экрана"
        pinned: picker.visible || virtualRemover.running
        width: Math.min(406, root.Screen.desktopAvailableWidth - 24)
        height: Math.min(652, root.Screen.desktopAvailableHeight - 60)
        surfaceItem: sheet
        onVisibleChanged: if (!visible) {
            root.confirmDrop = false
            root.removeArmed = false
            root.networkResult = ""
            if (!virtualRemover.running) root.virtualDisplayResult = ""
        }
        Rectangle {
            id: sheet
            anchors.fill: parent
            radius: root.theme.popup.radius
            color: root.theme.popup.background
            border.color: root.theme.popup.border
            ColumnLayout {
                anchors.fill: parent
                anchors.margins: 16
                spacing: 10
                RowLayout {
                    Layout.fillWidth: true
                    Label { text: "Настройки"; font.pixelSize: 17; font.bold: true; Layout.fillWidth: true }
                    Switch { text: "Передача"; checked: prefs.streaming; onToggled: root.setStreaming(checked) }
                    Button { text: "Готово"; enabled: !options.pinned; onClicked: root.openMain() }
                }
                ScrollView {
                    id: scroll
                    Layout.fillHeight: true
                    Layout.fillWidth: true
                    contentWidth: availableWidth
                    ScrollBar.horizontal.policy: ScrollBar.AlwaysOff
                    clip: true
                    ColumnLayout {
                        width: scroll.availableWidth
                        spacing: 14
                        SettingsSection {
                            title: "Экран"
                            RowLayout {
                                Layout.fillWidth: true
                                Label { text: "Ориентация"; Layout.fillWidth: true }
                                ComboBox {
                                    Accessible.name: "Ориентация экрана"
                                    Layout.preferredWidth: 186
                                    model: root.orientations
                                    currentIndex: prefs.orientation
                                    onActivated: index => { prefs.orientation = index; root.restartStream() }
                                }
                            }
                            RowLayout {
                                Layout.fillWidth: true
                                Label { text: "Содержимое"; Layout.fillWidth: true }
                                ComboBox {
                                    Accessible.name: "Содержимое экрана"
                                    Layout.preferredWidth: 186
                                    model: root.modeLabels
                                    currentIndex: root.modes.indexOf(prefs.mode)
                                    onActivated: index => {
                                        if (root.modes[index] === "Photo" && !prefs.photo) {
                                            currentIndex = Qt.binding(() => root.modes.indexOf(prefs.mode))
                                            picker.open()
                                            return
                                        }
                                        prefs.mode = root.modes[index]
                                        root.restartStream()
                                    }
                                }
                            }
                            Label {
                                visible: text !== ""
                                text: root.modeHint
                                color: root.theme.colors.textSecondary
                                wrapMode: Text.Wrap
                                Layout.fillWidth: true
                            }
                            RowLayout {
                                visible: root.visualiser
                                Layout.fillWidth: true
                                Label { text: "Музыкальная сцена"; Layout.fillWidth: true }
                                ComboBox {
                                    Accessible.name: "Сцена музыкального визуализатора"
                                    Layout.preferredWidth: 186
                                    model: root.musicScenes
                                    textRole: "label"
                                    currentIndex: root.musicSceneIndex
                                    onActivated: index => {
                                        const scene = root.musicScenes[index]
                                        if (scene && prefs.musicScene !== scene.key) {
                                            prefs.musicScene = scene.key
                                            root.restartStream()
                                        }
                                    }
                                }
                            }
                            Option { visible: prefs.mode === "Photo"; text: "Выбрать фото"; onClicked: picker.open() }
                            RowLayout {
                                Layout.fillWidth: true
                                Label { text: "Разрешение"; Layout.fillWidth: true }
                                Repeater {
                                    model: [160, 180]
                                    delegate: Button {
                                        required property int modelData
                                        readonly property var size: Logic.dimensions(modelData, prefs.orientation)
                                        text: size.width + " × " + size.height
                                        highlighted: prefs.pixels === modelData
                                        onClicked: if (prefs.pixels !== modelData) { prefs.pixels = modelData; root.restartStream() }
                                    }
                                }
                            }
                        }
                        SettingsSection {
                            title: "Анимация и частота"
                            RowLayout {
                                Layout.fillWidth: true
                                visible: !root.visualiser
                                enabled: !root.mirror && prefs.mode !== "Photo"
                                Label { text: "Анимация"; Layout.fillWidth: true }
                                ComboBox {
                                    Accessible.name: "Анимация экрана"
                                    Layout.preferredWidth: 186
                                    model: root.effectLabels
                                    currentIndex: root.effects.indexOf(prefs.effect)
                                    onActivated: index => {
                                        if (prefs.effect !== root.effects[index]) {
                                            prefs.effect = root.effects[index]
                                            applyTiming.restart()
                                        }
                                    }
                                }
                            }
                            RowLayout {
                                Layout.fillWidth: true
                                visible: !root.visualiser || root.musicMotion
                                enabled: root.musicMotion || (!root.mirror && !root.visualiser && prefs.mode !== "Photo" && prefs.effect !== "Off")
                                Label { text: "Скорость движения (%)"; Layout.fillWidth: true }
                                SpinBox {
                                    Accessible.name: "Скорость анимации в процентах"
                                    from: 25; to: 300; stepSize: 5
                                    editable: true; value: prefs.motionSpeed
                                    onValueModified: { prefs.motionSpeed = value; applyTiming.restart() }
                                }
                            }
                            RowLayout {
                                Layout.fillWidth: true
                                visible: root.frequencyScene || (root.visualiser && root.musicScene.key === "Terrain")
                                Label { text: "Полосы спектра"; Layout.fillWidth: true }
                                SpinBox {
                                    Accessible.name: "Число частотных полос визуализатора"
                                    from: 4; to: 24
                                    editable: true; value: prefs.spectrumBands
                                    onValueModified: { prefs.spectrumBands = value; applyTiming.restart() }
                                }
                            }
                            RowLayout {
                                Layout.fillWidth: true
                                Label { text: root.actual && root.connected ? "Кадров в секунду · " + root.actual + " отправлено" : "Кадров в секунду"; Layout.fillWidth: true }
                                SpinBox {
                                    Accessible.name: "Целевая частота кадров"
                                    from: 1; to: 300
                                    enabled: !prefs.unlimited
                                    editable: true; value: prefs.fps
                                    onValueModified: { prefs.fps = value; applyTiming.restart() }
                                }
                            }
                            Switch {
                                text: "Без ограничения частоты кадров"
                                checked: prefs.unlimited
                                onToggled: { prefs.unlimited = checked; applyTiming.restart() }
                            }
                            RowLayout {
                                Layout.fillWidth: true
                                enabled: root.adjustablePoll
                                Label { text: "Опрос через каждые N кадров"; Layout.fillWidth: true }
                                SpinBox {
                                    Accessible.name: "Опрос через каждые N кадров"
                                    from: 1; to: 600; editable: true; value: prefs.pollFrames
                                    onValueModified: { prefs.pollFrames = value; applyTiming.restart() }
                                }
                            }
                            RowLayout {
                                Layout.fillWidth: true
                                Label { text: "Интервал смены (с)"; Layout.fillWidth: true }
                                SpinBox {
                                    Accessible.name: "Интервал смены в секундах"
                                    from: 2; to: 3600; editable: true; value: prefs.seconds
                                    onValueModified: { prefs.seconds = value; applyTiming.restart() }
                                }
                            }
                        }
                        SettingsSection {
                            title: "Устройство"
                            Label {
                                text: root.virtualDisplayResult || (root.usingVirtualDisplay ? "Остановите передачу второго экрана перед удалением."
                                    : root.virtualState === "present" ? "Виртуальный экран MttVDD найден."
                                    : root.virtualState === "missing" ? "Виртуальный экран MttVDD не найден."
                                    : root.virtualState === "error" ? "Не удалось проверить MttVDD."
                                    : "Поиск MttVDD…")
                                Layout.fillWidth: true
                                wrapMode: Text.Wrap
                                color: root.theme.colors.textSecondary
                            }
                            RowLayout {
                                Layout.fillWidth: true
                                Button {
                                    text: virtualRemover.running ? "Удаление…" : root.removeArmed ? "Подтвердить удаление" : "Удалить виртуальный экран"
                                    enabled: root.virtualState === "present" && !root.usingVirtualDisplay && !virtualRemover.running
                                    onClicked: {
                                        if (!root.removeArmed) { root.removeArmed = true; return }
                                        root.removeArmed = false
                                        root.virtualDisplayResult = ""
                                        virtualRemover.run()
                                    }
                                }
                                Button { visible: root.removeArmed; text: "Отмена"; onClicked: root.removeArmed = false }
                            }
                            RowLayout {
                                Layout.fillWidth: true
                                Button {
                                    text: root.confirmDrop ? "Подтвердить сброс" : "Сбросить статистику сети"
                                    onClicked: {
                                        if (!root.confirmDrop) { root.confirmDrop = true; return }
                                        const markerSaved = FileStore.write(root.dataFolder + "reset-network", "reset")
                                        const totalsSaved = FileStore.write(root.dataFolder + "NetworkStats.tmp", "0|0")
                                        root.networkResult = markerSaved && totalsSaved ? "Статистика сети сброшена." : "Не удалось сохранить все изменения."
                                        root.confirmDrop = false
                                    }
                                }
                                Button { visible: root.confirmDrop; text: "Отмена"; onClicked: root.confirmDrop = false }
                            }
                            Label {
                                text: root.networkResult
                                visible: text !== ""
                                color: root.theme.colors.textSecondary
                                wrapMode: Text.Wrap
                                Layout.fillWidth: true
                            }
                        }
                    }
                }
            }
        }
    }
}
