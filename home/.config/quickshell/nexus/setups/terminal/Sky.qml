import QtQuick
import qs.services
import qs.modules.common

// The weather as the panes read it.
QtObject {
    readonly property bool ready: Weather.hasData
    readonly property string city: String(Weather.data?.city ?? "").split(",")[0].trim()
    readonly property string temp: String(Weather.data?.temp ?? "").replace(/°[CF]$/, "°")
    readonly property string feels: String(Weather.data?.tempFeelsLike ?? "").replace(/°[CF]$/, "°")
    readonly property string words: Weather.conditionText
    readonly property real now: DateTime.now.getTime()
    function night(ts) { const d = new Date(ts), m = d.getHours() * 60 + d.getMinutes(); return m < Weather.minutesOf(Weather.data?.sunrise, 390) || m >= Weather.minutesOf(Weather.data?.sunset, 1080); }
    readonly property var hours: (Weather.data?.hours ?? []).filter(h => h.ts > now - 1800e3).map(h => ({ ts: h.ts, t: parseFloat(h.temp), temp: h.temp, rain: h.rain ?? 0,
        when: Qt.locale().toString(new Date(h.ts), /a/i.test(Config.options?.time.format ?? "") ? "hAP" : "HH") }))
    readonly property var days: (Weather.data?.days ?? []).map(d => ({ name: Qt.locale().toString(new Date(d.ts), "ddd"), min: d.min, max: d.max, lo: parseFloat(d.min), hi: parseFloat(d.max),
        rain: d.rain ?? 0 }))
    readonly property string rain: hours.length > 0 ? `${hours[0].rain}%` : ""
}
