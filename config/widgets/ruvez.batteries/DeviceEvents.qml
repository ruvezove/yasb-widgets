import QtQuick
import Yasb

QtObject {
    id: events
    property bool volumesOnly: false
    property bool enabled: true
    signal changed()
    readonly property Process watcher: Process {
        active: false
        timeout: 320000
        command: [decodeURIComponent(String(Qt.resolvedUrl("WatchDevice.exe")).substring(8)),
            events.volumesOnly ? "volumes" : "devices"]
        onFinished: code => {
            if (!events.enabled) return
            events.retry.interval = code === 0 ? 80 : 30000
            events.retry.restart()
            if (code === 0 && /^[23]$/.test(String(output).trim())) events.changed()
        }
        onFailed: {
            events.retry.interval = 30000
            events.retry.restart()
        }
    }
    readonly property Timer retry: Timer {
        interval: 100
        running: events.enabled
        onTriggered: if (events.enabled && !events.watcher.running) events.watcher.run()
    }
}
