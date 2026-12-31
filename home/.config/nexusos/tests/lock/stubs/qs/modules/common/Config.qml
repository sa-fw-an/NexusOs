pragma Singleton
import QtQuick
QtObject {
    property bool ready: false
    property var options: ({ lock: { fingerprint: { unlock: true }, animations: true, useHyprlock: false, launchOnStartup: false, security: { unlockKeyring: true } }, policies: { ai: 0 } })
}
