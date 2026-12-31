// From iNiR by snowarch (https://github.com/snowarch/inir), GPL-3.0-only
// (families/ansi/modules/WeatherPane.qml).
import QtQuick
import qs.services
import qs.modules.common.functions
import ".."
import "../Skies.js" as Skies
import "../../shared"

Pane {
    id: root
    Sky { id: sky; tight: true; live: root.live && !root.preview }
    readonly property var art: Skies.of(Weather.condition.kind, sky.night(sky.now))
    readonly property bool wide: cols >= 30
    readonly property int spare: rows - 6
    readonly property var days: spare >= 2 ? sky.days.slice(0, spare - (spare > sky.days.length ? 1 : 0)) : []
    title: Tui.say(Translation.tr("Weather"))
    status: wide ? sky.city : ""
    empty: sky.ready ? "" : Tui.say(Translation.tr("No weather yet"))
    function warmth(d) {
        const c = /F$/.test(String(Weather.data?.temp ?? "")) ? (d - 32) / 1.8 : d;
        const steps = [[-5, Tui.blue], [8, Tui.cyan], [18, Tui.green], [26, Tui.yellow], [35, Tui.red]], at = steps.findIndex(s => c < s[0]);
        if (at <= 0) return at === 0 ? Tui.blue : Tui.red;
        return ColorUtils.mix(steps[at][1], steps[at - 1][1], (c - steps[at - 1][0]) / (steps[at][0] - steps[at - 1][0]));
    }
    Row {
        spacing: Tui.cw * 2
        Column {
            visible: root.wide
            Repeater { model: root.art.art; T { required property string modelData; width: Tui.cw * 13; text: modelData; color: Tui.hues[root.art.hue]; elide: Text.ElideNone } }
        }
        Column {
            readonly property int room: (root.cols - (root.wide ? 15 : 0)) * Tui.cw
            Item { width: 1; height: Math.round(Tui.ch / 4) }
            Big { text: sky.temp; scale: Math.min(1, parent.room / width); transformOrigin: Item.TopLeft }
            Item { width: 1; height: Math.round(Tui.ch / 4) }
            T { width: parent.room; text: Tui.say(sky.words) }
            T { id: feels; width: parent.room; readonly property string rain: root.wide ? Tui.say(Translation.tr("Rain %1").arg(sky.rain)) : ""; readonly property string line: Tui.say(Translation.tr("Feels %1").arg(sky.feels))
                readonly property bool fits: Tui.cols(parent.room) >= `${line}  ${rain}`.length; text: fits && rain !== "" ? `${line}  ${rain}` : line; color: Tui.dim }
            T { visible: feels.rain !== "" && !feels.fits; width: parent.room; text: feels.rain; color: Tui.dim }
        }
    }
    Row { // the next hours, where there is room between now and the days
        id: hours
        readonly property int tall: root.rows - 6 - root.days.length - 2
        readonly property var next: sky.hours.slice(0, Math.floor(root.cols / 5))
        readonly property real lo: Math.min(...next.map(h => h.t))
        readonly property real span: Math.max(1, Math.max(...next.map(h => h.t)) - lo)
        visible: tall >= 3 && next.length > 1
        y: 6 * Tui.ch
        Repeater {
            model: hours.visible ? hours.next : []
            Item {
                id: hour
                required property var modelData
                required property int index
                readonly property int high: Math.max(3, Math.round((0.2 + 0.8 * (modelData.t - hours.lo) / hours.span) * (hours.tall - 2) * Tui.ch))
                width: 5 * Tui.cw; height: hours.tall * Tui.ch
                Rectangle { x: 0; y: parent.height - Tui.ch - height; width: 4 * Tui.cw; height: hour.high; color: root.warmth(hour.modelData.t); opacity: hour.index === 0 ? 1 : 0.6 }
                T { y: parent.height - 2 * Tui.ch - hour.high; width: 4 * Tui.cw; horizontalAlignment: Text.AlignHCenter; text: Math.round(hour.modelData.t) + "\u00b0"; elide: Text.ElideNone }
                T { y: parent.height - Tui.ch; width: 4 * Tui.cw; horizontalAlignment: Text.AlignHCenter; text: hour.modelData.when; color: Tui.dim }
            }
        }
    }
    Column {
        id: list
        anchors.bottom: parent.bottom
        width: parent.width
        readonly property real lo: Math.min(...sky.days.map(d => d.lo))
        readonly property real span: Math.max(1, Math.max(...sky.days.map(d => d.hi)) - lo)
        Repeater {
            model: root.days
            Item {
                id: day
                required property var modelData
                required property int index
                width: list.width; height: Tui.ch
                T { text: index === 0 ? Tui.say(Translation.tr("Today")) : Tui.say(day.modelData.name); width: Tui.cw * 6; color: day.index === 0 ? Tui.accent : Tui.fg }
                T { x: Tui.cw * 6; width: Tui.cw * 4; horizontalAlignment: Text.AlignRight; text: day.modelData.min.replace(/[CF]$/, ""); color: Tui.dim }
                Item {
                    id: lane
                    x: Tui.cw * 11; width: Math.max(0, root.cols - 16) * Tui.cw; height: Tui.ch
                    Rectangle { y: Math.round(Tui.ch / 2); width: parent.width; height: 1; color: Tui.track }
                    Rectangle {
                        x: Math.round((day.modelData.lo - list.lo) / list.span * lane.width)
                        width: Math.max(Tui.cw, Math.round((day.modelData.hi - day.modelData.lo) / list.span * lane.width))
                        y: Math.round(Tui.ch * 0.34); height: Math.round(Tui.ch * 0.34)
                        gradient: Gradient { orientation: Gradient.Horizontal; GradientStop { position: 0; color: root.warmth(day.modelData.lo) } GradientStop { position: 1; color: root.warmth(day.modelData.hi) } }
                    }
                }
                T { x: list.width - Tui.cw * 4; width: Tui.cw * 4; text: day.modelData.max.replace(/[CF]$/, "") }
            }
        }
    }
}
