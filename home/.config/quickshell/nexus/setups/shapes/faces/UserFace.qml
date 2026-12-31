// From end4-pC (https://github.com/pctrade/end4-pC, GPL-3.0), modules/ii/background/widgets/usercard/UserCardWidget.qml
import QtQuick
import QtQuick.Layouts
import Quickshell
import qs
import qs.services
import qs.modules.common
import qs.modules.common.effects
import qs.modules.common.functions
import qs.modules.common.widgets

// s: the picture, m: a greeting, l: over the blurred wallpaper with lock, settings and power
Item {
    id: root
    property string size: "l"
    property bool live: true
    property bool preview: false
    readonly property color ink: Appearance.colors.colOnPrimaryContainer
    readonly property string greeting: DateTime.hours < 5 ? Translation.tr("Good night") : DateTime.hours < 12 ? Translation.tr("Good morning") : DateTime.hours < 18 ? Translation.tr("Good afternoon") : Translation.tr("Good evening")
    readonly property string weather: {
        switch (Weather.condition.kind) {
        case "rain": return Translation.tr("Raining, take an umbrella");
        case "snow": return Translation.tr("Snowing outside");
        case "thunder": return Translation.tr("A thunderstorm is around");
        case "fog": return Translation.tr("Foggy outside");
        case "cloud": return Translation.tr("A bit cloudy today");
        case "partly": return Translation.tr("Sun and clouds today");
        default: return Weather.isNight ? Translation.tr("A clear night") : Translation.tr("A clear day");
        }
    }
    component Word: StyledText { shouldUseNumberFont: false; color: root.ink; elide: Text.ElideRight }

    Uses { service: Weather; active: root.live && !root.preview && root.size === "l" }

    Loader {
        anchors.fill: parent
        sourceComponent: root.size === "s" ? portrait : root.size === "m" ? hello : full
    }
    Component { id: portrait; Avatar { radius: Appearance.rounding.verylarge } }
    Component {
        id: hello
        Card {
            RowLayout {
                anchors { fill: parent; margins: 12; rightMargin: 16 }
                spacing: 16
                Avatar { Layout.fillHeight: true; Layout.preferredWidth: height; radius: Appearance.rounding.verylarge - 6 }
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 4
                    Word { Layout.fillWidth: true; text: Translation.tr("Hi, %1!").arg(Account.firstName); font.pixelSize: Appearance.cardPx(20); font.weight: Font.Bold }
                    Word { Layout.fillWidth: true; text: root.greeting; font.pixelSize: Appearance.cardPx(16); opacity: 0.9 }
                    Word { Layout.fillWidth: true; text: DateTime.calendarLocale.toString(DateTime.now, "dddd d MMM"); fontSizeMode: Text.HorizontalFit; minimumPixelSize: 14; font.pixelSize: Appearance.cardPx(14); opacity: 0.9 }
                }
            }
        }
    }
    Component {
        id: full
        Item {
            StyledRectangularShadow { target: outline }
            Rectangle { id: outline; anchors.fill: parent; radius: Appearance.rounding.verylarge; color: Appearance.colors.colSecondaryContainer; layer.enabled: true }
            Masked {
                anchors.fill: parent
                visible: wall.seen
                mask: outline
                Image {
                    id: wall
                    property bool seen: false
                    retainWhileLoading: true
                    onStatusChanged: if (status === Image.Ready) seen = true
                    visible: false
                    anchors.fill: parent
                    autoTransform: true // a photo held upright, as on the desktop
                    source: FileUtils.fileUrl(/\.(mp4|webm|mkv|avi|mov)$/i.test(Config.options.background.wallpaperPath) ? Config.options.background.thumbnailPath : Config.options.background.wallpaperPath)
                    sourceSize: Qt.size(root.width / 2, root.height / 2)
                    fillMode: Image.PreserveAspectCrop
                    asynchronous: true
                }
                GaussianBlur { anchors.fill: parent; source: wall; radius: 24; samples: 49; cached: true }
                Rectangle { anchors.fill: parent; color: Qt.alpha(Appearance.m3colors.m3scrim, 0.1) }
            }
            Rectangle {
                id: box
                anchors { left: parent.left; right: parent.right; bottom: parent.bottom; margins: 18 }
                height: 150
                radius: Appearance.rounding.large
                color: Appearance.colors.colPrimaryContainer
                Column {
                    anchors { left: portraitHere.right; right: parent.right; leftMargin: 14; rightMargin: 14; top: parent.top; topMargin: 8 }
                    Word { width: parent.width; text: Account.host ? `${Account.user}@${Account.host}` : Account.user; font.pixelSize: Appearance.cardPx(16); font.weight: Font.DemiBold }
                    Word { width: parent.width; text: Translation.tr("Up • %1").arg(DateTime.uptime); font.pixelSize: Appearance.cardPx(13); opacity: 0.9 }
                }
                Avatar { id: portraitHere; x: 14; y: -36; width: 78; height: 78; border: 4; borderColor: Appearance.colors.colPrimaryContainer }
                Row {
                    x: 16
                    y: 56
                    spacing: 8
                    MaterialSymbol { anchors.verticalCenter: parent.verticalCenter; text: Weather.hasData ? Weather.condition.icon : "waving_hand"; iconSize: 19; color: root.ink }
                    Word { width: box.width - 32 - 27; text: Weather.hasData ? root.weather : root.greeting; font.pixelSize: Appearance.cardPx(15) }
                }
                RowLayout {
                    anchors { left: parent.left; right: parent.right; bottom: parent.bottom; margins: 14 }
                    spacing: 8
                    RippleButton {
                        Layout.fillWidth: true
                        implicitHeight: 42
                        buttonRadius: 21
                        colBackground: root.ink
                        colBackgroundHover: ColorUtils.mix(root.ink, Appearance.colors.colPrimaryContainer, 0.88)
                        colRipple: ColorUtils.mix(root.ink, Appearance.colors.colPrimaryContainer, 0.75)
                        Accessible.name: Translation.tr("Lock")
                        onClicked: Session.lock()
                        contentItem: Item {
                            Row {
                                anchors.centerIn: parent
                                spacing: 6
                                MaterialSymbol { anchors.verticalCenter: parent.verticalCenter; text: "lock"; iconSize: 18; color: Appearance.colors.colPrimaryContainer }
                                Word { anchors.verticalCenter: parent.verticalCenter; text: Translation.tr("Lock"); font.pixelSize: Appearance.cardPx(15); font.weight: Font.DemiBold; color: Appearance.colors.colPrimaryContainer }
                            }
                        }
                    }
                    Repeater {
                        model: [{ icon: "settings", name: Translation.tr("Settings") }, { icon: "power_settings_new", name: Translation.tr("Power") }]
                        RippleButton {
                            id: round
                            required property var modelData
                            required property int index
                            implicitWidth: 42
                            implicitHeight: 42
                            buttonRadius: 21
                            colBackgroundHover: Appearance.colors.colPrimaryContainerHover
                            colRipple: Appearance.colors.colPrimaryContainerActive
                            Accessible.name: modelData.name
                            onClicked: if (index === 0) Quickshell.execDetached([Quickshell.shellPath("scripts/settings/open.sh")]); else GlobalStates.sessionOpen = true;
                            contentItem: MaterialSymbol { horizontalAlignment: Text.AlignHCenter; text: round.modelData.icon; iconSize: 20; color: root.ink }
                            Rectangle { anchors.fill: parent; radius: 21; color: "transparent"; border.width: 1; border.color: Qt.alpha(root.ink, 0.8) }
                        }
                    }
                }
            }
        }
    }
}
