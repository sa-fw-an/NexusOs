import QtQuick
import QtQuick.Layouts
import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.ii.background.widgets.kit
import qs.modules.ii.background.widgets.desk.shapes

// Sky: current weather. The cookie's shape follows the conditions (sunny burst, puffy clouds,
// bun for rain, flower for snow, boom for storms). Reuses the shell's Weather service
// (wttr.in every bar.weather.fetchInterval). No location lookup is started here: with no city
// (and no working GPS) it asks you to set one.
DeskWidget {
    id: root

    readonly property var w: Weather.data
    // keep the Weather service polling while this widget exists (not for store previews)
    Component.onCompleted: if (!preview) Weather.users++
    Component.onDestruction: if (!preview) Weather.users--
    // one condition mapping and one readiness flag for every view (services/Weather.qml)
    readonly property bool hasData: Weather.hasData
    readonly property bool needsCity: !hasData && (Config.options.bar.weather.city ?? "").length === 0
    readonly property string kind: Weather.condition.kind
    readonly property string icon: hasData ? Weather.condition.icon : Weather.stateIcon
    readonly property var skyShape: {
        switch (root.kind) {
        case "clear": return MaterialShape.Shape.VerySunny;
        case "partly": return MaterialShape.Shape.Sunny;
        case "thunder": return MaterialShape.Shape.SoftBoom;
        case "snow": return MaterialShape.Shape.Flower;
        case "rain": return MaterialShape.Shape.Bun;
        case "fog": return MaterialShape.Shape.Oval;
        default: return MaterialShape.Shape.Puffy;
        }
    }
    readonly property string role: kind === "thunder" ? "error" : (kind === "rain" || kind === "snow") ? "secondary" : (kind === "cloud" || kind === "fog") ? "tertiary" : "primary"
    readonly property string conditionText: hasData ? Weather.condition.text : ""

    // Out-of-the-box location: the Weather service tries GPS (geoclue), which often cannot get a fix
    // here. If it has produced nothing after 20 s and no city is set, switch the service to its
    // city path with an empty city: wttr.in then locates by the request's IP. Runtime only, no config
    // is changed; the bar weather benefits too.
    Timer {
        interval: 20000
        running: !root.preview && !root.hasData
        onTriggered: {
            if (root.hasData || (Config.options.bar.weather.city ?? "").length > 0) return;
            if (Weather.gpsActive && !Weather.location.valid) Weather.gpsActive = false;
            Weather.getData();
        }
    }

    // Cookie skin: shapes floating on the wallpaper like the clock. Ink skin: the retro card.
    readonly property bool useCookie: root.skin !== "ink"
    Loader {
        id: layoutLoader
        sourceComponent: root.useCookie ? cookieLayout : cardLayout
        onLoaded: { root.card = item; item.skin = root.skin; if (root.live) item.enter(); }
    }
    Component {
        id: cardLayout
        HomeCard {
            id: card
            title: Translation.tr("Sky")
            showHeader: false
            subtitle: root.hasData ? `${root.w.city}` : ""

            RowLayout {
                Layout.fillWidth: true
                spacing: 14
                function enterAt(i) { pop.restart(); }
                SequentialAnimation {
                    id: pop
                    PropertyAction { target: sky; property: "scale"; value: 0.5 }
                    NumberAnimation { target: sky; property: "scale"; to: 1; duration: Kit.slow; easing.type: Easing.OutBack; easing.overshoot: 1.8 }
                }
                Item {
                    implicitWidth: 104
                    implicitHeight: 104
                    MaterialShape {
                        id: sky
                        visible: !card.ink
                        anchors.centerIn: parent
                        implicitSize: 104
                        shape: root.skyShape
                        color: Kit.container(root.role)
                        Behavior on color { ColorAnimation { duration: Kit.slow; easing.type: Easing.OutCubic } }
                        KitIcon {
                            anchors.centerIn: parent
                            text: root.icon
                            iconSize: 46
                            color: Kit.onContainer(root.role)
                        }
                    }
                    Rectangle {
                        visible: card.ink
                        anchors.fill: parent
                        color: "transparent"
                        border.width: 1
                        border.color: Kit.ink
                        KitIcon { anchors.centerIn: parent; text: root.icon; iconSize: 48; fill: 0; color: Kit.ink }
                    }
                }
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 2
                    MorphText {
                        visible: root.hasData
                        text: root.w.temp ?? ""
                        font.family: card.ink ? Kit.fontMono : Kit.fontNum
                        font.pixelSize: 44
                        font.weight: card.ink ? Font.Bold : Font.DemiBold
                        color: card.ink ? Kit.ink : Kit.text
                    }
                    KitText {
                        Layout.fillWidth: true
                        text: root.hasData ? root.conditionText : Weather.stateText
                        font.family: card.ink ? Kit.fontMono : Kit.fontUi
                        font.pixelSize: root.hasData ? Appearance.font.pixelSize.normal : Appearance.font.pixelSize.small
                        font.weight: Font.Medium
                        color: card.ink ? Kit.ink : Kit.text
                        wrapMode: Text.Wrap
                    }
                    KitText {
                        Layout.fillWidth: true
                        visible: text.length > 0
                        text: root.hasData ? `Feels ${root.w.tempFeelsLike} · ${root.w.humidity} humidity` : "Set a city in Settings › Desktop to pin it"
                        font.family: card.ink ? Kit.fontMono : Kit.fontUi
                        font.pixelSize: Appearance.font.pixelSize.smaller
                        color: card.ink ? Kit.ink : Kit.subtext
                        elide: Text.ElideRight
                    }
                }
            }
            HomeRow {
                visible: root.hasData
                Layout.topMargin: 8
                icon: "air"; label: Translation.tr("Wind")
                value: root.hasData ? `${root.w.wind} ${root.w.windDir}` : ""
            }
            HomeRow {
                visible: root.hasData
                icon: "wb_twilight"; label: Translation.tr("Sun")
                value: root.hasData ? `${root.w.sunrise} – ${root.w.sunset}` : ""
            }
        }
    }
    Component {
        id: cookieLayout
        SkyShape { live: root.live }
    }

}
