pragma ComponentBehavior: Bound
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.widgets.surface
import QtQuick
import QtQuick.Layouts

// Weather details from the shared Weather service (wttr.in).
Item {
    id: root
    readonly property bool ok: Weather.hasData // the one readiness flag
    property bool counted: false // as a weather user, only while on screen: the page is kept when the Dashboard closes
    function count(on) { if (on !== root.counted) { root.counted = on; Weather.users += on ? 1 : -1; } }
    onVisibleChanged: root.count(root.visible)
    Component.onCompleted: { root.count(root.visible); if (!root.ok || Weather.data.cached || root.oldForecast) Weather.getData(); }
    // a reply from before midnight still starts with yesterday (Caelestia services/Weather.qml asks by date)
    readonly property double dayStart: { const d = new Date(root.now); d.setHours(0, 0, 0, 0); return d.getTime(); }
    readonly property bool oldForecast: (Weather.data?.days ?? []).some(d => d.ts < root.dayStart)
    onDayStartChanged: if (root.ok && root.oldForecast) Weather.getData()
    Component.onDestruction: root.count(false)
    // macOS Weather: relative "Updated 5 min ago", not an ambiguous "3:03 PM • 10/12/2026"
    property real now: Date.now()
    Timer { interval: 30000; running: root.visible; repeat: true; triggeredOnStart: true; onTriggered: root.now = Date.now() }
    // wttr.in gives "06:05 AM"; show sunrise / sunset in the user's clock format, like the bar ("6:05 AM")
    function clockText(s) {
        const m = Weather.minutesOf(s, -1);
        if (m < 0) return s ?? "–";
        const d = new Date(); d.setHours(Math.floor(m / 60), m % 60, 0, 0);
        return Qt.locale().toString(d, Config.options?.time.format ?? "hh:mm");
    }
    // WHO UV scale, as GNOME Weather / macOS Weather: "0" alone said nothing
    function uvText(v) {
        const n = parseInt(v);
        if (isNaN(n)) return "–";
        const w = n <= 2 ? Translation.tr("Low") : n <= 5 ? Translation.tr("Moderate") : n <= 7 ? Translation.tr("High")
            : n <= 10 ? Translation.tr("Very high") : Translation.tr("Extreme");
        return `${n} · ${w}`;
    }
    readonly property bool twelve: /a/i.test(Config.options?.time.format ?? "")
    // GNOME Weather / macOS Weather: the next hours and the next days, from the same reply
    readonly property var hours: (Weather.data?.hours ?? []).filter(h => h.ts + 3 * 3600000 > root.now).slice(0, 8) // the slot we are in ("Now") first
        .map((h, i) => i === 0 && h.ts <= root.now && !isNaN(parseInt(Weather.data?.temp)) ? Object.assign({}, h, { temp: `${parseInt(Weather.data.temp)}°` }) : h) // same number as the header
    readonly property var days: (Weather.data?.days ?? []).filter(d => d.ts >= root.dayStart)
    readonly property var today: root.days.length > 0 && root.days[0].ts === root.dayStart ? root.days[0] : null
    // the bars under the hours: the coldest slot is a short bar, the warmest a full one
    readonly property var hourTemps: root.hours.map(h => parseInt(h.temp))
    readonly property real coldest: Math.min(...root.hourTemps)
    readonly property real warmest: Math.max(...root.hourTemps)
    function slotNight(ts) {
        const d = new Date(ts), m = d.getHours() * 60 + d.getMinutes();
        return Weather.nightAt(m);
    }
    function dayName(ts) {
        const d = new Date(ts), t = new Date(root.now);
        t.setHours(0, 0, 0, 0);
        const diff = Math.round((d.getTime() - t.getTime()) / 86400000);
        return diff === 0 ? Translation.tr("Today") : diff === 1 ? Translation.tr("Tomorrow") : Qt.locale().toString(d, "dddd");
    }
    readonly property string updatedText: {
        const t = Weather.data?.fetchedAt ?? 0;
        if (!t) return Weather.data?.lastRefresh ?? "";
        const min = Math.floor((root.now - t) / 60000);
        if (min < 1) return Translation.tr("just now");
        if (min < 60) return Translation.tr("%1 min ago").arg(min);
        return Translation.tr("at %1").arg(Qt.locale().toString(new Date(t), Config.options?.time.format ?? "hh:mm"));
    }
    ColumnLayout {
        anchors.fill: parent
        spacing: Appearance.spacing.m
        DashCard {
            Layout.fillWidth: true
            Layout.preferredHeight: root.ok ? Appearance.room(168) : -1
            Layout.fillHeight: !root.ok
            RowLayout {
                anchors.fill: parent
                spacing: Appearance.spacing.l // GNOME Weather: the reading sits right next to the icon
                Item {
                    Layout.preferredWidth: 132
                    Layout.alignment: Qt.AlignVCenter
                    implicitWidth: 132; implicitHeight: 132
                    MaterialShape { anchors.fill: parent; implicitSize: 132; shape: MaterialShape.Shape.Cookie12Sided; color: Appearance.colors.colTertiaryContainer }
                    MaterialSymbol { anchors.centerIn: parent; text: root.ok ? Weather.condition.icon : Weather.stateIcon; fill: 1; iconSize: 64; color: Appearance.colors.colOnTertiaryContainer }
                }
                ColumnLayout {
                    Layout.alignment: Qt.AlignVCenter | Qt.AlignLeft
                    Layout.fillWidth: true // a long city / state line elides instead of running under the refresh button
                    spacing: Appearance.spacing.xxs
                    StyledText {
                        text: root.ok ? Weather.data.temp : Translation.tr("No weather yet")
                        color: Appearance.colors.colOnSurface
                        font.family: Appearance.font.family.title
                        font.pixelSize: root.ok ? 64 : 28
                        font.variableAxes: ({ "wght": 600 })
                    }
                    StyledText {
                        Layout.fillWidth: true
                        elide: Text.ElideRight
                        text: root.ok ? Translation.tr("%1 · feels like %2").arg(Weather.conditionText).arg(Weather.data.tempFeelsLike) : Weather.stateText
                        color: Appearance.colors.colOnSurfaceVariant
                        font.pixelSize: Appearance.font.pixelSize.normal
                    }
                    RowLayout { // where the place comes from, and the way to change it
                        Layout.fillWidth: true
                        visible: root.ok
                        spacing: Appearance.spacing.xs
                        StyledText {
                            Layout.fillWidth: true
                            Layout.maximumWidth: implicitWidth
                            elide: Text.ElideRight
                            text: `${Weather.data.city} · ${Weather.placeText} ·`
                            color: Appearance.colors.colOnSurfaceVariant
                            font.pixelSize: Appearance.font.pixelSize.smaller
                        }
                        StyledText {
                            id: changePlace
                            text: Translation.tr("Change")
                            color: Appearance.colors.colPrimary
                            font.pixelSize: Appearance.font.pixelSize.smaller
                            font.underline: changeMouse.containsMouse || changePlace.activeFocus
                            activeFocusOnTab: true
                            Accessible.role: Accessible.Link
                            Accessible.name: Translation.tr("Change the city")
                            Accessible.onPressAction: Weather.openPlaceSetting()
                            Keys.onReturnPressed: Weather.openPlaceSetting()
                            Keys.onEnterPressed: Weather.openPlaceSetting()
                            Keys.onSpacePressed: Weather.openPlaceSetting()
                            MouseArea {
                                id: changeMouse
                                anchors.fill: parent
                                anchors.margins: -5
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: Weather.openPlaceSetting()
                            }
                        }
                        Item { Layout.fillWidth: true }
                    }
                    StyledText {
                        visible: root.ok
                        text: Weather.data.cached ? (Weather.loadingSaid ? Translation.tr("Last reading (cached) · refreshing…") : Weather.lastError !== "" ? Translation.tr("Last reading (cached) · offline") : Translation.tr("Last reading (cached)"))
                            : Translation.tr("Updated %1").arg(root.updatedText)
                        color: Appearance.colors.colOnSurfaceVariant
                        font.pixelSize: Appearance.font.pixelSize.smaller
                    }
                }
                Repeater { // today at a glance, in the free half of the card
                    model: root.ok && root.today ? [
                        { name: Translation.tr("High"), v: root.today.max },
                        { name: Translation.tr("Low"), v: root.today.min },
                        { name: Translation.tr("Rain chance"), v: `${root.today.rain}%` },
                    ] : []
                    ColumnLayout {
                        id: glance
                        required property var modelData
                        Layout.alignment: Qt.AlignVCenter
                        Layout.preferredWidth: Appearance.room(88)
                        spacing: 0
                        StyledText {
                            Layout.alignment: Qt.AlignHCenter
                            text: glance.modelData.v
                            color: Appearance.colors.colOnSurface
                            font.family: Appearance.font.family.title
                            font.pixelSize: 28
                        }
                        StyledText {
                            Layout.alignment: Qt.AlignHCenter
                            text: glance.modelData.name
                            color: Appearance.colors.colOnSurfaceVariant
                            font.pixelSize: Appearance.font.pixelSize.smaller
                        }
                    }
                }
                HeaderIconButton { // the Settings icon button (hover, press, tooltip, keyboard focus); spins while fetching
                    id: refreshBtn
                    Layout.alignment: Qt.AlignTop
                    icon: "refresh"
                    tooltip: Weather.loadingSaid ? Translation.tr("Refreshing…") : Translation.tr("Refresh")
                    iconColor: Appearance.colors.colOnSurfaceVariant
                    onClicked: root.ok ? Weather.retry() : Weather.stateAction()
                    RotationAnimation on rotation {
                        running: Weather.loadingSaid && root.visible && !Appearance.reduceMotion
                        loops: Animation.Infinite
                        from: 0; to: 360; duration: 900
                        onRunningChanged: if (!running) refreshBtn.rotation = 0
                    }
                }
            }
        }
        GridLayout { // compact 72 px detail cells
            visible: root.ok
            Layout.fillWidth: true
            columns: 4
            rowSpacing: Appearance.spacing.m
            columnSpacing: Appearance.spacing.m
            Repeater {
                model: [
                    { icon: "humidity_percentage", name: Translation.tr("Humidity"), v: Weather.data?.humidity },
                    { icon: "air", name: Translation.tr("Wind"), v: `${Weather.data?.wind ?? ""} ${Weather.data?.windDir ?? ""}` },
                    { icon: "rainy", name: Translation.tr("Rain"), v: Weather.data?.precip },
                    { icon: "wb_sunny", name: Translation.tr("UV index"), v: root.uvText(Weather.data?.uv) },
                    { icon: "compress", name: Translation.tr("Pressure"), v: Weather.data?.press },
                    { icon: "visibility", name: Translation.tr("Visibility"), v: Weather.data?.visib },
                    { icon: "wb_twilight", name: Translation.tr("Sunrise"), v: root.clockText(Weather.data?.sunrise) },
                    { icon: "bedtime", name: Translation.tr("Sunset"), v: root.clockText(Weather.data?.sunset) },
                ]
                DashCard {
                    id: stat
                    required property var modelData
                    Layout.fillWidth: true
                    Layout.preferredHeight: Appearance.room(72)
                    pad: 14
                    RowLayout {
                        anchors.fill: parent
                        spacing: Appearance.spacing.m
                        Item {
                            implicitWidth: 40; implicitHeight: 40
                            MaterialShape { anchors.fill: parent; implicitSize: 40; shape: MaterialShape.Shape.Cookie9Sided; color: Appearance.colors.colSecondaryContainer }
                            MaterialSymbol { anchors.centerIn: parent; text: stat.modelData.icon; fill: 1; iconSize: 20; color: Appearance.colors.colOnSecondaryContainer }
                        }
                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 0
                            StyledText { text: stat.modelData.name; color: Appearance.colors.colOnSurfaceVariant; font.pixelSize: Appearance.font.pixelSize.smaller }
                            StyledText { Layout.fillWidth: true; elide: Text.ElideRight; text: root.ok ? `${stat.modelData.v ?? "–"}` : "–"; color: Appearance.colors.colOnSurface; font.pixelSize: Appearance.font.pixelSize.normal; font.variableAxes: Appearance.font.variableAxes.title }
                        }
                    }
                }
            }
        }
        RowLayout { // forecast
            visible: root.ok && (root.hours.length > 0 || root.days.length > 0)
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: Appearance.spacing.m
            DashCard {
                order: 1
                Layout.fillWidth: true
                Layout.fillHeight: true
                visible: root.hours.length > 0
                title: Translation.tr("Next hours")
                RowLayout {
                    anchors.fill: parent
                    spacing: 0
                    uniformCellSizes: true // the slots share the whole width
                    Repeater {
                        model: root.hours
                        ColumnLayout {
                            id: slot
                            required property var modelData
                            required property int index
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            spacing: Appearance.spacing.xs
                            StyledText {
                                Layout.alignment: Qt.AlignHCenter
                                text: slot.index === 0 && slot.modelData.ts <= root.now ? Translation.tr("Now")
                                    : Qt.locale().toString(new Date(slot.modelData.ts), root.twelve ? "h AP" : "HH:mm")
                                color: Appearance.colors.colOnSurfaceVariant
                                font.pixelSize: Appearance.font.pixelSize.smaller
                            }
                            MaterialSymbol {
                                Layout.alignment: Qt.AlignHCenter
                                text: Weather.conditionFor(Weather.kindOf(slot.modelData.code), root.slotNight(Math.max(slot.modelData.ts, slot.index === 0 ? root.now : 0))).icon
                                fill: 1
                                iconSize: 24
                                color: Appearance.colors.colOnSurface
                            }
                            StyledText {
                                Layout.alignment: Qt.AlignHCenter
                                text: slot.modelData.temp
                                color: Appearance.colors.colOnSurface
                                font.family: Appearance.font.family.numbers
                                font.pixelSize: Appearance.font.pixelSize.normal
                            }
                            Item { // how warm, against the other hours
                                Layout.fillWidth: true
                                Layout.fillHeight: true
                                Rectangle {
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    anchors.bottom: parent.bottom
                                    width: 28
                                    height: parent.height * (root.warmest > root.coldest ? 0.25 + 0.75 * (parseInt(slot.modelData.temp) - root.coldest) / (root.warmest - root.coldest) : 0.6)
                                    radius: Appearance.rounding.verysmall
                                    color: slot.index === 0 ? Appearance.colors.colPrimary : Appearance.colors.colSecondaryContainer
                                }
                            }
                            StyledText {
                                Layout.alignment: Qt.AlignHCenter
                                opacity: slot.modelData.rain >= 20 ? 1 : 0 // the row keeps its height
                                text: `${slot.modelData.rain}%`
                                color: Appearance.colors.colPrimary
                                font.family: Appearance.font.family.numbers
                                font.pixelSize: Appearance.font.pixelSize.smaller
                            }
                        }
                    }
                }
            }
            DashCard {
                order: 2
                Layout.preferredWidth: Appearance.room(260)
                Layout.fillHeight: true
                visible: root.days.length > 0
                title: Translation.tr("Next days")
                ColumnLayout {
                    anchors.fill: parent
                    spacing: 0
                    Repeater {
                        model: root.days
                        RowLayout {
                            id: dayRow
                            required property var modelData
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            spacing: Appearance.spacing.s
                            StyledText {
                                Layout.fillWidth: true
                                elide: Text.ElideRight
                                text: root.dayName(dayRow.modelData.ts)
                                color: Appearance.colors.colOnSurface
                                font.pixelSize: Appearance.font.pixelSize.smallie
                            }
                            MaterialSymbol {
                                text: Weather.conditionFor(Weather.kindOf(dayRow.modelData.code), false).icon
                                fill: 1
                                iconSize: 20
                                color: Appearance.colors.colOnSurface
                            }
                            StyledText {
                                Layout.preferredWidth: Appearance.room(72)
                                horizontalAlignment: Text.AlignRight
                                text: `${dayRow.modelData.max} / ${dayRow.modelData.min}`
                                color: Appearance.colors.colOnSurfaceVariant
                                font.family: Appearance.font.family.numbers
                                font.pixelSize: Appearance.font.pixelSize.smallie
                            }
                        }
                    }
                }
            }
        }
        Item { Layout.fillHeight: true; visible: root.ok && root.hours.length === 0 && root.days.length === 0 }
    }
}
