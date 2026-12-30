import QtQuick
import qs.modules.common
import qs.modules.common.widgets.surface

// A time of day, written the way the system shows it ("7:30 PM" or "19:30"). The stored value stays "HH:mm".
// Typing either form works; anything else puts the old time back (GNOME Settings and the Windows time picker follow
// the clock format too).
SettingsTextField {
    id: root
    property string value // "HH:mm"
    signal committed(string v)
    readonly property string format: Config.options?.time.format ?? "hh:mm"

    // "HH:mm" -> the system's format; also for the sentences around the field
    function shown(v) {
        const m = /^(\d{1,2}):(\d{2})$/.exec(v ?? "");
        if (!m) return v ?? "";
        const d = new Date(2000, 0, 1, Number(m[1]), Number(m[2])); // a fixed day: today may be the one that skips an hour
        return Qt.locale().toString(d, root.format);
    }
    function parse(s) {
        const m = /^\s*(\d{1,2})(?:[:.\s]?(\d{2}))?\s*([ap])?\.?m?\.?\s*$/i.exec(s);
        if (!m) return "";
        let h = Number(m[1]);
        const min = Number(m[2] ?? 0), half = (m[3] ?? "").toLowerCase();
        if (half !== "") {
            if (h < 1 || h > 12) return "";
            h = h % 12 + (half === "p" ? 12 : 0);
        }
        return h < 24 && min < 60 ? `${String(h).padStart(2, "0")}:${String(min).padStart(2, "0")}` : "";
    }
    implicitWidth: 104
    horizontalAlignment: Text.AlignHCenter
    text: root.shown(root.value)
    onEditingFinished: {
        const v = root.parse(root.text);
        if (v !== "" && v !== root.value) root.committed(v);
        root.text = Qt.binding(() => root.shown(root.value));
    }
}
