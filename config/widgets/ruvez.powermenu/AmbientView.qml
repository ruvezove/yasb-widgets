pragma ComponentBehavior: Bound

import QtQuick
import Yasb

Rectangle {
    id: ambient

    property date time: new Date()
    property string weather: ""
    property string batterySummary: ""
    property int transitionDuration: 180
    property bool exiting: false
    property real initialShade: 0.60
    readonly property real startShade: Math.max(0, Math.min(1, initialShade))
    property real entryProgress: 1
    readonly property real fontScale: Math.min(108, width / 6.5) / 108
    readonly property real drift: Math.sin((time.getHours() * 3600 + time.getMinutes() * 60
        + time.getSeconds()) * Math.PI / 150) * 14

    color: "transparent"

    Component.onCompleted: {
        if (transitionDuration > 0 && !exiting) {
            entryProgress = 0
            enterAod.start()
        }
    }
    onTransitionDurationChanged: {
        if (transitionDuration <= 0) {
            enterAod.stop()
            entryProgress = 1
        }
    }
    onExitingChanged: if (exiting) enterAod.stop()

    NumberAnimation {
        id: enterAod
        target: ambient
        property: "entryProgress"
        to: 1
        duration: ambient.transitionDuration
        easing.type: Easing.OutCubic
    }

    // Keep the first frame dim while the opaque black surface settles.
    Rectangle {
        anchors.fill: parent
        color: "black"
        opacity: ambient.startShade + (1 - ambient.startShade) * ambient.entryProgress
    }

    Timer {
        interval: 1000
        running: true
        repeat: true
        onTriggered: ambient.time = new Date()
    }

    Process {
        command: [decodeURIComponent(String(Qt.resolvedUrl("Ambient.exe")).substring(8)), "session"]
        format: "jsonLines"
        interval: 30000
        timeout: 0
        onReceived: data => {
            ambient.weather = data.weather
            ambient.batterySummary = data.batterySummary
        }
        onFailed: reason => console.warn("AOD: " + reason)
    }

    component Reading: Text {
        required property real offset
        anchors.horizontalCenter: parent.horizontalCenter
        y: (parent.height - height) / 2 + ambient.drift + offset * ambient.fontScale
        opacity: 0.22 + 0.78 * ambient.entryProgress
        transform: Translate { y: 6 * (1 - ambient.entryProgress) }
        font.family: "Segoe UI"
        font.pixelSize: Math.max(1, Math.round(Math.min(23, ambient.height / 48)))
        textFormat: Text.PlainText
        Accessible.role: Accessible.StaticText
        Accessible.name: text
    }

    Reading {
        offset: -28
        text: Qt.formatTime(ambient.time, "HH:mm:ss")
        color: "white"
        font.family: "Segoe UI Light"
        font.pixelSize: Math.max(1, Math.round(108 * ambient.fontScale))
    }

    Reading {
        offset: 65
        text: ambient.weather
        color: "lightsteelblue"
    }

    Reading {
        offset: 108
        text: ambient.batterySummary
        color: "silver"
    }
}
