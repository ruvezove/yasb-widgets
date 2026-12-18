pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import QtCore as Core
import Yasb

Item {
    id: policy
    visible: false

    readonly property bool optedIn: prefs.phoneOptIn
    readonly property bool localAllowed: prefs.localAllowed
    readonly property bool effective: prefs.localAllowed && (!prefs.phoneOptIn || prefs.remoteAllowed)
    readonly property string state: !optedIn ? "off" : connected ? "connected" : fault
    property bool connected: false
    property string fault: "waiting"
    property string instance: ""
    property int generation: 0
    property string pendingAck: ""
    property int epoch: 0
    property int taskEpoch: 0
    property bool busy: false
    readonly property string helper: decodeURIComponent(String(Qt.resolvedUrl("PhonePowerRegistry.exe")).substring(8))

    Core.Settings {
        id: prefs
        location: Qt.url("file:///" + Environment.value("LOCALAPPDATA").replace(/\\/g,"/") + "/YASB/PhonePowerPolicy.ini")
        category: "PowerCarouselPermission"
        property bool phoneOptIn: false
        property bool localAllowed: true
        property bool remoteAllowed: true
    }

    function resetChannel() {
        ++epoch
        instance = ""
        generation = 0
        pendingAck = ""
        connected = false
        fault = "waiting"
        if (optedIn) Qt.callLater(exchange)
    }

    function setOptIn(enabled) {
        if (typeof enabled !== "boolean" || prefs.phoneOptIn === enabled) return
        prefs.phoneOptIn = enabled
        prefs.remoteAllowed = true
        prefs.sync()
        resetChannel()
    }

    function setLocalAllowed(enabled) {
        if (typeof enabled !== "boolean") return
        prefs.localAllowed = enabled
        prefs.sync()
    }

    function resetPermission() {
        prefs.remoteAllowed = true
        prefs.sync()
        resetChannel()
    }

    function exchange() {
        if (!optedIn || busy || runner.running) return
        taskEpoch = epoch
        busy = true
        runner.command = [helper,"exchange",instance || "-",effective ? "1" : "0",
            String(generation),pendingAck || "-"]
        runner.run()
    }

    function handle(data) {
        busy = false
        if (!optedIn) return
        if (taskEpoch !== epoch) {
            Qt.callLater(exchange)
            return
        }
        if (data?.ok !== true || typeof data.instance !== "string"
                || !/^[a-f0-9]{32}$/.test(data.instance) || (instance && data.instance !== instance)) {
            connected = false
            fault = data?.reason === "acl" ? "acl" : "waiting"
            return
        }
        instance = data.instance
        connected = true
        if (data.acknowledged === pendingAck) pendingAck = ""
        const r = data.request
        if (!r || r.instance !== instance || !/^[a-f0-9]{32}$/.test(r.id) ||
                !Number.isInteger(r.generation) || r.generation <= generation ||
                r.generation > 2147483647 || typeof r.powerCarouselEnabled !== "boolean")
            return
        generation = r.generation
        prefs.remoteAllowed = r.powerCarouselEnabled
        prefs.sync()
        pendingAck = r.id
        Qt.callLater(exchange)
    }

    Process {
        id: runner
        active: false
        timeout: 1800
        encoding: "utf-8"
        onFinished: _code => {
            try { policy.handle(JSON.parse(String(output))) }
            catch (_) { policy.handle(null) }
        }
        onFailed: policy.handle(null)
    }

    Timer {
        running: policy.optedIn
        repeat: true
        triggeredOnStart: true
        interval: policy.connected ? 570 : 1550
        onTriggered: policy.exchange()
    }
}
