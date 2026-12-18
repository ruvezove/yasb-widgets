pragma Singleton

import QtQuick
import Yasb
import "../ruvez.shared" as Shared
import "drives-logic.js" as Logic

QtObject {
    id: drives

    property string lhmUrl: "http://localhost:8085/data.json"
    property int updateInterval: 60000
    property int popupInterval: 5000
    onLhmUrlChanged: {
        cancelLhm()
        lhmFailures = 0
        if (visibleWidgets > 0)
            fetchLhm()
    }
    property int visibleWidgets: 0
    onVisibleWidgetsChanged: {
        if (visibleWidgets > 0)
            return
        mountRefresh.stop()
        mountRetry.stop()
        cancelLhm()
        if (windowsReader.running)
            windowsReader.kill()
    }
    property int openPopups: 0
    readonly property int interval: openPopups > 0 ? popupInterval : updateInterval

    property var lhmDrives: []
    property bool lhmReached: false
    property var windowsData: null
    property string windowsText: ""
    property string lhmText: "[]"
    property int lhmFailures: 0
    property var lhmRequest: null

    readonly property string scriptPath: decodeURIComponent(String(Qt.resolvedUrl("drives.ps1"))
        .replace(/^file:\/\/\//, "")).replace(/\//g, "\\")
    readonly property string powershell: (Environment.value("SystemRoot") || "C:\\Windows")
        + "\\System32\\WindowsPowerShell\\v1.0\\powershell.exe"

    readonly property Connections volumes: Connections {
        target: Shared.DeviceEvents
        enabled: drives.visibleWidgets > 0
        function onVolumesChanged() {
            drives.mountRefresh.restart()
            drives.mountRetry.restart()
        }
    }
    readonly property Timer mountRefresh: Timer {
        interval: 400
        onTriggered: {
            if (drives.windowsReader.running) restart()
            else drives.windowsReader.run()
        }
    }
    readonly property Timer mountRetry: Timer {
        interval: 3500
        onTriggered: drives.mountRefresh.restart()
    }

    readonly property Process windowsReader: Process {
        command: [drives.powershell, "-NoProfile", "-NonInteractive", "-ExecutionPolicy", "Bypass", "-File",
            drives.scriptPath]
        timeout: 30000
        interval: drives.interval
        active: drives.visibleWidgets > 0
        onFinished: drives.takeWindows(String(output))
    }

    readonly property Timer lhmPoll: Timer {
        interval: drives.interval
        running: drives.visibleWidgets > 0
        repeat: true
        triggeredOnStart: true
        onTriggered: drives.fetchLhm()
    }

    readonly property Timer lhmTimeout: Timer {
        interval: 4000
        onTriggered: drives.abortLhm()
    }

    function setLhm(found: var, reached: bool) {
        const text = JSON.stringify(found)
        if (text !== lhmText) {
            lhmText = text
            lhmDrives = found
        }
        lhmReached = reached
    }

    function lhmFailed() {
        lhmFailures += 1
        if (lhmFailures >= 2)
            setLhm([], false)
    }

    function fetchLhm() {
        if (lhmUrl === "") {
            lhmFailures = 0
            setLhm([], false)
            return
        }
        if (lhmRequest !== null)
            return
        const request = new XMLHttpRequest()
        lhmRequest = request
        lhmTimeout.restart()
        request.onreadystatechange = () => {
            if (request.readyState !== XMLHttpRequest.DONE || drives.lhmRequest !== request)
                return
            drives.lhmRequest = null
            request.onreadystatechange = null
            drives.lhmTimeout.stop()
            let found = null
            try {
                if (request.status === 200)
                    found = Logic.parseLhm(JSON.parse(request.responseText))
            } catch (error) {
                found = null
            }
            if (found === null) {
                drives.lhmFailed()
            } else {
                drives.lhmFailures = 0
                drives.setLhm(found, true)
            }
        }
        try {
            request.open("GET", lhmUrl)
            request.send()
        } catch (error) {
            abortLhm()
        }
    }

    function cancelLhm() {
        lhmTimeout.stop()
        const request = lhmRequest
        lhmRequest = null
        if (request !== null) {
            request.onreadystatechange = null
            request.abort()
        }
    }

    function abortLhm() {
        cancelLhm()
        lhmFailed()
    }

    function takeWindows(text: string) {
        if (text === windowsText)
            return
        try {
            windowsData = JSON.parse(text)
            windowsText = text
        } catch (error) {
            console.warn("Drives: unreadable output from drives.ps1")
        }
    }

    function refresh() {
        windowsReader.run()
        fetchLhm()
    }
}
