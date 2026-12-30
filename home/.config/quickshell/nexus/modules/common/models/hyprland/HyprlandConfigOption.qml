pragma ComponentBehavior: Bound
import QtQml
import QtQuick
import qs.modules.common.request
import qs.services
import "../"

NestableObject {
    id: root

    required property string key
    property bool set
    property var value

    Component.onCompleted: fetch()

    Connections {
        target: HyprlandConfig
        function onReloaded() {
            root.fetch();
        }
    }

    function fetch() {
        fetchProc.ask(fetchProc.baseCommand.concat([root.key]));
    }

    function reset() {
        HyprlandConfig.reset(root.key)
    }

    Request { // asked again while it runs (two reloads in a row): the later answer counts
        id: fetchProc
        readonly property list<string> baseCommand: ["hyprctl", "getoption", "-j"]
        onAnswered: text => {
            if (text.trim() === "" || text.trim() === "no such option")
                return;
            try {
                const obj = JSON.parse(text);
                // Note that the value is returned as "<data type>": <value>
                // It's the only field that isn't always in the same key so we put it in an else
                for (const key in obj) {
                    if (key == "option")
                        continue;
                    else if (key == "set")
                        root.set = obj[key];
                    else
                        root.value = obj[key];
                }
            } catch (e) {
                console.log(`[HyprlandConfigOption] Failed to fetch option "${root.key}":\n  - Output: ${text.trim()}\n  - Error: ${e}`);
            }
        }
    }
}
