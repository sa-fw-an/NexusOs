pragma Singleton
import QtQuick
import qs.services as Nexus
import "../theme"

QtObject {
    id: root
    readonly property var source: Nexus.Weather.data ?? ({})
    readonly property bool available: Nexus.Weather.hasData
    readonly property string place: Nexus.Weather.placeName
    readonly property string description: root.available ? Nexus.Weather.conditionText : ""
    readonly property int temperature: root.number(root.source.temp)
    readonly property real celsius: /F/.test(root.source.temp ?? "") ? (root.temperature - 32) / 1.8 : root.temperature
    readonly property int feelsLike: root.number(root.source.tempFeelsLike)
    readonly property var day: (root.source.days ?? []).find(d => d.ts >= new Date(Nexus.DateTime.now).setHours(0, 0, 0, 0)) // an old reading starts with a day that is over
    readonly property int high: root.number(root.day?.max)
    readonly property int low: root.number(root.day?.min)
    readonly property string range: root.day ? `${root.high}° / ${root.low}°` : ""
    readonly property string glyph: root.available ? root.glyphOf(root.source.wCode, Nexus.Weather.isNight) : "󰅤"
    // sun | night | cloud: the shape a sticker takes
    readonly property string sky: ["󰖨", "󰖕"].includes(root.glyph) ? "sun" : ["󰖔", "󰼱"].includes(root.glyph) ? "night" : "cloud"
    readonly property var ahead: {
        const now = Nexus.DateTime.now, today = now.toDateString(), twelve = /a/i.test(SettingsService.clockFormat)
        return (root.source.hours ?? []).filter(h => h.ts > now.getTime()).slice(0, 6).map(h => {
            const at = new Date(h.ts), minutes = at.getHours() * 60 + at.getMinutes()
            const night = Nexus.Weather.nightAt(minutes)
            const half = `${Qt.locale().toString(at, "h AP").split(/\s/)[0]} ${Qt.locale().toString(at, "AP").replace(/[.\s]/g, "")}` // "2 A. M." is too long for its place
            return { hour: twelve ? half : String(at.getHours()).padStart(2, "0"), unit: twelve ? "" : "h", clock: twelve ? half : Qt.locale().toString(at, "HH:mm"), tomorrow: at.toDateString() !== today, temperature: root.number(h.temp), glyph: root.glyphOf(h.code, night), rain: h.rain ?? 0 }
        })
    }
    function number(text: var): int { return Math.round(parseFloat(text)) || 0 }
    function glyphOf(code: var, night: bool): string {
        switch (Nexus.Weather.kindOf(code)) {
        case "clear": return night ? "󰖔" : "󰖨"
        case "partly": return night ? "󰼱" : "󰖕"
        case "fog": return "󰖑"
        case "rain": return [299, 302, 305, 308, 356, 359].includes(parseInt(code)) ? "󰖖" : "󰼳"
        case "snow": return "󰼶"
        case "thunder": return "󰙾"
        default: return "󰖐"
        }
    }
}
