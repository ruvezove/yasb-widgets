pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import Yasb.Bar
import Yasb.Themes
import "../ruvez.shared" as Shared

Item {
    id: root
    required property BarBase bar
    readonly property Theme theme: bar.theme
    readonly property var allowed: [
        { id: "ruvez.shortcuts", file: "Shortcuts.qml", name: "Приложения", glyph: "\ue71d" },
        { id: "ruvez.drives", file: "Drives.qml", name: "Диски", glyph: "\ue7f1" },
        { id: "ruvez.msu2", file: "Msu2.qml", name: "Мини-экран", glyph: "\ue7f4" },
        { id: "ruvez.usb", file: "Usb.qml", name: "USB-устройства", glyph: "\ue88e" },
        { id: "ruvez.notes", file: "Notes.qml", name: "Заметки", glyph: "\ue77c" },
        { id: "ruvez.clipboard", file: "Clipboard.qml", name: "Буфер обмена", glyph: "\uf0e3" },
        { id: "ruvez.powermenu", file: "Powermenu.qml", serviceOnly: true }
    ]
    readonly property var entries: bar.context.widgets.utilities ?? []
    // This custom host serves the named slot without instantiating a second WidgetSlot.
    Component.onCompleted: {
        if (root.bar.slotNames !== undefined) {
            const names=Array.from(root.bar.slotNames)
            if (!names.includes("utilities")) root.bar.slotNames=names.concat(["utilities"])
        }
    }

    property int loaderVersion: 0

    readonly property var launchEntries: {
        loaderVersion
        return allowed.map((entry, i) => {
            if (entry.serviceOnly) return null
            const child = loaders.itemAt(i)?.item
            return { id: entry.id, label: entry.name, glyph: entry.glyph,
                enabled: !!child && (entry.id !== "ruvez.msu2" || child.devicePresent === true) }
        }).filter(entry => entry !== null)
    }
    implicitWidth: 0
    implicitHeight: 0
    Accessible.ignored: true
    Binding { target: Shared.PopupCoordinator; property: "launcherEntries"; value: root.launchEntries }
    Binding { target: Shared.PopupCoordinator; property: "launcherBar"; value: root.bar }

    function canonical(source) {
        try { return decodeURI(String(source)).toLowerCase() }
        catch (error) { return "" }
    }
    function allowedUrl(spec) {
        const expected = Qt.resolvedUrl("../" + spec.id + "/" + spec.file)
        const key = canonical(expected)
        return key && entries.some(row => row.name === spec.id && canonical(row.url) === key) ? expected : ""
    }
    function findLoaded(id) {
        for (let i = 0; i < allowed.length; i++) {
            if (allowed[i].id === id) return loaders.itemAt(i)?.item ?? null
        }
        return null
    }
    Connections {
        target: Shared.PopupCoordinator
        function onLauncherRequested(route, sourceBar, context) {
            if (sourceBar !== root.bar) return
            const child = root.findLoaded(route)
            if (!child || (route === "ruvez.msu2" && !child.devicePresent)) return
            if (typeof child.openGroupedPopup === "function") child.openGroupedPopup(context)
        }
    }

    Item {
        id: host
        anchors.fill: parent
        opacity: 0
        enabled: false
        Accessible.ignored: true

        Repeater {
            id: loaders
            model: root.allowed
            onItemAdded: root.loaderVersion++
            onItemRemoved: root.loaderVersion++
            delegate: Loader {
                id: original
                required property var modelData
                readonly property url widgetUrl: root.allowedUrl(modelData)
                property bool initialized: false
                width: host.width
                height: host.height
                visible: !modelData.serviceOnly
                activeFocusOnTab: false
                Accessible.ignored: true

                function loadAllowed() {
                    if (String(widgetUrl) !== "") {
                        if (String(source) !== String(widgetUrl))
                            setSource(widgetUrl, { bar: root.bar })
                    } else {
                        source = ""
                    }
                }
                Component.onCompleted: {
                    initialized = true
                    loadAllowed()
                }
                onWidgetUrlChanged: if (initialized) loadAllowed()
                onStatusChanged: {
                    root.loaderVersion++
                    if (status === Loader.Error)
                        console.warn("Widget Menu: failed to load " + modelData.id)
                }
            }
        }
    }
}
