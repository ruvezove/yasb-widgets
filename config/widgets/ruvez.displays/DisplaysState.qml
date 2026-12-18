pragma Singleton

import QtQuick
import Yasb
import Yasb.Common
import "displays-logic.js" as Logic

QtObject {
    id: displays

    property var state: null
    property string stateText: ""
    property string error: ""
    readonly property bool busy: runner.running
    property var job: ({ args: [], fail: "" })
    property var queue: []
    readonly property bool switchRunning: runner.running && job.args.length > 0 && job.args[0] !== "list"
    readonly property bool canChange: pending === null && !switchRunning
        && !queue.some(queued => queued.args[0] !== "list")
    readonly property var pending: state !== null && state.pending !== undefined ? state.pending : null
    property double answered: 0
    property double shownDeadline: 0
    property int openPopups: 0
    property double now: Date.now()
    readonly property var countdown: Logic.pendingState(pending, now)
    property var openSections: ({})

    readonly property string powershell: (Environment.value("SystemRoot") || "C:\\Windows")
        + "\\System32\\WindowsPowerShell\\v1.0\\powershell.exe"
    readonly property string script: decodeURIComponent(String(Qt.resolvedUrl("displays.ps1"))
        .replace(/^file:\/\/\//, "")).replace(/\//g, "\\")
    readonly property DataFolder dataFolder: DataFolder {}
    readonly property string pendingFile: dataFolder.file("pending.json")
    readonly property string orderFile: dataFolder.file("order.json")
    property var order: []
    readonly property string aliasesFile: dataFolder.file("aliases.json")
    property var aliases: ({})

    function rename(id: string, name: string) {
        const next = Logic.setAlias(aliases, id, name)
        if (JSON.stringify(next) === JSON.stringify(aliases))
            return
        aliases = next
        FileStore.write(aliasesFile, JSON.stringify(next, null, 2) + "\n")
    }

    function makeJob(args: var, fail: string): var {
        return { args: args, fail: fail }
    }

    function start(started: var) {
        job = started
        runner.command = [powershell, "-NoProfile", "-NonInteractive", "-ExecutionPolicy", "Bypass", "-File", script]
            .concat(pendingFile !== "" ? ["-PendingFile", pendingFile] : [], started.args)
        runner.run()
    }

    function run(wanted: var) {
        if (runner.running) {
            queue = queue.concat([wanted])
            return
        }
        start(wanted)
    }

    function refresh(keepError: bool) {
        const read = makeJob(["list"], "")
        read.keepError = keepError === true
        if (runner.running) {
            if (queue.length === 0)
                queue = [read]
            return
        }
        start(read)
    }

    function apply(layout: string) {
        if (layout === "" || !canChange)
            return
        run(makeJob(["set", layout], Logic.switchError(state, layout)))
    }

    function setMode(id: string, width: int, height: int, rate: int, label: string) {
        if (canChange)
            run(makeJob(["mode", id, width + "x" + height + "@" + rate, label], Logic.settingError(label)))
    }

    function setRotation(id: string, degrees: int, label: string) {
        if (canChange)
            run(makeJob(["rotate", id, String(degrees), label], Logic.settingError(label)))
    }

    function setHdr(id: string, on: bool, name: string) {
        if (canChange)
            run(makeJob(["hdr", id, on ? "on" : "off"],
                on ? qsTr("Windows не удалось включить HDR: %1").arg(name)
                   : qsTr("Windows не удалось выключить HDR: %1").arg(name)))
    }

    function makeMain(id: string, name: string) {
        if (canChange)
            run(makeJob(["main", id], qsTr("Windows не удалось сделать %1 основным экраном").arg(name)))
    }

    function keep() {
        if (pending === null || answered === pending.deadline)
            return
        answered = pending.deadline
        run(makeJob(["keep", pending.id], qsTr("Windows не удалось сохранить настройки экрана")))
    }

    function revert() {
        if (pending === null || answered === pending.deadline)
            return
        answered = pending.deadline
        run(makeJob(["revert", pending.id], qsTr("Windows не удалось восстановить настройки экрана")))
    }

    function setSectionOpen(id: string, open: bool) {
        const sections = Object.assign({}, openSections)
        sections[id] = open
        openSections = sections
    }

    function next() {
        if (queue.length === 0)
            return
        const first = queue[0]
        queue = queue.slice(1)
        start(first)
    }

    function recover() {
        const read = makeJob(["list"], "")
        read.keepError = true
        queue = queue.concat([read])
    }

    function failed(done: var, stderr: string) {
        if (done.args.length === 0 || done.args[0] === "list") {
            error = qsTr("Не удалось прочитать настройки экранов")
            return
        }
        const answer = done.args[0] === "keep" || done.args[0] === "revert"
        if (answer)
            answered = 0
        error = answer && Logic.refusalIsQuiet(stderr) ? "" : Logic.displayError(stderr, done.fail)
        recover()
    }

    property Process helper: Process {
        id: runner

        shell: false
        timeout: 15000
        encoding: "utf-8"
        onFinished: {
            const done = displays.job
            const text = runner.output.trim()
            if (displays.state === null || text !== displays.stateText) {
                const parsed = Logic.parseState(text)
                if (!parsed.ok) {
                    console.warn("Displays: " + parsed.error)
                    displays.failed(done, runner.errorOutput)
                    displays.next()
                    return
                }
                displays.stateText = text
                const order = Logic.rememberOrder(parsed.state, displays.order)
                if (JSON.stringify(order) !== JSON.stringify(displays.order)) {
                    displays.order = order
                    FileStore.write(displays.orderFile, JSON.stringify(order) + "\n")
                }
                displays.state = Logic.arrange(parsed.state, order)
            }
            if (done.keepError !== true)
                displays.error = ""
            if (done.args.length > 0 && done.args[0] === "main")
                reloader.run()
            if (done.args.length > 0 && done.args[0] === "hdr")
                displays.queue = [displays.makeJob(["list"], "")].concat(displays.queue)
            displays.next()
        }
        onFailed: reason => {
            const done = displays.job
            console.warn("Displays: " + Logic.errorText(runner.errorOutput, reason))
            displays.failed(done, runner.errorOutput)
            displays.next()
        }
    }

    property Process reloader: Process {
        id: reloader

        shell: false
        timeout: 15000
        command: {
            const program = String(Qt.application.arguments[0] ?? "")
            const cut = Math.max(program.lastIndexOf("\\"), program.lastIndexOf("/"))
            return [cut >= 0 ? program.slice(0, cut) + "\\yasbc.exe" : "yasbc.exe", "reload"]
        }
        onFailed: reason => console.warn("Displays: couldn't reload YASB: " + reason)
    }

    property Timer ticker: Timer {
        interval: 1000
        repeat: true
        triggeredOnStart: true
        running: displays.pending !== null
        onTriggered: {
            displays.now = Date.now()
            displays.refresh(true)
        }
    }

    property Connections screens: Connections {
        target: Qt.application
        function onScreensChanged() {
            displays.refresh()
        }
    }

    Component.onCompleted: {
        order = Logic.parseOrder(FileStore.exists(orderFile) ? FileStore.read(orderFile) : "")
        aliases = Logic.parseAliases(FileStore.exists(aliasesFile) ? FileStore.read(aliasesFile) : "")
        refresh()
    }
}
