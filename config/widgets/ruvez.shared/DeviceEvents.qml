pragma Singleton

import QtQuick
import Yasb

QtObject {
    id: events

    signal devicesChanged()
    signal volumesChanged()

    readonly property Process watcher: Process {
        command: [decodeURIComponent(String(Qt.resolvedUrl("WatchDevice.exe")).substring(8))]
        format: "lines"
        interval: 30000
        timeout: 0
        onReceived: change => {
            if (change === "devices")
                events.devicesChanged()
            else if (change === "volumes")
                events.volumesChanged()
        }
        onFailed: reason => console.warn("Device watcher: " + reason)
    }
}
