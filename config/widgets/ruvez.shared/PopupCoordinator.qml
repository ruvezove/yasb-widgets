pragma Singleton
import QtQuick

Item {
    id: root
    visible: false

    signal launcherRequested(string route, var sourceBar, var context)
    property var launcherEntries: []
    property Item powerProvider: null
    property var launcherBar: null
    property bool launcherReachable: false
    property bool navigationStripEnabled: true
    property Item navigationStripBar: null
    property int requestGeneration: 0

    // Popup objects expose visible, open() and close(). Custom actions receive the
    // object, so adapters need not retain QObject references in JS closures.
    // request(key,popup,options): options.open/close(popup), canDismiss(popup),
    // dismissed(reason) and blocked ("defer" or default "refuse"). A custom close
    // may return false to refuse. Open must make the popup visible synchronously.
    // toggle is request plus same-target user close (with the same guard).
    readonly property string owner: _activeKey
    readonly property bool transitioning: _phase === "closing" || _phase === "opening"
    property string _activeKey: ""
    property string _pendingKey: ""
    property QtObject _activeTarget: null
    property QtObject _pendingTarget: null
    property var _activeOptions: null
    property var _pendingOptions: null
    property var _closeIntent: null
    property string _phase: ""
    property string _closingReason: ""
    property bool _scheduled: false
    property bool _everVisible: false

    function _valid(key, popup) {
        return typeof key === "string" && key.length > 0 && popup
                && typeof popup.visible === "boolean"
    }

    function _forgetPending() {
        _pendingKey = ""
        _pendingOptions = null
        _pendingTarget = null
    }

    function _sameOptions(options) {
        return options ? {
            open: options.open, close: options.close,
            canDismiss: options.canDismiss, dismissed: options.dismissed,
            blocked: options.blocked === "defer" ? "defer" : "refuse"
        } : {}
    }

    function _canDismiss() {
        if (!_activeOptions || typeof _activeOptions.canDismiss !== "function")
            return true
        try { return _activeOptions.canDismiss(_activeTarget) === true } catch (_) { return false }
    }

    function request(key, popup, options) {
        if (!_valid(key, popup)) return "invalid"
        ++requestGeneration
        _closeIntent = null
        if (_activeTarget === popup && _phase !== "closing" && popup.closing !== true) {
            if (_activeKey !== key) return "invalid"
            if (!_everVisible || popup.visible) {
                _forgetPending()
                return "already-open"
            }
        }
        _forgetPending()
        if (_activeTarget && _phase !== "closing" && !_canDismiss()
                && (!options || options.blocked !== "defer"))
            return "refused"
        _pendingKey = key
        _pendingOptions = _sameOptions(options)
        _pendingTarget = popup
        _schedule()
        return "queued"
    }

    function toggle(key, popup, options) {
        if (!_valid(key, popup)) return "invalid"
        if (_activeKey !== key || _activeTarget !== popup || _phase === "closing" || popup.closing === true
                || (_everVisible && !popup.visible))
            return request(key, popup, options)

        ++requestGeneration
        _forgetPending()
        if (!_canDismiss()) return "refused"
        _closeIntent = "toggle"
        _schedule()
        return "queued"
    }

    // Call on same-owner nested dialog hide/save if a switch was deferred.
    // Esc/outside continue to be handled by the popup; no focus stealing here.
    function resume() { _schedule() }

    function _schedule() {
        if (_scheduled) return
        _scheduled = true
        Qt.callLater(_advance)
    }

    function _finish(reason) {
        const callback = _activeOptions ? _activeOptions.dismissed : null
        _phase = ""
        _activeKey = ""
        _activeOptions = null
        _closingReason = ""
        _everVisible = false
        _activeTarget = null
        if (typeof callback === "function") {
            try { callback(reason) } catch (_) {}
        }
    }

    function _openPending() {
        const popup = _pendingTarget
        if (!popup) return
        const key = _pendingKey
        const options = _pendingOptions
        _forgetPending()
        _activeOptions = options
        _activeKey = key
        _phase = "opening"
        _activeTarget = popup
        // An already-open target can be adopted but never opened twice.
        if (popup.visible) { _everVisible = true; _phase = "open"; return }
        try {
            if (typeof options.open === "function")
                options.open(popup)
            else
                popup.open()
        } catch (_) {}
        if (_activeTarget && popup.visible) {
            _everVisible = true
            _phase = "open"
        } else {
            _finish(_activeTarget ? "open-failed" : "destroyed")
        }
        _schedule()
    }

    function _closeActive(reason) {
        const popup = _activeTarget
        if (!popup || !popup.visible) return
        _phase = "closing"
        _closingReason = reason
        let refused = false
        try {
            if (typeof _activeOptions.close === "function")
                refused = _activeOptions.close(popup) === false
            else
                popup.close()
        } catch (_) { refused = true }
        if (refused && _activeTarget && popup.visible) {
            _phase = "open"
            _closingReason = ""
            if (_pendingOptions && _pendingOptions.blocked !== "defer")
                _forgetPending()
            return
        }
        _schedule()
    }

    function _advance() {
        _scheduled = false
        if (_activeKey && !_activeTarget)
            _finish("destroyed")
        if (!_pendingTarget)
            _forgetPending()

        if (_activeTarget && !_activeTarget.visible && _phase !== "opening") {
            const reason = _closingReason || (_pendingTarget ? "replacement" : "dismissed")
            _closeIntent = null
            _finish(reason)
        }
        if (!_activeTarget) {
            _closeIntent = null
            _openPending()
            return
        }

        // A proper close animation owns visibility until it really completed.
        if (_phase === "closing" || _phase === "opening") return
        if (_activeTarget.closing === true && _pendingTarget) {
            _phase = "closing"
            _closingReason = "replacement"
            return
        }
        if (_activeTarget === _pendingTarget) {
            _forgetPending()
            return
        }
        const toggleClose = _closeIntent !== null
        _closeIntent = null
        if (!_pendingTarget && !toggleClose) return
        if (!_canDismiss()) {
            if (_pendingOptions && _pendingOptions.blocked !== "defer")
                _forgetPending()
            return
        }
        _closeActive(toggleClose ? "toggle" : "replacement")
    }

    on_ActiveTargetChanged: _schedule()
    on_PendingTargetChanged: _schedule()

    Connections {
        target: root._activeTarget
        function onVisibleChanged() {
            if (root._activeTarget && root._activeTarget.visible) {
                root._everVisible = true
                if (root._phase === "opening") {
                    root._phase = "open"
                }
            }
            root._schedule()
        }
    }
}



