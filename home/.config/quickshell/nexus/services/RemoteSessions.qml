pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import qs
import qs.modules.common
import qs.services.core
import qs.services.server

/**
 * who is connected to this machine right now (the lock screen's privacy indicator, power menu).
 *   rdp / ssh   established client connections to :3389 (Remote Desktop) and :22 (SSH, including
 *               connections arriving through the Cloudflare tunnel, which come from 127.0.0.1)
 * no more `hyprctl | jq; ss | awk` every 10 s while locked. The counts come from the shared
 * ServerState (/proc/net/tcp read in-process), referenced only while a lock screen, its preview
 * or the power menu wants them.
 */
Singleton {
    id: root

    readonly property bool wanted: (GlobalStates.screenLocked || GlobalStates.lockPreviewOpen || GlobalStates.sessionOpen)
        && (Config.options?.lock?.widgets?.remoteSessions ?? true)
    ServiceRef { service: ServerState; active: root.wanted }
    readonly property int rdp: root.wanted ? ServerState.rdpClients : 0
    readonly property int ssh: root.wanted ? ServerState.sshClients : 0
}
