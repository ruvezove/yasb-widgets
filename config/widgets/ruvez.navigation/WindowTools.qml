pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Yasb
import "../ruvez.shared" as Shared

Shared.AnimatedPopup {
    id: popup
    required property string helper

    title: qsTr("Киллер приложений")
    useBackdrop: true
    backdropItem: null
    centered: true
    initialScale: 1
    font: theme.popup.font
    width: Math.min(620, (launcherContext?.screen?.width ?? 560) - 32)
    height: Math.min(482, (launcherContext?.screen?.height ?? 480) - 32)
    surfaceItem: sheet

    property var rows: []
    property var candidate: null
    property string task: ""
    property string feedback: ""
    property bool confirmReady: false
    property int serial: 0
    property int taskSerial: 0
    readonly property bool busy: task !== ""
    readonly property color focusInk: theme["ruvezFocusRing"] ?? theme.colors.text

    function run(operation, identity) {
        if (!visible || closing || busy || (operation !== "list" && !identity))
            return false
        taskSerial = serial
        task = operation
        worker.command = identity ? [helper, operation, identity] : [helper, operation]
        worker.run()
        return true
    }

    function requestClose(row) {
        if (busy || candidate || !row.canTerminate)
            return
        candidate = {id: row.id, title: row.title, app: row.app}
        confirmReady = false
        guard.restart()
        Qt.callLater(() => { if (popup.candidate) cancel.forceActiveFocus(Qt.TabFocusReason) })
    }

    function cancelClose() {
        if (!candidate || task === "terminate")
            return
        candidate = null
        confirmReady = false
        guard.stop()
        refreshButton.forceActiveFocus(Qt.TabFocusReason)
    }

    function confirmClose() {
        if (!confirmReady || !candidate || busy || !visible || closing || !window.active)
            return
        confirmReady = false
        const id = candidate.id
        candidate = null
        if (run("terminate", id)) refreshButton.forceActiveFocus(Qt.TabFocusReason)
    }

    function fail(code) {
        feedback = ({
            stale: qsTr("Окно уже закрыто или изменилось. Список обновлён."),
            denied: qsTr("Windows не разрешила действие для этого приложения."),
            protected: qsTr("Защищённое приложение нельзя завершить отсюда."),
            foreground: qsTr("Windows не разрешила вывести окно на передний план. Попробуй Alt+Tab."),
            invalid: qsTr("Не удалось проверить выбранное окно.")
        })[code] ?? qsTr("Не удалось выполнить действие.")
    }

    function result(data) {
        const operation = task
        task = ""
        if (!visible || closing || !operation)
            return
        if (taskSerial !== serial) {
            run("list")
            return
        }
        if (!data?.ok) {
            if (operation === "list") rows = []
            fail(data?.error)
            if (operation !== "list" && ["stale", "protected", "denied"].includes(data?.error))
                run("list")
            return
        }
        if (operation === "list") {
            rows = (Array.isArray(data.windows) ? data.windows : []).filter(row =>
                typeof row?.id === "string" && typeof row.title === "string" && typeof row.app === "string")
        } else if (operation === "activate") {
            close()
        } else if (operation === "terminate") {
            feedback = data.pending ? qsTr("Windows приняла команду завершения.") : qsTr("Приложение завершено.")
            run("list")
        }
    }

    onVisibleChanged: {
        if (visible) {
            feedback = ""
            rows = []
            const ticket = ++serial
            Qt.callLater(() => {
                if (popup.visible && !popup.closing && popup.serial === ticket) {
                    refreshButton.forceActiveFocus(Qt.TabFocusReason)
                    popup.run("list")
                }
            })
        } else {
            ++serial
            guard.stop()
            confirmReady = false
            candidate = null
            rows = []
            feedback = ""
        }
    }
    Process {
        id: worker
        active: false
        timeout: 4000
        encoding: "utf-8"
        onFinished: _code => {
            try { popup.result(JSON.parse(String(output))) }
            catch (_) { popup.result({ok:false, error:"failed"}) }
        }
        onFailed: popup.result({ok:false, error:"failed"})
    }
    Timer { id: guard; interval: 420; onTriggered: popup.confirmReady = popup.candidate !== null }
    component IconAction: Button {
        id: action
        required property string label
        required property string glyph
        objectName: label
        Accessible.name: label
        text: label
        Keys.onPressed: key => {
            if (key.key !== Qt.Key_Return && key.key !== Qt.Key_Enter) return
            key.accepted = true
            if (enabled && !key.isAutoRepeat) clicked()
        }
        display: AbstractButton.IconOnly
        implicitWidth: 38
        implicitHeight: 38
        ToolTip.delay: 450
        ToolTip.visible: hovered && enabled
        ToolTip.text: label
        background: Rectangle {
            color: action.down ? popup.theme.colors.controlPressed
                : action.hovered ? popup.theme.colors.controlHover : popup.theme.colors.control
            radius: 8
            border.width: action.activeFocus ? 2 : 1
            border.color: action.activeFocus ? popup.focusInk : popup.theme.colors.controlBorder
        }
        contentItem: Text {
            text: action.glyph
            font.family: popup.theme.bar.iconFont.family
            font.pixelSize: 16
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
            color: !action.enabled ? popup.theme.colors.textSecondary : popup.theme.colors.text
            opacity: action.enabled ? 1 : 0.48
        }
    }

    Rectangle {
        id: sheet
        anchors.fill: parent
        radius: popup.theme.popup.radius
        color: popup.theme.colors.background
        border.color: popup.theme.popup.border

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: 15
            spacing: 9

            RowLayout {
                Layout.fillWidth: true
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 3
                    Label {
                        text: qsTr("Киллер приложений")
                        font.pixelSize: 19
                        font.weight: Font.DemiBold
                        color: popup.theme.colors.text
                    }
                    Label {
                        text: qsTr("Открытые окна Windows")
                        color: popup.theme.colors.textSecondary
                        font.pixelSize: 12
                    }
                }
                IconAction {
                    id: refreshButton
                    label: qsTr("Обновить список")
                    glyph: "\ue72c"
                    enabled: !popup.busy && !popup.candidate
                    onClicked: { popup.feedback = ""; popup.run("list") }
                }
                IconAction {
                    label: qsTr("Закрыть")
                    glyph: "\ue711"
                    onClicked: popup.close()
                }
            }

            Label {
                id: status
                Layout.fillWidth: true
                visible: !!text
                text: popup.feedback || (popup.task === "list" ? qsTr("Обновляю список…") : "")
                color: popup.theme.colors.textSecondary
                wrapMode: Text.Wrap
                font.pixelSize: 12
            }

            Item {
                Layout.fillWidth: true
                Layout.fillHeight: true

                ListView {
                    id: list
                    objectName: "killer-window-list"
                    anchors.fill: parent
                    model: popup.rows
                    visible: popup.candidate === null
                    clip: true
                    spacing: 5
                    ScrollBar.vertical: ScrollBar {}
                    delegate: Rectangle {
                        id: row
                        required property var modelData
                        width: list.width - 10
                        height: 52
                        radius: 9
                        color: popup.theme.colors.control
                        border.color: popup.theme.colors.controlBorder
                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 10
                            anchors.rightMargin: 6
                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 1
                                Label {
                                    Layout.fillWidth: true
                                    text: row.modelData.title
                                    textFormat: Text.PlainText
                                    elide: Text.ElideRight
                                    font.pixelSize: 14
                                    color: popup.theme.colors.text
                                }
                                Label {
                                    Layout.fillWidth: true
                                    text: row.modelData.app + (row.modelData.hung
                                        ? "  ·  " + qsTr("Не отвечает") : "")
                                    textFormat: Text.PlainText
                                    elide: Text.ElideRight
                                    font.pixelSize: 12
                                    color: popup.theme.colors.textSecondary
                                }
                            }
                            IconAction {
                                label: qsTr("Перейти к окну")
                                glyph: "\ue8a7"
                                enabled: !popup.busy
                                onClicked: { popup.feedback = ""; popup.run("activate", row.modelData.id) }
                            }
                            IconAction {
                                label: qsTr("Завершить приложение")
                                glyph: "\ue74d"
                                enabled: !popup.busy && row.modelData.canTerminate
                                onClicked: popup.requestClose(row.modelData)
                            }
                        }
                    }
                }

                Label {
                    anchors.centerIn: parent
                    width: parent.width - 20
                    horizontalAlignment: Text.AlignHCenter
                    wrapMode: Text.Wrap
                    visible: !popup.candidate && !popup.rows.length && popup.task !== "list"
                    text: qsTr("Подходящих окон пока нет.")
                    color: popup.theme.colors.textSecondary
                }

                ColumnLayout {
                    anchors.centerIn: parent
                    width: parent.width - 28
                    spacing: 12
                    visible: popup.candidate !== null
                    Label {
                        Layout.fillWidth: true
                        text: qsTr("Завершить приложение?")
                        color: popup.theme.colors.text
                        font.pixelSize: 17
                        font.weight: Font.DemiBold
                    }
                    Label {
                        Layout.fillWidth: true
                        text: popup.candidate?.title ?? ""
                        textFormat: Text.PlainText
                        elide: Text.ElideRight
                        color: popup.theme.colors.text
                    }
                    Label {
                        Layout.fillWidth: true
                        text: qsTr("Другие окна этого процесса тоже могут закрыться. Несохранённые данные будут потеряны.")
                        color: popup.theme.colors.textSecondary
                        wrapMode: Text.Wrap
                    }
                    RowLayout {
                        Layout.fillWidth: true
                        Item { Layout.fillWidth: true }
                        Button {
                            id: cancel
                            objectName: "killer-cancel"
                            text: qsTr("Отмена")
                            Keys.onPressed: key => {
                                if (key.key !== Qt.Key_Return && key.key !== Qt.Key_Enter) return
                                key.accepted = true
                                if (!key.isAutoRepeat) popup.cancelClose()
                            }
                            onClicked: popup.cancelClose()
                        }
                        Button {
                            objectName: "killer-confirm"
                            text: qsTr("Завершить")
                            enabled: popup.confirmReady && !popup.busy
                            Keys.onPressed: key => {
                                if (key.key !== Qt.Key_Return && key.key !== Qt.Key_Enter) return
                                key.accepted = true
                                if (!key.isAutoRepeat) popup.confirmClose()
                            }
                            onClicked: popup.confirmClose()
                        }
                    }
                }
            }
        }
    }
}
