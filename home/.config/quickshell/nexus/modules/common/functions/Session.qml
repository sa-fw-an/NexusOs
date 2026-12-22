pragma Singleton
import Quickshell
import qs.services
import qs.modules.common

Singleton {
    id: root

    function closeAllWindows() {
        HyprlandData.windowList.map(w => w.pid).forEach(pid => {
            Quickshell.execDetached(["kill", pid]);
        });
    }

    function changePassword() {
        Quickshell.execDetached(["bash", "-c", `${Config.options.apps.changePassword}`]);
    }

    function lock() {
        Quickshell.execDetached(["loginctl", "lock-session"]);
    }

    function suspend() {
        Quickshell.execDetached(["bash", "-c", "systemctl suspend || loginctl suspend"]);
    }

    function logout() {
        closeAllWindows();
        Quickshell.execDetached(["pkill", "-i", "Hyprland"]);
    }

    function launchTaskManager() {
        Quickshell.execDetached(["bash", "-c", `${Config.options.apps.taskManager}`]);
    }

    function hibernate() {
        Quickshell.execDetached(["bash", "-c", `systemctl hibernate || loginctl hibernate`]);
    }

    // lock2: restart / shut down no longer kill every window first. systemd sends the same SIGTERM to them as part
    // of the shutdown, but the old order killed them even when the shutdown was then refused (an inhibitor, a
    // polkit "no"): every window gone, the laptop still up, and nothing said why. Now a refusal is said in a
    // notification and the windows stay (GNOME / KDE: the session ends only once the request is accepted).
    function failNote(what) {
        return ` || notify-send -a NexusOS -u critical -i dialog-error "${what} didn't go through" "The system refused it (another user, an app blocking it, or no permission). Your windows are still open."`;
    }
    function poweroff() {
        Quickshell.execDetached(["bash", "-c", `systemctl poweroff || loginctl poweroff` + root.failNote("Shut down")]);
    }

    function reboot() {
        Quickshell.execDetached(["bash", "-c", `systemctl reboot || loginctl reboot` + root.failNote("Restart")]);
    }

    // NexusOS power menu: one entry point for every power action.
    // NEXUS_POWER_DRYRUN=1 in the shell's environment logs instead of acting (testing).
    readonly property bool dryRun: Quickshell.env("NEXUS_POWER_DRYRUN") === "1"
    function powerAction(id) {
        if (root.dryRun) {
            console.info("[Session] dry run:", id);
            return;
        }
        switch (id) {
        case "lock": root.lock(); break;
        case "logout": root.logout(); break;
        case "sleep": root.suspend(); break;
        case "restart": root.reboot(); break;
        case "shutdown": root.poweroff(); break;
        case "firmware": root.rebootToFirmware(); break;
        }
    }

    function rebootToFirmware() {
        Quickshell.execDetached(["bash", "-c", `systemctl reboot --firmware-setup || loginctl reboot --firmware-setup` + root.failNote("Restart to firmware")]);
    }
}
