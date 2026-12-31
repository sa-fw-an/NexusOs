import QtQuick
import qs.services
import qs.modules.common
import qs.modules.ii.background.widgets.kit
import qs.modules.ii.background.widgets.tile
import qs.modules.ii.background.widgets.desk.shapes

// Weather. S: now; M: now + next hours; L: now, next hours, next days.
// Reuses the shell's Weather service. Without a reading it says why, and a click does the fix.
DeskWidget {
    id: root
    type: "sky"
    icon: hasData ? Weather.condition.icon : Weather.stateIcon
    title: hasData ? w.city : Translation.tr("Weather")

    readonly property var w: Weather.data
    readonly property bool hasData: Weather.hasData
    Component.onCompleted: if (!preview) Weather.users++
    Component.onDestruction: if (!preview) Weather.users--
    function deg(t) { return `${t ?? ""}`.replace("°C", "°").replace("°F", "°"); }
    // whole hours, written as in the Dashboard's Weather tab
    readonly property string hourFormat: /a/i.test(Config.options?.time.format ?? "") ? "h AP" : "HH:mm"
    readonly property var hours: (w?.hours ?? []).filter(h => h.ts > DateTime.clock.date.getTime()).slice(0, 4)
    readonly property var days: (w?.days ?? []).filter(d => d.ts >= new Date(DateTime.clock.date).setHours(0, 0, 0, 0)).slice(0, 3) // an old reading starts with a day that is over
    function iconAt(code, ts) {
        const t = new Date(ts); // 0: a whole day
        return Weather.conditionFor(Weather.kindOf(code), ts > 0 && Weather.nightAt(t.getHours() * 60 + t.getMinutes())).icon;
    }

    // GPS may have no fix: with no reading after 20 s and no city, let wttr.in locate by address.
    // Runtime only, no setting is changed.
    Timer {
        interval: 20000
        running: !root.preview && !root.hasData
        onTriggered: {
            if (root.hasData || (Config.options.bar.weather.city ?? "").length > 0) return;
            if (Weather.gpsActive && !Weather.location.valid) Weather.gpsGaveUp = true;
            Weather.getData();
        }
    }

    cookie: Component { SkyShape {} }
    body: Component {
        Item {
            Item { // no reading
                visible: !root.hasData
                anchors.fill: parent
                Column {
                    width: parent.width
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 8
                    KitIcon { visible: !root.small; anchors.horizontalCenter: parent.horizontalCenter; text: Weather.stateIcon; iconSize: 32; color: root.look.sub }
                    KitText {
                        width: parent.width
                        horizontalAlignment: root.small ? Text.AlignLeft : Text.AlignHCenter
                        wrapMode: Text.Wrap
                        text: Weather.stateText
                        font.family: root.look.font
                        font.pixelSize: root.look.body
                        color: root.look.sub
                    }
                }
                MouseArea { anchors.fill: parent; enabled: !root.preview; cursorShape: Qt.PointingHandCursor; onClicked: Weather.stateAction() }
            }
            Item { // now
                id: nowBox
                visible: root.hasData
                width: root.small || root.large ? parent.width : 112
                height: root.large ? 72 : parent.height
                TileValue {
                    look: root.look
                    size: root.look.display
                    y: root.look.ink ? 2 : 0
                    value: root.deg(root.w.temp)
                }
                Column {
                    anchors.bottom: root.large ? undefined : parent.bottom
                    anchors.right: parent.right
                    y: root.large ? 8 : 0
                    width: parent.width
                    KitText {
                        width: parent.width
                        horizontalAlignment: root.large ? Text.AlignRight : Text.AlignLeft
                        elide: Text.ElideRight
                        text: Weather.condition.text
                        font.family: root.look.font
                        font.pixelSize: root.look.body
                        font.weight: Font.Medium
                        color: root.look.fg
                    }
                    KitText {
                        width: parent.width
                        horizontalAlignment: root.large ? Text.AlignRight : Text.AlignLeft
                        elide: Text.ElideRight
                        text: root.large ? Translation.tr("Feels %1 · Humidity %2").arg(root.deg(root.w.tempFeelsLike)).arg(root.w.humidity) : Translation.tr("Feels %1").arg(root.deg(root.w.tempFeelsLike))
                        font.family: root.look.font
                        font.pixelSize: root.look.caption
                        color: root.look.sub
                    }
                }
            }
            Row { // next hours
                visible: root.hasData && !root.small
                x: root.large ? 0 : parent.width - width
                y: root.large ? 80 : 6
                width: root.large ? parent.width : 184
                Repeater {
                    model: root.small ? 0 : root.hours.length
                    Column {
                        id: hour
                        required property int index
                        readonly property var h: root.hours[index]
                        width: parent.width / 4
                        spacing: 6
                        KitText {
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: Qt.locale().toString(new Date(hour.h?.ts ?? 0), root.hourFormat)
                            font.family: root.look.font
                            font.pixelSize: root.look.caption
                            font.features: ({ "tnum": 1 })
                            color: root.look.sub
                        }
                        KitIcon {
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: root.iconAt(hour.h?.code, hour.h?.ts)
                            iconSize: 24
                            color: root.look.accent
                        }
                        KitText {
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: root.deg(hour.h?.temp)
                            font.family: root.look.num
                            font.pixelSize: root.look.body
                            font.weight: Font.Medium
                            color: root.look.fg
                        }
                    }
                }
            }
            Column { // next days
                visible: root.hasData && root.large
                y: 172
                width: parent.width
                Repeater {
                    model: root.large ? root.days.length : 0
                    Item {
                        id: day
                        required property int index
                        readonly property var v: root.days[index]
                        width: parent.width
                        height: 34
                        Rectangle { width: parent.width; height: 1; color: root.look.track }
                        KitText {
                            anchors.verticalCenter: parent.verticalCenter
                            text: day.index === 0 ? Translation.tr("Today") : Qt.locale().toString(new Date(day.v?.ts ?? 0), "dddd")
                            font.family: root.look.font
                            font.pixelSize: root.look.body
                            color: root.look.fg
                        }
                        KitText {
                            anchors.verticalCenter: parent.verticalCenter
                            anchors.right: range.left
                            anchors.rightMargin: 12
                            visible: Number(day.v?.rain) > 0
                            text: Translation.tr("Rain %1%").arg(day.v?.rain)
                            font.family: root.look.font
                            font.pixelSize: root.look.caption
                            color: root.look.sub
                        }
                        KitText {
                            id: range
                            anchors.verticalCenter: parent.verticalCenter
                            anchors.right: glyph.left
                            anchors.rightMargin: 12
                            text: `${day.v?.min} – ${day.v?.max}`
                            font.family: root.look.num
                            font.pixelSize: root.look.body
                            font.features: ({ "tnum": 1 })
                            color: root.look.fg
                        }
                        KitIcon {
                            id: glyph
                            anchors.verticalCenter: parent.verticalCenter
                            anchors.right: parent.right
                            text: root.iconAt(day.v?.code, 0)
                            iconSize: 20
                            color: root.look.accent
                        }
                    }
                }
            }
        }
    }
}
