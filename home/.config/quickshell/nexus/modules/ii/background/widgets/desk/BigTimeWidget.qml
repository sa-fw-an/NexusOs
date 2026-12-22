import QtQuick
import QtQuick.Layouts
import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.ii.background.widgets
import qs.modules.ii.background.widgets.kit
import qs.modules.ii.background.widgets.desk.shapes

// Big Time: hours stacked over minutes, each digit morphs on its own; date in a cookie bubble.
// Follows the OS time format (time.format: 12 h when it contains "AP"/"ap").
DeskWidget {
    id: root

    readonly property date now: DateTime.clock.date
    readonly property string fmt: Config.options?.time.format ?? "hh:mm"
    readonly property bool twelve: fmt.toLowerCase().includes("ap")
    readonly property string hh: {
        let h = now.getHours();
        if (twelve) { h = h % 12; if (h === 0) h = 12; }
        return (!twelve && h < 10 ? "0" : "") + h; // pad only in 24-hour mode ("3", not "03")
    }
    readonly property string mm: Qt.formatTime(now, "mm")
    readonly property string ampm: twelve ? (now.getHours() < 12 ? "AM" : "PM") : ""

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
            title: Translation.tr("Time")
            showHeader: false
            contentWidth: 276

            ColumnLayout {
                Layout.alignment: Qt.AlignHCenter
                spacing: -18
                function enterAt(i) { hours.enterAt(i); mins.enterAt(i + 1); }
                BigDigits { id: hours; ink: card.ink; text: root.hh; tint: card.ink ? Kit.ink : Kit.text }
                BigDigits { id: mins; ink: card.ink; text: root.mm; tint: card.ink ? Kit.ink : Kit.accent("primary") }
            }

            // date chip: dropped when the Today widget already shows the date
            RowLayout {
                visible: !WidgetRegistry.hasType("today")
                Layout.alignment: Qt.AlignHCenter
                Layout.topMargin: 10
                spacing: 8
                property string skin: "cookie"
                ShapeIcon { // day bubble
                    visible: !card.ink
                    shape: MaterialShape.Shape.Cookie9Sided
                    role: "secondary"
                    padding: 0
                    implicitSize: 40
                    icon: ""
                    KitText {
                        anchors.centerIn: parent
                        text: Qt.formatDate(root.now, "d")
                        font.family: Kit.fontNum
                        font.pixelSize: Appearance.font.pixelSize.large
                        font.weight: Font.DemiBold
                        color: Kit.onContainer("secondary")
                    }
                }
                Rectangle { // weekday pill
                    implicitHeight: card.ink ? 26 : 32
                    implicitWidth: pillText.implicitWidth + 24
                    radius: card.ink ? 0 : height / 2
                    color: card.ink ? Kit.ink : Kit.well
                    KitText {
                        id: pillText
                        anchors.centerIn: parent
                        text: card.ink ? Qt.formatDate(root.now, "ddd d MMM").toLowerCase() : Qt.formatDate(root.now, "dddd · MMMM")
                        font.family: card.ink ? Kit.fontMono : Kit.fontUi
                        font.pixelSize: Appearance.font.pixelSize.smallie
                        font.weight: Font.Medium
                        color: card.ink ? Kit.paper : Kit.text
                    }
                }
            }
        }
    }
    Component {
        id: cookieLayout
        BigTimeShape { live: root.live }
    }

}
