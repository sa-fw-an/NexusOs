import QtQuick
import qs.services
import qs.modules.common

// The weather as the cards, pages and panes of the setups read it.
QtObject {
    property bool tight: false // hours without minutes or spaces, for the terminal
    property bool live: false // somebody looks: only then the weather is asked for
    property bool counted: false
    function count(on) { if (on !== counted) { counted = on; Weather.users += on ? 1 : -1; } }
    onLiveChanged: count(live)
    Component.onCompleted: count(live)
    Component.onDestruction: count(false)
    readonly property bool ready: Weather.hasData
    readonly property string city: String(Weather.data?.city || "").split(",")[0].trim()
    readonly property string temp: String(Weather.data?.temp ?? "").replace(/°[CF]$/, "°")
    readonly property string feels: String(Weather.data?.tempFeelsLike ?? "").replace(/°[CF]$/, "°")
    readonly property string humidity: Weather.data?.humidity ?? ""
    readonly property string wind: Weather.data?.wind ?? ""
    readonly property string words: Weather.conditionText
    readonly property string icon: Weather.condition.icon
    readonly property real now: DateTime.now.getTime()
    function night(ts) { const d = new Date(ts), m = d.getHours() * 60 + d.getMinutes(); return Weather.nightAt(m); }
    function iconOf(code, night) { return Weather.conditionFor(Weather.kindOf(code), night).icon; }
    readonly property var hours: (Weather.data?.hours ?? []).filter(h => h.ts + 3 * 3600e3 > now).map(h => ({ ts: h.ts, t: parseFloat(h.temp), temp: h.temp, rain: h.rain ?? 0,
        when: Qt.locale().toString(new Date(h.ts), /a/i.test(Config.options?.time.format ?? "") ? (tight ? "hAP" : "h AP") : tight ? "HH" : "HH:mm"), icon: iconOf(h.code, night(h.ts)) }))
    readonly property var days: (Weather.data?.days ?? []).filter(d => d.ts >= new Date(now).setHours(0, 0, 0, 0)).map(d => ({ name: Qt.locale().toString(new Date(d.ts), "ddd"), min: d.min, max: d.max, lo: parseFloat(d.min), hi: parseFloat(d.max),
        rain: d.rain ?? 0, icon: iconOf(d.code, false) }))
    readonly property string range: days.length > 0 ? Translation.tr("H:%1  L:%2").arg(days[0].max).arg(days[0].min) : ""
    readonly property string rain: hours.length > 0 ? `${hours[0].rain}%` : ""
}
