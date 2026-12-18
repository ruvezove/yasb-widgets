pragma ComponentBehavior: Bound

import QtQml
import Yasb

QtObject {
    id: reader

    required property string addon
    readonly property var values: state.values
    readonly property bool ok: state.ok
    property string file: "%LOCALAPPDATA%\\YASB\\data\\avodahrwx.prefs\\" + configId() + ".json"

    property var state: read()

    function reload() {
        state = read()
    }

    function configId(): string {
        if (FileStore.exists("manifest.json")) {
            try {
                const manifest = JSON.parse(FileStore.read("manifest.json"))
                if (typeof manifest?.id === "string" && /^[a-z0-9-]+\.[a-z][a-z0-9]*$/.test(manifest.id))
                    return manifest.id
            } catch (error) {
            }
        }
        return "config"
    }

    function read(): var {
        if (!FileStore.exists(file))
            return { ok: true, values: {} }
        const isObject = value => value !== null && typeof value === "object" && !Array.isArray(value)
        try {
            const settings = JSON.parse(FileStore.read(file))
            if (!isObject(settings))
                throw new Error("it isn't one JSON object")
            if (!(addon in settings))
                return { ok: true, values: {} }
            if (!isObject(settings[addon]))
                throw new Error(`its "${addon}" isn't an object`)
            return { ok: true, values: settings[addon] }
        } catch (error) {
            console.warn(`PrefsReader: ${file} can't be read, so ${addon} uses its defaults: ${error.message ?? error}`)
            return { ok: false, values: {} }
        }
    }
}
