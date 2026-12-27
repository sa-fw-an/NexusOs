// From end4-pC (https://github.com/pctrade/end4-pC, GPL-3.0), services/WorldClock.qml
pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import qs.services
import qs.modules.common

// The time in four places. The distance to UTC comes from the system's own zone files, once and then every half hour.
Singleton {
    id: root
    property int users: 0
    property var offsets: ({}) // zone: minutes
    property double askedAt: 0
    property var all: [] // every zone the system knows, read when the picker opens
    readonly property bool hours12: (Config.options.time.format ?? "").toUpperCase().includes("AP")
    readonly property var entries: Kept.zones.map(z => root.entry(z, DateTime.now, root.offsets[z]))

    function city(zone: string): string { return zone.split("/").pop().replace(/_/g, " "); }
    function entry(zone: string, now: date, offset: var): var {
        if (offset === undefined) return { zone: zone, name: root.city(zone), time: "--:--", offset: "", day: false };
        const t = new Date(now.getTime() + offset * 60000), h = t.getUTCHours(), m = String(t.getUTCMinutes()).padStart(2, "0"), away = Math.abs(offset);
        return { zone: zone, name: root.city(zone), day: h >= 6 && h < 18,
            time: root.hours12 ? `${h % 12 || 12}:${m} ${h >= 12 ? "PM" : "AM"}` : `${String(h).padStart(2, "0")}:${m}`,
            offset: `UTC${offset < 0 ? "-" : "+"}${Math.floor(away / 60)}${away % 60 ? ":" + String(away % 60).padStart(2, "0") : ""}` };
    }
    function put(slot: int, zone: string): void { const z = Array.from(Kept.zones); z[slot] = zone; Kept.zones = z; root.ask(); }
    function ask(): void {
        root.askedAt = Date.now();
        reader.running = false;
        reader.command = ["sh", "-c", 'for z in "$@"; do [ -f "/usr/share/zoneinfo/$z" ] && printf "%s %s\\n" "$z" "$(TZ=":$z" date +%z)"; done', "sh", ...Kept.zones];
        reader.running = true;
    }
    function list(): void { if (root.all.length === 0) lister.running = true; }
    onUsersChanged: if (root.users > 0 && Date.now() - root.askedAt > 1800000) root.ask()
    Connections {
        target: DateTime
        enabled: root.users > 0
        function onNowChanged() { if (DateTime.minutes % 30 === 0 || Date.now() - root.askedAt > 1800000) root.ask(); }
    }
    Process {
        id: reader
        stdout: StdioCollector {
            onStreamFinished: {
                const o = {};
                for (const l of text.trim().split("\n")) {
                    const m = l.match(/^(\S+) ([+-])(\d\d)(\d\d)$/);
                    if (m) o[m[1]] = (m[2] === "-" ? -1 : 1) * (m[3] * 60 + Number(m[4]));
                }
                root.offsets = o;
            }
        }
    }
    Process {
        id: lister
        command: ["timedatectl", "list-timezones"]
        stdout: StdioCollector { onStreamFinished: root.all = text.split("\n").filter(z => z.includes("/") && !z.startsWith("Etc/")) }
    }
}
