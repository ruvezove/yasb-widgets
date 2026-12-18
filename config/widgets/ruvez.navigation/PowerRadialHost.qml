pragma ComponentBehavior: Bound
import QtQuick
import "../ruvez.shared" as Shared

Item {
    id: host
    required property Item sourceBar
    signal requestPage(string page)
    readonly property Item provider: Shared.PopupCoordinator.powerProvider?.bar === sourceBar
        ? Shared.PopupCoordinator.powerProvider : null
    readonly property bool available: provider !== null
    readonly property var backEntry: ({id:"back",label:"Назад",glyph:"\ue72b",enabled:true})
    property string page: "launcher"
    readonly property var info: ({
        main: {title:"Питание", preferred:"lock", parent:"launcher", actions:provider?.radialPrimary},
        restart: {title:"Перезагрузка", preferred:"restart-normal", parent:"main", actions:provider?.radialRestart},
        shutdown: {title:"Выключение", preferred:"shutdown-normal", parent:"main", actions:provider?.radialShutdown},
        timer: {title:"Таймер выключения", preferred:"timer-5", parent:"shutdown", actions:provider?.radialTimers}
    })[page]
    readonly property var entries: (info?.actions ?? []).concat([backEntry])
    readonly property string preferredAction: info?.preferred ?? ""

    function back() {
        if (info) requestPage(info.parent)
    }

    function choose(action, context) {
        if (!Shared.PhonePowerPolicy.effective) return false
        if (action === "back") { back(); return true }
        if (page === "main" && ["restart","shutdown"].includes(action)) {
            requestPage(action)
            return true
        }
        if (page === "shutdown" && action === "shutdown-timer") {
            requestPage("timer")
            return true
        }
        if (page === "shutdown" && action === "timer-cancel") {
            provider?.cancelShutdown()
            back()
            return true
        }
        return provider?.openRadialAction(action,page,context) === true
    }
}
