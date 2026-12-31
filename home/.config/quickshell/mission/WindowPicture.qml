pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Widgets
import qs.themeicons

// A window as it looks, with its title bar, in its real size: whoever shows it sets `scale`. One picture, no recording.
// Until that has come: the small picture kept from before, else the icon of the app.
Item {
    id: pic
    required property var mission
    required property string addr
    required property var cl
    required property bool hasBar
    property real corner: 0
    property alias window: shot.window
    width: Math.max(1, cl.size[0]); height: cl.size[1] + (hasBar ? pic.mission.barH : 0)
    transformOrigin: Item.TopLeft
    ClippingRectangle {
        anchors.fill: parent
        radius: pic.corner
        color: pic.mission.colCardBg
        FakeBar { mission: pic.mission; visible: pic.hasBar; width: parent.width; title: pic.cl.title; big: (pic.cl.fullscreen & 1) === 1 }
        Item {
            y: pic.hasBar ? pic.mission.barH : 0
            width: pic.width; height: pic.cl.size[1]
            Image {
                id: kept
                anchors.fill: parent
                readonly property var res: { pic.mission.thumbsRev; return pic.mission.thumbs[pic.addr] ?? null; }
                source: res ? res.url : ""
                visible: !!res && status === Image.Ready && !shot.hasContent
                cache: false
            }
            IconImage {
                anchors.centerIn: parent
                implicitSize: Math.min(parent.width, parent.height) * 0.28
                visible: !shot.hasContent && !kept.visible
                source: ThemeIcons.path(DesktopEntries.heuristicLookup(pic.cl.class ?? "")?.icon || "application-x-executable")
            }
            WindowShot { id: shot; anchors.fill: parent }
        }
    }
}
