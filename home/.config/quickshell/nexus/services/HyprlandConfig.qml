pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Hyprland

import qs.modules.common
import qs.modules.common.functions

/**
 * Writes Hyprland options
 */
Singleton {
    id: root
    
    signal reloaded()

    readonly property string configuratorScriptPath: Quickshell.shellPath("scripts/hyprland/hyprconfigurator.py")
    readonly property string shellOverridesPath: FileUtils.trimFileProtocol(`${Directories.config}/hypr/hyprland/shellOverrides/main.lua`)

    function set(key: string, value: var) {
        root.setMany({ [key]: value })
    }
    
    function setMany(entries: var) {
        let args = []
        for (let key in entries) args.push("--set", key, `${entries[key]}`)
        Quickshell.execDetached([root.configuratorScriptPath, "--file", root.shellOverridesPath].concat(args))
    }
    
    function reset(key: string) {
        root.resetMany([key])
    }
    
    function resetMany(keys: list<string>) {
        let args = []
        for (let i = 0; i < keys.length; i++) args.push("--reset", keys[i])
        Quickshell.execDetached([root.configuratorScriptPath, "--file", root.shellOverridesPath].concat(args))
    }

    Connections {
        target: Hyprland

        function onRawEvent(event) {
            if (event.name == "configreloaded") {
                root.reloaded()
            }
        }
    }
}
