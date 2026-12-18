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

Item {
    id: root
    required property BarBase bar
    readonly property Theme theme: bar.theme
    implicitWidth: 26
    implicitHeight: 22
    Text {
        anchors.centerIn: parent
        text: "\ue77c"
        font: root.theme.bar.iconFont
        color: hover.containsMouse ? root.theme.colors.accent : root.theme.colors.text
    }
    MouseArea {
        id: hover
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        ToolTip.visible: containsMouse && !panel.visible
        ToolTip.text: "Заметки"
        onClicked: root.togglePopup()
    }
    function togglePopup() {
        Shared.PopupCoordinator.toggle("notes.main", panel, popupOptions())
    }
    function openGroupedPopup(context) {
        Shared.PopupCoordinator.request("notes.main", panel, popupOptions(context))
    }
    function popupOptions(context) {
        return {
            open: target => {
                if (!target.prepareLauncher(context)) target.place(root, root.bar.edge, root.theme.popup.gap, "center")
                target.open()
                if (target.visible) root.refresh()
            },
            canDismiss: target => !target.pinned
        }
    }
    Component.onDestruction: { root.flush(); panel.hide() }
    property var notes: []
    property int index: -1
    property bool confirming: false
    property string message: ""
    property bool loadingEditor: false
    property bool storageValid: true
    property string storageError: ""
    property bool dirty: false
    Timer { id: deferredSave; interval: 280; onTriggered: root.flush() }
    readonly property bool useSidebar: surface.width >= 355
    Core.Settings {
        id: store
        location: Qt.url("file:///"+Environment.value("LOCALAPPDATA").replace(/\\/g,"/")+"/YASB/Notes.ini")
        property string saved: "[]"
    }
    function refresh(){
        flush()
        try {
            const saved = JSON.parse(store.saved)
            if (!Array.isArray(saved) || saved.some(note => typeof note !== "string"))
                throw new Error("Invalid notes list")
            storageValid = true
            storageError = ""
            notes = saved
        } catch (_) {
            storageValid = false
            storageError = "Не удалось прочитать заметки. Исходный файл сохранён без изменений."
        }
        select(Math.min(Math.max(0,index),notes.length-1))
    }
    function previewTitle(value: var): string {
        return String(value ?? "").split("\n", 1)[0].trim().slice(0, 70) || "Без названия"
    }
    function select(i: int){
        index=i
        loadingEditor = true
        editor.text = notes[i] || ""
        editor.cursorPosition = 0
        loadingEditor = false
        viewport.contentY = viewport.originY
        if (index >= 0) entries.positionViewAtIndex(index, ListView.Contain)
        confirming=false
        message=""
    }
    function save(){
        if (!storageValid)
            return
        dirty = true
        deferredSave.restart()
    }
    function flush(){
        if (!dirty || !storageValid)
            return
        deferredSave.stop()
        store.saved = JSON.stringify(notes)
        store.sync()
        dirty = false
    }
    function add(text: string){
        if (!storageValid) return
        notes=[text].concat(notes)
        select(0)
        save()
        flush()
        editor.forceActiveFocus()
    }
    function remove(){
        if (!storageValid) return
        notes=notes.filter((_,i)=>i!==index)
        select(notes.length?0:-1)
        save()
        flush()
    }
    component ActionIcon: ToolButton {
        id: action
        required property string hint
        font: root.theme.bar.iconFont
        Accessible.name: hint
        ToolTip.visible: hovered
        ToolTip.text: hint
        ToolTip.delay: 300
        Layout.preferredWidth: 29
        Layout.preferredHeight: 29
        padding: 4
        contentItem: Text {
            text: action.text
            font: action.font
            color: action.enabled ? root.theme.colors.text : Qt.alpha(root.theme.colors.textSecondary, 0.44)
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
        }
        background: Rectangle {
            radius: 5
            color: action.down || action.hovered ? Qt.alpha(root.theme.colors.accent, action.down ? 0.22 : 0.12) : "transparent"
            border.color: action.visualFocus ? Qt.alpha(root.theme.colors.accent, 0.70) : "transparent"
        }
    }
    Dialogs.FileDialog {
        id: file
        nameFilters: ["Текстовые файлы (*.txt)"]
        defaultSuffix: "txt"
        onAccepted: {
            const path=decodeURIComponent(String(selectedFile).substring(8))
            if (fileMode===Dialogs.FileDialog.OpenFile) {
                const value=FileStore.read(path)
                if (value) root.add(value)
                else root.message="Файл пуст или не читается."
            } else root.message=FileStore.write(path,editor.text)?"Сохранено":"Не удалось сохранить файл."
        }
    }
    Shared.AnimatedPopup {
        id: panel
        objectName: "notesPopup"
        anchor: root
        theme: root.theme
        font: root.theme.popup.font
        pinned: file.visible
        title: "Заметки"
        width: Math.max(260, Math.min(450, root.Screen.desktopAvailableWidth - 24))
        height: Math.max(170, Math.min(402, root.Screen.desktopAvailableHeight - 72))
        surfaceItem: surface
        onVisibleChanged: if (!visible) {
            root.flush()
            root.index = -1
            root.notes = []
            root.confirming = false
            root.message = ""
            root.select(-1)
        }
        Rectangle {
            id: surface
            anchors.fill: parent
            color: root.theme.popup.background
            radius: root.theme.popup.radius
            border.color: root.theme.popup.border
            ColumnLayout {
                anchors.fill: parent
                anchors.margins: 10
                spacing: 7

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 2
                    Label {
                        text: "Заметки"
                        Layout.fillWidth: true
                        font.bold: true
                        font.pixelSize: surface.width < 300 ? 13 : 16
                        color: root.theme.colors.text
                        elide: Text.ElideRight
                    }
                    ActionIcon { text: "\ue710"; hint: "Новая заметка"; enabled: root.storageValid; onClicked: root.add("") }
                    ActionIcon { text: "\ue8e5"; hint: "Импортировать TXT"; enabled: root.storageValid; onClicked: { file.fileMode = Dialogs.FileDialog.OpenFile; file.open() } }
                    ActionIcon { text: "\ue74e"; hint: "Экспортировать TXT"; enabled: root.index >= 0; onClicked: { file.fileMode = Dialogs.FileDialog.SaveFile; file.open() } }
                    ActionIcon { text: "\ue72d"; hint: "Отправить по почте"; enabled: !!editor.text; onClicked: Qt.openUrlExternally("mailto:?body=" + encodeURIComponent(editor.text)) }
                    ActionIcon { text: "\ue8c8"; hint: "Копировать"; enabled: !!editor.text; onClicked: { editor.selectAll(); editor.copy(); editor.deselect() } }
                    ActionIcon { text: "\ue74d"; hint: "Удалить"; enabled: root.storageValid && root.index >= 0; onClicked: root.confirming = true }
                }
                RowLayout {
                    visible: root.confirming
                    Layout.fillWidth: true
                    Label { text: "Удалить заметку?"; Layout.fillWidth: true }
                    Button { text: "Отмена"; onClicked: root.confirming = false }
                    Button { text: "Удалить"; onClicked: root.remove() }
                }
                ComboBox {
                    id: chooser
                    objectName: "notesChooser"
                    implicitHeight: 30
                    leftPadding: 8
                    rightPadding: 26
                    contentItem: Text {
                        text: chooser.displayText
                        font: chooser.font
                        color: root.theme.colors.text
                        textFormat: Text.PlainText
                        elide: Text.ElideRight
                        verticalAlignment: Text.AlignVCenter
                    }
                    indicator: Item {
                        width: 12
                        height: 8
                        anchors.right: parent.right
                        anchors.rightMargin: 8
                        anchors.verticalCenter: parent.verticalCenter
                        Rectangle {
                            x: 1; y: 4
                            width: 6; height: 1
                            rotation: 45
                            color: root.theme.colors.textSecondary
                        }
                        Rectangle {
                            x: 5; y: 4
                            width: 6; height: 1
                            rotation: -45
                            color: root.theme.colors.textSecondary
                        }
                    }
                    background: Rectangle {
                        radius: 6
                        color: root.theme.popup.background
                        border.color: chooser.visualFocus ? root.theme.colors.accent : root.theme.popup.border
                    }
                    popup.objectName: "notesChoicePopup"
                    popup.background: Rectangle {
                        radius: 6
                        color: root.theme.popup.background
                        border.color: root.theme.popup.border
                    }
                    delegate: ItemDelegate {
                        id: choice
                        required property string modelData
                        required property int index
                        width: chooser.width
                        height: 29
                        highlighted: chooser.highlightedIndex === index
                        contentItem: Text {
                            text: choice.modelData
                            color: root.theme.colors.text
                            textFormat: Text.PlainText
                            elide: Text.ElideRight
                            verticalAlignment: Text.AlignVCenter
                        }
                        background: Rectangle {
                            radius: 4
                            color: choice.highlighted ? Qt.alpha(root.theme.colors.accent, 0.18) : "transparent"
                        }
                    }
                    Layout.fillWidth: true
                    visible: !root.useSidebar && root.notes.length > 0
                    Accessible.name: "Выбрать заметку"
                    model: root.notes.map(note => root.previewTitle(note))
                    currentIndex: root.index
                    onActivated: i => root.select(i)
                }
                RowLayout {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    spacing: 8
                    Rectangle {
                        id: sidebar
                        visible: root.useSidebar
                        Layout.preferredWidth: Math.round(Math.min(140, surface.width * 0.31))
                        Layout.fillHeight: true
                        radius: 8
                        color: root.theme.popup.background
                        border.color: root.theme.popup.border
                        ColumnLayout {
                            anchors.fill: parent
                            anchors.margins: 6
                            spacing: 4
                            Label {
                                text: "Мои заметки"
                                Layout.fillWidth: true
                                Layout.leftMargin: 4
                                font.bold: true
                                color: root.theme.colors.textSecondary
                            }
                            ListView {
                                id: entries
                                objectName: "notesSidebar"
                                Layout.fillWidth: true
                                Layout.fillHeight: true
                                model: root.notes.length
                                currentIndex: root.index
                                keyNavigationEnabled: false
                                clip: true
                                reuseItems: true
                                boundsBehavior: Flickable.StopAtBounds
                                Accessible.name: "Список заметок"
                                Keys.onUpPressed: if (root.index > 0) root.select(root.index - 1)
                                Keys.onDownPressed: if (root.index + 1 < root.notes.length) root.select(root.index + 1)
                                ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }
                                delegate: ItemDelegate {
                                    id: entry
                                    required property int index
                                    readonly property string noteTitle: root.previewTitle(root.notes[index])
                                    width: ListView.view ? ListView.view.width - 4 : 0
                                    height: 28
                                    hoverEnabled: true
                                    Accessible.name: noteTitle
                                    onClicked: root.select(index)
                                    contentItem: Text {
                                        text: entry.noteTitle
                                        color: root.theme.colors.text
                                        textFormat: Text.PlainText
                                        elide: Text.ElideRight
                                        verticalAlignment: Text.AlignVCenter
                                    }
                                    background: Rectangle {
                                        radius: 5
                                        color: entry.index === root.index || entry.hovered
                                            ? Qt.alpha(root.theme.colors.accent, entry.index === root.index ? 0.16 : 0.08)
                                            : "transparent"
                                    }
                                }
                            }
                            Label {
                                visible: root.notes.length === 0
                                text: "Список пуст"
                                color: root.theme.colors.textSecondary
                                Layout.fillWidth: true
                                Layout.leftMargin: 4
                            }
                        }
                    }
                    Rectangle {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        radius: 8
                        color: root.theme.popup.background
                        border.color: editor.activeFocus ? Qt.alpha(root.theme.colors.accent, 0.65) : root.theme.popup.border
                        Flickable {
                            id: viewport
                            objectName: "notesViewport"
                            anchors.fill: parent
                            anchors.margins: 1
                            clip: true
                            boundsBehavior: Flickable.StopAtBounds
                            ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }
                            TextArea.flickable: TextArea {
                                id: editor
                                objectName: "notesEditor"
                                readonly property int inset: 8
                                leftPadding: inset
                                topPadding: inset
                                rightPadding: inset
                                bottomPadding: inset
                                horizontalAlignment: TextEdit.AlignLeft
                                verticalAlignment: TextEdit.AlignTop
                                textFormat: TextEdit.PlainText
                                wrapMode: TextEdit.Wrap
                                selectByMouse: true
                                readOnly: !root.storageValid
                                color: root.theme.colors.text
                                background: null
                                Accessible.name: "Текст заметки"
                                Text {
                                    objectName: "notesPlaceholder"
                                    x: editor.leftPadding
                                    y: editor.topPadding
                                    width: Math.max(0, editor.width - editor.leftPadding - editor.rightPadding)
                                    visible: editor.length === 0 && !editor.inputMethodComposing
                                    text: "Напишите заметку…"
                                    textFormat: Text.PlainText
                                    horizontalAlignment: Text.AlignLeft
                                    verticalAlignment: Text.AlignTop
                                    wrapMode: Text.Wrap
                                    font: editor.font
                                    color: root.theme.colors.textSecondary
                                }
                                onTextChanged: {
                                    if (root.loadingEditor || !root.storageValid) return
                                    if (root.index < 0 && text) {
                                        root.notes = [""]
                                        root.index = 0
                                    }
                                    if (root.index >= 0 && root.notes[root.index] !== text) {
                                        const next = root.notes.slice()
                                        next[root.index] = text
                                        root.notes = next
                                        root.save()
                                    }
                                }
                            }
                        }
                    }
                }
                Label {
                    visible: !!text
                    text: root.storageError || root.message
                    Layout.fillWidth: true
                    wrapMode: Text.Wrap
                    color: root.theme.colors.textSecondary
                }
            }
        }
    }
}
