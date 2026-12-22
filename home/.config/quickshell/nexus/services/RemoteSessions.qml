pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import qs
import qs.modules.common
import qs.services.core
import qs.services.server
import Quickshell.Hyprland

/**
 * NexusOS: who is connected to this machine right now (the lock screen's privacy indicator, power menu).
 *   rdp / ssh   established client connections to :3389 (Remote Desktop) and :22 (SSH, including
 *               connections arriving through the Cloudflare tunnel, which come from 127.0.0.1)
 * no more `hyprctl | jq; ss | awk` every 10 s while locked. The counts come from the shared
 * ServerState (/proc/net/tcp read in-process, L5-06), referenced only while a lock screen, its preview
 * or the power menu wants them; DPMS from Quickshell's native monitor objects (caelestia services/Hypr.qml).
 */
Singleton {
    id: root

    readonly property bool wanted: (GlobalStates.screenLocked || GlobalStates.lockPreviewOpen || GlobalStates.sessionOpen)
        && (Config.options?.lock?.widgets?.remoteSessions ?? true)
    ServiceRef { service: ServerState; active: root.wanted }
    readonly property int rdp: root.wanted ? ServerState.rdpClients : 0
    readonly property int ssh: root.wanted ? ServerState.sshClients : 0
    // every physical display is off (DPMS / lid) and nobody is on Remote Desktop
    readonly property bool screensOff: {
        const phys = Hyprland.monitors.values.filter(m => !/^(RDP|HEADLESS)/i.test(m?.name ?? ""));
        const on = phys.length === 0 || phys.some(m => { const o = m.lastIpcObject; return !o || (!o.disabled && o.dpmsStatus !== false); });
        return !on && root.rdp === 0;
    }
}
