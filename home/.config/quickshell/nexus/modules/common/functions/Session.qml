pragma Singleton
import Quickshell
import qs.services
import qs.services.session
import qs.modules.common
import qs.modules.common.act

Singleton {
    id: root

    function changePassword() { // until Settings > Users has its own window for it
        Act.shell(Config.options.apps.changePassword, "Couldn't open the password window");
    }

    function lock() {
        Quickshell.execDetached([Act.tool, "--lock"]);
    }

    function suspend() {
        Act.runLong(["sh", "-c", "systemctl suspend || loginctl suspend"], "The computer didn't go to sleep");
    }

    function logout() {
        EndSession.start("logout");
    }

    function hibernate() {
        Act.runLong(["sh", "-c", "systemctl hibernate || loginctl hibernate"], "The computer didn't hibernate");
    }

    // Log out, restart and shut down ask the programs to close first and wait for unsaved work (services/session).
    function poweroff() { EndSession.start("shutdown"); }
    function reboot() { EndSession.start("restart"); }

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
        EndSession.start("firmware");
    }
}
