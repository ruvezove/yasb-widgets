pragma ComponentBehavior: Bound

import QtQuick
import QtCore as Core
import QtQuick.Controls
import QtQuick.Effects
import QtQuick.Layouts
import Yasb
import Yasb.Bar
import Yasb.Common
import Yasb.Themes
import "../ruvez.shared" as Shared
import "MusicBackdropLogic.js" as BackdropLogic

Item {
    id: media

    component PopupIcons: QtObject {
        property string like
        property string dislike
        property string cover
        property string shuffle
        property string previous
        property string play
        property string pause
        property string next
        property string repeat
        property string repeatOne
    }

    component Settings: QtObject {
        required property Theme theme

        property bool hideEmpty: true
        property bool showProgress: false
        property int maxLabelWidth: 200
        property int popupWidth: 280
        property int imageSize: 212
        property int imageRadius: 12
        property bool artworkBackground: true
        property real artworkDim: 0.77
        property color activeColor: theme.colors.success
        property color textColor: theme.colors.text
        property font font: theme.bar.font
        property color primaryGlyphColor: theme.colors.textOnAccent
        property color popupColor: theme.popup.background
        property color popupBorderColor: theme.popup.border
        property color popupTextColor: theme.colors.text
        property real popupRadius: theme.popup.radius
        property real popupGap: theme.popup.gap
        property int popupOpenDuration: theme.popup.openDuration
        property int popupCloseDuration: theme.popup.closeDuration
        property font popupFont
        popupFont.family: theme.popup.font.family
        popupFont.pixelSize: 13
        readonly property PopupIcons popupIcons: PopupIcons {
            like: "\ueb51"
            dislike: "\uea92"
            cover: "\ue8d6"
            shuffle: "\ue8b1"
            previous: "\uf8ac"
            play: "\uf5b0"
            pause: "\uf8ae"
            next: "\uf8ad"
            repeat: "\ue8ee"
            repeatOne: "\ue8ed"
        }
        property font popupIconFont
        popupIconFont.family: theme.popup.iconFont.family
        popupIconFont.weight: theme.popup.iconFont.weight
        popupIconFont.variableAxes: theme.popup.iconFont.variableAxes
        property int playIconSize: 20
        property int controlIconSize: 16
        property int coverIconSize: 40
        property font trackTitleFont
        trackTitleFont.family: theme.popup.font.family
        trackTitleFont.pixelSize: 15
        trackTitleFont.weight: 600
        property font artistFont
        artistFont.family: theme.popup.font.family
        artistFont.pixelSize: 12
        artistFont.weight: 600
        property font timeFont
        timeFont.family: theme.popup.font.family
        timeFont.pixelSize: 11
        property color popupSecondaryTextColor: theme.colors.textSecondary
        property color popupHoverColor: theme.colors.hover
        property color accentColor: theme.colors.accent
    }

    required property BarBase bar
    readonly property Theme theme: bar.theme
    readonly property Settings settings: Settings {
        theme: media.theme
    }
    readonly property bool yandex: player.available && /ru\.yandex\.desktop\.music|yandex[ ._-]*music|яндекс[ ._-]*музыка/i.test([player.appId, player.appName, player.process].join(" "))
    property string feedback: ""
    function ratingStatus(message: string): string {
        const labels = {
            "Open the main Yandex Music window.": "Открой основное окно Яндекс Музыки.",
            "Open Yandex Music first.": "Сначала открой Яндекс Музыку.",
            "Release the shortcut keys and try again.": "Отпусти клавиши и попробуй ещё раз.",
            "Bring Yandex Music to the front.": "Выведи Яндекс Музыку на передний план.",
            "Windows blocked the shortcut.": "Windows заблокировала сочетание.",
            "Like shortcut sent": "Команда «Нравится» отправлена.",
            "Dislike shortcut sent": "Команда «Не нравится» отправлена."
        }
        return labels[message] || "Не удалось передать сочетание."
    }
    function rate(action: string) {
        if (!yandex || rating.running) return
        feedback = "Отправляю…"
        rating.command = [decodeURIComponent(String(Qt.resolvedUrl("Rating.exe")).substring(8)), action]
        rating.run()
    }
    Process {
        id: rating
        active: false
        timeout: 8000
        onFinished: code => {
            media.feedback = media.ratingStatus(String(output).trim())
            resetFeedback.restart()
        }
        onFailed: {
            media.feedback = "Не удалось передать сочетание."
            resetFeedback.restart()
        }
    }
    Timer { id: resetFeedback; interval: 2400; onTriggered: media.feedback = "" }

    readonly property bool dark: theme.dark
    readonly property string edge: bar.edge
    Core.Settings {
        id: prefs
        location: Qt.url("file:///" + Environment.value("LOCALAPPDATA").replace(/\\/g, "/") + "/YASB/MusicView.ini")
        category: "Music"
        property bool equalizer: true
        property int labelWidth: 0
        property string backdropMode: "beat"
    }
    readonly property var backdropModes: [
        { value: "static", label: "Статичный" },
        { value: "beat", label: "В такт" },
        { value: "depth", label: "Объёмный 3D" }
    ]
    readonly property int backdropIndex: {
        const index = backdropModes.findIndex(entry => entry.value === prefs.backdropMode)
        return index < 0 ? 1 : index
    }
    readonly property string backdropMode: backdropModes[backdropIndex].value
    readonly property bool backdropListening: popup.visible && !popup.closing && player.available
        && player.playing && backdropMode !== "static"
    property var backdropSignal: BackdropLogic.empty()
    onBackdropListeningChanged: if (!backdropListening) backdropSignal = BackdropLogic.empty()

    property bool windowsAnimations: false
    readonly property bool coverMotion: windowsAnimations && settings.popupOpenDuration > 0
        && theme["reduceMotion"] !== true && theme["reducedMotion"] !== true

    function checkCoverMotion() {
        windowsAnimations = false
        if (motionCheck.running || settings.popupOpenDuration <= 0) return
        const match = /^file:\/\/\/([a-zA-Z]:\/[^?#]+)$/.exec(String(
            Qt.resolvedUrl("../ruvez.controlcenter/ControlCenterWindows.exe")))
        if (!match) return
        const path = decodeURIComponent(match[1]).replace(/\//g, "\\")
        if (!FileStore.exists(path)) return
        motionCheck.command = [path, "motion"]
        motionCheck.run()
    }

    Process {
        id: motionCheck
        active: false
        format: "jsonLines"
        timeout: 2000
        onReceived: value => { media.windowsAnimations = value?.status === "ok" && value.animationsEnabled === true }
        onFailed: media.windowsAnimations = false
    }

    readonly property int widthLimit: Math.max(80, Math.min(400, prefs.labelWidth || settings.maxLabelWidth))
    readonly property string label: [player.title, player.artist].filter(part => part).join(" - ") || player.appName || "Ничего не играет"

    function time(seconds: real): string {
        const total = Math.max(0, Math.floor(seconds))
        const pad = value => String(value).padStart(2, "0")
        const hours = Math.floor(total / 3600)
        const minutes = Math.floor(total % 3600 / 60)
        return hours > 0 ? `${hours}:${pad(minutes)}:${pad(total % 60)}` : `${minutes}:${pad(total % 60)}`
    }

    function placePopup() {
        popup.place(media, edge, settings.popupGap, "center")
    }

    function togglePopup() {
        Shared.PopupCoordinator.toggle("music.main", popup, {
            open: target => { placePopup(); target.open() },
            canDismiss: target => !target.pinned
        })
    }

    function toggleSizing() {
        Shared.PopupCoordinator.toggle("music.options", sizing, {
            open: target => {
                target.place(media, media.edge, media.settings.popupGap, "center")
                target.open()
            }
        })
    }

    readonly property bool shown: !settings.hideEmpty || player.available

    implicitWidth: shown ? marquee.width + (prefs.equalizer ? 36 : 0) : 0
    implicitHeight: shown ? marquee.height : 0
    visible: shown
    activeFocusOnTab: true
    Accessible.role: Accessible.Button
    Accessible.name: media.label
    Accessible.onPressAction: togglePopup()
    Keys.onReturnPressed: togglePopup()
    Keys.onSpacePressed: togglePopup()

    Component.onDestruction: { popup.hide(); sizing.hide() }

    NowPlaying {
        id: player
        positionInterval: popup.visible ? 250 : 1000
    }

    Connections {
        target: media.Window.window
        function onVisibleChanged() {
            if (!media.Window.window?.visible) { popup.hide(); sizing.hide() }
        }
        function onXChanged() { if (popup.visible) media.placePopup() }
        function onYChanged() { if (popup.visible) media.placePopup() }
    }

    MouseArea {
        anchors.fill: parent
        cursorShape: Qt.PointingHandCursor
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        onClicked: mouse => {
            if (mouse.button === Qt.RightButton)
                media.toggleSizing()
            else
                media.togglePopup()
        }
        onWheel: wheel => {
            const delta = wheel.angleDelta.y || wheel.angleDelta.x
            if (delta !== 0)
                player.switchSession(delta > 0 ? -1 : 1)
        }
    }

    component CoverPalette: Item {
        id: palette
        required property string coverUrl
        required property bool samplingActive
        required property bool allowMotion
        required property color fallbackTint
        readonly property color targetTint: chosen === null ? fallbackTint : chosen
        property color displayTint: targetTint
        property var chosen: null
        property string sampledSource: ""
        property string pendingSource: ""

        Behavior on displayTint {
            enabled: palette.samplingActive && palette.allowMotion
            ColorAnimation { duration: 450; easing.type: Easing.OutCubic }
        }

        function releaseSample() {
            const url = pendingSource
            pendingSource = ""
            if (url) sampleCanvas.unloadImage(url)
        }

        function refresh() {
            if (pendingSource && (!samplingActive || pendingSource !== coverUrl)) releaseSample()
            if (!samplingActive) {
                missing.stop()
                sampledSource = ""
                chosen = null
                return
            }
            // The Windows session supplies a local revisioned image. No other URL is requested
            // and Qt asks the provider for only a small palette sample.
            if (!/^image:\/\/media-art\/[0-9]+$/.test(coverUrl)) {
                sampledSource = ""
                if (chosen !== null && !missing.running) missing.start()
                return
            }
            if (!sampleCanvas.available || coverUrl === sampledSource) return
            if (!pendingSource) {
                missing.stop()
                pendingSource = coverUrl
                sampleCanvas.loadImage(pendingSource, Qt.size(sampleCanvas.width, sampleCanvas.height))
            }
            if (sampleCanvas.isImageLoaded(pendingSource)) {
                sampleCanvas.requestPaint()
            } else if (sampleCanvas.isImageError(pendingSource)) {
                sampledSource = pendingSource
                releaseSample()
                if (chosen !== null) missing.restart()
            }
        }

        onSamplingActiveChanged: refresh()
        onCoverUrlChanged: refresh()

        Timer {
            id: missing
            interval: 650
            onTriggered: if (palette.samplingActive) palette.chosen = null
        }

        Canvas {
            id: sampleCanvas
            width: 32
            height: 32
            opacity: 0
            renderTarget: Canvas.Image
            renderStrategy: Canvas.Immediate
            onAvailableChanged: if (available) palette.refresh()
            onImageLoaded: palette.refresh()
            onPaint: {
                const url = palette.pendingSource
                if (!available || !palette.samplingActive || url !== palette.coverUrl
                    || !url || !isImageLoaded(url)) return
                const ctx = getContext("2d")
                ctx.clearRect(0, 0, width, height)
                ctx.drawImage(url, 0, 0, width, height)
                const color = BackdropLogic.coverTint(ctx.getImageData(0, 0, width, height).data, width, height)
                palette.sampledSource = url
                palette.releaseSample()
                palette.chosen = color === null ? null : Qt.rgba(color[0], color[1], color[2], 1)
            }
        }
    }

    component TrackLine: Item {
        id: line
        required property string caption
        required property int limit
        readonly property int distance: Math.ceil(first.implicitWidth) + 36
        readonly property bool overflow: first.implicitWidth > width
        property real offset: 0
        width: Math.min(limit, Math.ceil(first.implicitWidth))
        height: Math.ceil(first.implicitHeight)
        clip: true

        function reset() {
            scroll.stop()
            offset = 0
            if (overflow && visible) scroll.start()
        }
        onCaptionChanged: Qt.callLater(reset)
        onDistanceChanged: Qt.callLater(reset)
        onWidthChanged: Qt.callLater(reset)
        onVisibleChanged: Qt.callLater(reset)
        Component.onCompleted: Qt.callLater(reset)

        Text {
            id: first
            x: -line.offset
            text: line.caption
            textFormat: Text.PlainText
            font: media.settings.font
            color: media.settings.textColor
        }
        Text {
            visible: line.overflow
            x: first.x + line.distance
            text: first.text
            textFormat: Text.PlainText
            font: first.font
            color: first.color
        }
        SequentialAnimation {
            id: scroll
            loops: Animation.Infinite
            PauseAnimation { duration: 1100 }
            NumberAnimation {
                target: line
                property: "offset"
                from: 0
                to: line.distance
                duration: Math.round(line.distance * 1000 / 28)
                easing.type: Easing.Linear
            }
            PropertyAction { target: line; property: "offset"; value: 0 }
        }
    }

    Loader {
        id: backdropAudio
        active: media.backdropListening
        sourceComponent: AudioLevels {
            source: "auto"
            bands: 4
            stereo: false
            monoChannel: "average"
            freqMin: 35
            freqMax: 650
            sensitivity: 55
            smoothness: 8
            autoGain: true
            framerate: 20
            idleAfter: 100
            running: true
        }
    }
    Timer {
        interval: 50
        running: media.backdropListening
        repeat: true
        onTriggered: {
            const audio = backdropAudio.item
            media.backdropSignal = BackdropLogic.sample(media.backdropSignal, audio?.levels, Date.now(), audio?.playing === true)
        }
    }

    readonly property bool listening: prefs.equalizer && player.available && player.playing
    Loader {
        id: spectrum
        active: media.listening
        sourceComponent: AudioLevels {
            source: "auto"
            bands: 8
            stereo: false
            monoChannel: "average"
            freqMin: 50
            freqMax: 12000
            framerate: 30
            sensitivity: 55
            smoothness: 65
            autoGain: true
            running: true
        }
    }
    Row {
        id: bars
        visible: prefs.equalizer
        anchors.verticalCenter: parent.verticalCenter
        spacing: 1
        height: 20
        Repeater {
            id: columns
            model: 8
            delegate: Rectangle {
                required property int index
                readonly property real level: spectrum.item?.levels[index] ?? 0
                width: 3
                height: Math.round(3+17*Math.sqrt(Math.min(1,Math.max(0,level))))
                anchors.verticalCenter: parent.verticalCenter
                color: media.theme.colors.accent
                radius: 1.5
                Behavior on height { NumberAnimation { duration: 45 } }
            }
        }
    }
    TrackLine {
        id: marquee
        x: prefs.equalizer ? 36 : 0
        anchors.verticalCenter: parent.verticalCenter
        caption: media.label
        limit: media.widthLimit
    }

    Shared.AnimatedPopup {
        id: sizing
        title: "Настройки музыки"
        anchor: media
        theme: media.theme
        font: media.settings.popupFont
        width: 268
        height: 181
        surfaceItem: widthSurface
        Rectangle {
            id: widthSurface
            anchors.fill: parent
            radius: media.settings.popupRadius
            color: media.settings.popupColor
            border.color: media.settings.popupBorderColor
            ColumnLayout {
                anchors.fill: parent
                anchors.margins: 14
                RowLayout {
                    Label { text: "Ширина текста"; Layout.fillWidth: true }
                    Label { text: media.widthLimit + " пкс"; font.bold: true }
                }
                RowLayout {
                    Layout.fillWidth: true
                    Label { text: "Фон плеера"; Layout.fillWidth: true }
                    ComboBox {
                        Accessible.name: "Фон плеера"
                        Layout.preferredWidth: 112
                        model: media.backdropModes
                        textRole: "label"
                        currentIndex: media.backdropIndex
                        onActivated: index => {
                            if (index >= 0 && media.backdropModes[index]) {
                                prefs.backdropMode = media.backdropModes[index].value
                                prefs.sync()
                            }
                        }
                    }
                }
                Switch { text: "Эквалайзер"; checked: prefs.equalizer; onToggled: { prefs.equalizer=checked; prefs.sync() } }
                Slider {
                    Layout.fillWidth: true
                    Accessible.name: "Ширина текста"
                    from: 80
                    to: 400
                    stepSize: 5
                    snapMode: Slider.SnapAlways
                    value: media.widthLimit
                    onMoved: prefs.labelWidth = Math.round(value)
                    onPressedChanged: if (!pressed) prefs.sync()
                }
            }
        }
    }

    Rectangle {
        anchors.bottom: parent.bottom
        width: player.duration > 0 ? parent.width * Math.min(1, player.position / player.duration) : 0
        height: 2
        radius: 1
        visible: media.settings.showProgress && player.duration > 0
        color: media.settings.accentColor
    }

    component PlayerButton: Item {
        id: button

        property string glyph
        property bool active: false
        property bool primary: false
        property string hint: ""
        ToolTip.visible: hint.length > 0 && area.containsMouse
        ToolTip.delay: 350
        ToolTip.text: hint

        signal clicked

        width: 40
        height: 40
        opacity: area.pressed ? 0.5 : 1
        Accessible.role: Accessible.Button
        Accessible.onPressAction: button.clicked()

        Rectangle {
            anchors.fill: parent
            radius: width / 2
            color: button.primary && button.enabled ? media.settings.popupTextColor : area.containsMouse ? media.settings.popupHoverColor : "transparent"
        }

        Text {
            anchors.centerIn: parent
            text: button.glyph
            font.family: media.settings.popupIconFont.family
            font.weight: media.settings.popupIconFont.weight
            font.variableAxes: media.settings.popupIconFont.variableAxes
            font.pixelSize: button.primary ? media.settings.playIconSize : media.settings.controlIconSize
            color: button.primary && button.enabled ? media.settings.primaryGlyphColor
                : button.active ? media.settings.activeColor : media.settings.popupTextColor
            opacity: button.enabled ? 1 : 0.35
        }

        MouseArea {
            id: area
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: button.clicked()
        }
    }

    BackdropPopup {
        id: popup
        pinned: rating.running
        property real reveal: 0
        title: "Сейчас играет"
        width: media.settings.popupWidth
        height: popupContent.implicitHeight
        anchor: media
        font: media.settings.popupFont
        theme: media.theme
        backdropItem: surface
        enter: NumberAnimation { target: popup; property: "reveal"; to: 1; duration: media.settings.popupOpenDuration; easing.type: Easing.OutCubic }
        exit: NumberAnimation { target: popup; property: "reveal"; to: 0; duration: media.settings.popupCloseDuration; easing.type: Easing.InCubic }
        onVisibleChanged: {
            if (visible) media.checkCoverMotion()
            else reveal = 0
        }

        Rectangle {
            id: surface
            anchors.fill: parent
            radius: media.settings.popupRadius
            color: media.settings.popupColor
            palette.active.accent: media.settings.accentColor
            palette.inactive.accent: media.settings.accentColor
            border.width: 1
            border.color: media.settings.popupBorderColor
            opacity: popup.reveal
            scale: 0.85 + popup.reveal * 0.15
            transformOrigin: media.edge === "bottom" ? Item.Bottom : Item.Top

            WheelHandler {
                onWheel: event => {
                    const delta = event.angleDelta.y || event.angleDelta.x
                    if (delta !== 0)
                        player.switchSession(delta > 0 ? -1 : 1)
                }
            }

            Item {
                id: artwork
                anchors.fill: parent
                anchors.margins: 1
                visible: popup.visible
                readonly property bool hasArtwork: visible && media.settings.artworkBackground && media.settings.artworkDim < 1 && player.thumbnail !== ""
                layer.enabled: visible
                layer.effect: MultiEffect {
                    maskEnabled: true
                    maskSource: artworkMask
                    maskThresholdMin: 0.5
                    maskSpreadAtMin: 1
                }

                CoverPalette {
                    id: coverPalette
                    coverUrl: player.thumbnail
                    samplingActive: popup.visible && !popup.closing && media.settings.artworkBackground
                    allowMotion: media.coverMotion
                    fallbackTint: media.settings.accentColor
                }

                Rectangle {
                    anchors.fill: parent
                    visible: media.settings.artworkBackground
                    gradient: Gradient {
                        GradientStop { position: 0.0; color: Qt.alpha(coverPalette.displayTint, 0.35) }
                        GradientStop { position: 0.40; color: Qt.alpha(coverPalette.displayTint, 0.19) }
                        GradientStop { position: 0.63; color: Qt.alpha(coverPalette.displayTint, 0.04) }
                        GradientStop { position: 0.84; color: Qt.alpha(coverPalette.displayTint, 0) }
                    }
                }

                Image {
                    anchors.fill: parent
                    anchors.margins: -48
                    cache: false
                    visible: artwork.hasArtwork
                    source: artwork.hasArtwork ? player.thumbnail : ""
                    sourceSize: Qt.size(112, 112)
                    asynchronous: true
                    fillMode: Image.PreserveAspectCrop
                    opacity: 1 - media.settings.artworkDim
                    layer.enabled: artwork.hasArtwork
                    layer.effect: MultiEffect {
                        blurEnabled: true
                        blur: 0.9
                        blurMax: 48
                        saturation: -0.74
                        colorization: 0.26
                        colorizationColor: coverPalette.displayTint
                    }
                }

                MusicBackdrop {
                    anchors.fill: parent
                    tint: coverPalette.displayTint
                    secondaryTint: media.settings.popupTextColor
                    mode: media.backdropMode
                    hit: media.backdropSignal.hit
                    level: media.backdropSignal.level
                    live: media.backdropListening && media.backdropSignal.level > 0
                }

                Rectangle {
                    anchors.fill: parent
                    gradient: Gradient {
                        GradientStop { position: 0.0; color: Qt.alpha(media.settings.popupColor, 0.04) }
                        GradientStop { position: 0.51; color: Qt.alpha(media.settings.popupColor, 0.10) }
                        GradientStop { position: 0.77; color: Qt.alpha(media.settings.popupColor, 0.53) }
                        GradientStop { position: 1.0; color: Qt.alpha(media.settings.popupColor, 0.76) }
                    }
                }

                Rectangle {
                    id: artworkMask
                    anchors.fill: parent
                    radius: surface.radius - 1
                    visible: false
                    layer.enabled: artwork.visible
                }
            }

            ColumnLayout {
                id: popupContent
                width: parent.width
                spacing: 0

                Item {
                    Layout.alignment: Qt.AlignHCenter
                    Layout.topMargin: 22
                    Layout.preferredWidth: media.settings.imageSize
                    Layout.preferredHeight: media.settings.imageSize
                    layer.enabled: popup.visible && art.status === Image.Ready
                    layer.effect: MultiEffect {
                        maskEnabled: true
                        maskSource: coverMask
                        maskThresholdMin: 0.5
                        maskSpreadAtMin: 1
                    }

                    Rectangle {
                        anchors.fill: parent
                        visible: art.status !== Image.Ready
                        color: Qt.alpha(media.settings.popupTextColor, 0.06)

                        Text {
                            anchors.centerIn: parent
                            text: media.settings.popupIcons.cover
                            color: media.settings.popupTextColor
                            font.family: media.settings.popupIconFont.family
                            font.weight: media.settings.popupIconFont.weight
                            font.variableAxes: media.settings.popupIconFont.variableAxes
                            font.pixelSize: media.settings.coverIconSize
                            opacity: 0.5
                        }
                    }

                    Image {
                        id: art
                        anchors.fill: parent
                        cache: false
                        source: popup.visible ? player.thumbnail : ""
                        sourceSize: Qt.size(media.settings.imageSize * 2, media.settings.imageSize * 2)
                        fillMode: Image.PreserveAspectCrop
                    }

                    Rectangle {
                        id: coverMask
                        anchors.fill: parent
                        radius: media.settings.imageRadius
                        visible: false
                        layer.enabled: popup.visible && art.status === Image.Ready
                    }

                    Rectangle {
                        anchors.fill: parent
                        radius: media.settings.imageRadius
                        color: "transparent"
                        border.width: 1
                        border.color: Qt.alpha(media.settings.accentColor, 0.20)
                    }

                    MouseArea {
                        anchors.fill: parent
                        enabled: player.available
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            player.openApp()
                            popup.close()
                        }
                    }
                }

                Text {
                    Layout.fillWidth: true
                    Layout.topMargin: 22
                    Layout.leftMargin: 16
                    Layout.rightMargin: 16
                    horizontalAlignment: Text.AlignHCenter
                    text: player.available ? player.title || "Без названия" : "Ничего не играет"
                    textFormat: Text.PlainText
                    elide: Text.ElideRight
                    color: media.settings.popupTextColor
                    font: media.settings.trackTitleFont
                }

                Text {
                    Layout.fillWidth: true
                    Layout.topMargin: 4
                    Layout.leftMargin: 16
                    Layout.rightMargin: 16
                    horizontalAlignment: Text.AlignHCenter
                    text: player.available ? player.artist || "Неизвестный исполнитель" : ""
                    textFormat: Text.PlainText
                    elide: Text.ElideRight
                    color: media.settings.popupSecondaryTextColor
                    font: media.settings.artistFont
                }

                Slider {
                    id: timeline
                    Layout.fillWidth: true
                    Layout.topMargin: 18
                    Layout.leftMargin: 16
                    Layout.rightMargin: 16
                    implicitHeight: 10
                    padding: 0
                    from: 0
                    to: Math.max(player.duration, 1)
                    enabled: player.canSeek && player.duration > 0
                    onPressedChanged: {
                        if (!pressed)
                            player.seek(value)
                    }
                    Accessible.name: "Позиция воспроизведения"
                    background: Rectangle {
                        readonly property bool thick: timeline.hovered || timeline.pressed

                        y: (timeline.height - height) / 2
                        width: timeline.width
                        height: thick ? 6 : 2
                        radius: 3
                        color: Qt.alpha(media.settings.popupTextColor, thick ? 0.2 : 0.1)

                        Rectangle {
                            width: timeline.position * parent.width
                            height: parent.height
                            radius: 3
                            color: media.settings.popupTextColor
                        }
                    }
                    handle: Item {}
                }
                Binding {
                    target: timeline
                    property: "value"
                    value: player.position
                    when: !timeline.pressed
                }

                RowLayout {
                    Layout.fillWidth: true
                    Layout.topMargin: 2
                    Layout.leftMargin: 16
                    Layout.rightMargin: 16

                    Text {
                        text: media.time(player.duration > 0 ? Math.min(timeline.pressed ? timeline.value : player.position, player.duration) : 0)
                        color: media.settings.popupSecondaryTextColor
                        font: media.settings.timeFont
                    }
                    Item {
                        Layout.fillWidth: true
                    }
                    Text {
                        text: media.time(player.duration)
                        color: media.settings.popupSecondaryTextColor
                        font: media.settings.timeFont
                    }
                }

                Row {
                    Layout.alignment: Qt.AlignHCenter
                    Layout.topMargin: 4
                    Layout.bottomMargin: media.yandex ? 8 : 20
                    spacing: 4

                    PlayerButton {
                        glyph: media.settings.popupIcons.shuffle
                        enabled: player.canShuffle
                        active: player.shuffle
                        onClicked: player.toggleShuffle()
                        Accessible.name: player.shuffle ? "Перемешивание включено" : "Перемешать"
                    }
                    PlayerButton {
                        glyph: media.settings.popupIcons.previous
                        enabled: player.canPrevious
                        onClicked: player.previous()
                        Accessible.name: "Предыдущий трек"
                    }
                    PlayerButton {
                        primary: true
                        glyph: player.playing ? media.settings.popupIcons.pause : media.settings.popupIcons.play
                        enabled: player.canPlayPause
                        onClicked: player.playPause()
                        Accessible.name: player.playing ? "Пауза" : "Воспроизвести"
                    }
                    PlayerButton {
                        glyph: media.settings.popupIcons.next
                        enabled: player.canNext
                        onClicked: player.next()
                        Accessible.name: "Следующий трек"
                    }
                    PlayerButton {
                        glyph: player.repeat === "track" ? media.settings.popupIcons.repeatOne : media.settings.popupIcons.repeat
                        enabled: player.canRepeat
                        active: player.repeat !== "none"
                        onClicked: player.cycleRepeat()
                        Accessible.name: player.repeat === "track" ? "Повтор трека" : player.repeat === "all" ? "Повтор очереди" : "Повтор выключен"
                    }
                }
                Row {
                    visible: media.yandex
                    Layout.alignment: Qt.AlignHCenter
                    Layout.bottomMargin: 16
                    spacing: 12
                    enabled: !rating.running
                    PlayerButton {
                        glyph: media.settings.popupIcons.like
                        Accessible.name: "Нравится"
                        hint: media.feedback || "Нравится"
                        onClicked: media.rate("Like")
                    }
                    PlayerButton {
                        glyph: media.settings.popupIcons.dislike
                        Accessible.name: "Не нравится"
                        hint: media.feedback || "Не нравится"
                        onClicked: media.rate("Dislike")
                    }
                }
            }
        }
    }
}
