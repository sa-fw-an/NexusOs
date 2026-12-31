import QtQuick
import Quickshell.Io

// Is the charger in? From the kernel, at the moment it changes: UPower tells it only after it has asked the battery again, seconds later.
Item {
    id: root
    property string folder: "/sys/class/power_supply"
    property var online: null // null: not known, or no computer with a charger
    property bool coming: false // a USB-C port takes power: true almost a second before the mains say so, as they first agree on the voltage

    Process {
        running: true
        command: ["udevadm", "monitor", "--kernel", "--subsystem-match=power_supply"]
        stdout: SplitParser { onRead: line => { if (line.startsWith("KERNEL[")) root.look(); } }
    }
    property bool again: false
    function look(): void {
        if (reader.running) root.again = true;
        else reader.running = true;
    }
    Process { // the mains; without one, USB sockets that take power (Scope "Device" is one that gives it)
        id: reader
        running: true
        command: ["sh", "-c", `mains= usb= port=0; cd "$1" || exit; for d in *; do
read -r on 2>/dev/null < "$d/online" || continue; read -r type < "$d/type"; scope=; [ ! -e "$d/scope" ] || read -r scope < "$d/scope"
[ "$on" = 0 ] || on=1
case $d$on in ucsi-source-psy-*1) port=1 ;; esac
case $type in Mains) [ "$mains" = 1 ] || mains=$on ;; USB*) [ "$scope" = Device ] || [ "$usb" = 1 ] || usb=$on ;; esac
done; echo "$port\${mains:-$usb}"`, "sh", root.folder]
        stdout: StdioCollector { onStreamFinished: { const t = text.trim(); root.online = t.length < 2 ? null : t[1] === "1"; root.coming = t[0] === "1"; } }
        onExited: { if (root.again) { root.again = false; root.look(); } }
    }
}
