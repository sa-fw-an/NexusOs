import QtQuick
import qs.modules.common
import qs.modules.common.widgets.surface
import qs.modules.ii.background.widgets.kit

// The one desktop card. Its size comes from the grid (WidgetRegistry.boxOf), never from its content.
//  flat: the Settings card (surface/Card.qml), 16 px margins, icon + title row.
//  ink:  title strip, 1 px ink border, 3 px hard shadow, 14 px margins.
// Hover shows one "more" button (the same menu as a right click).
Item {
    id: tile
    property string icon: ""
    property string title: ""
    property string trailing: ""
    property string level: ""            // "" hides the dot; "good" "warn" "bad" "off"
    property bool header: true           // flat only; ink always has its strip
    property bool interactive: true
    property Component body: null
    required property Look look
    signal menuRequested(real x, real y)

    readonly property bool strip: look.ink
    readonly property int pad: look.ink ? 14 : 16
    readonly property int headH: strip ? 24 : 20
    readonly property bool headed: strip || header

    // one entrance for every widget: fade and 8 px rise
    function enter() { enterAnim.restart(); }
    function pulse() {}
    transform: Translate { id: rise }
    ParallelAnimation {
        id: enterAnim
        NumberAnimation { target: tile; property: "opacity"; from: 0; to: 1; duration: Kit.med; easing.type: Easing.OutCubic }
        NumberAnimation { target: rise; property: "y"; from: 8; to: 0; duration: Kit.med; easing.type: Easing.OutCubic }
    }

    Rectangle { // ink: hard shadow, right and bottom
        visible: tile.look.ink
        x: 3; y: 3
        width: parent.width; height: parent.height
        color: Kit.ink
    }
    Card {
        visible: !tile.look.ink
        anchors.fill: parent
        color: Appearance.style.pixelCorners ? "transparent" : tile.look.surface
        border.color: tile.look.line
    }
    Rectangle {
        visible: tile.look.ink
        anchors.fill: parent
        color: tile.look.surface
        border.width: 1
        border.color: tile.look.line
    }
    Rectangle { // ink title strip
        visible: tile.strip
        width: parent.width
        height: tile.headH
        color: Kit.ink
    }

    HoverHandler { id: hover; enabled: tile.interactive }

    Item {
        id: head
        visible: tile.headed
        x: tile.strip ? 10 : tile.pad
        y: tile.strip ? 0 : tile.pad - 2
        width: tile.width - 2 * x
        height: tile.headH
        readonly property color fg: tile.strip ? Kit.paper : tile.look.fg
        KitIcon {
            id: glyph
            visible: !tile.strip
            anchors.verticalCenter: parent.verticalCenter
            text: tile.icon
            iconSize: 18
            color: tile.look.accent
        }
        KitText {
            id: name
            anchors.verticalCenter: parent.verticalCenter
            x: tile.strip ? 0 : 26
            width: Math.min(implicitWidth, parent.width - x - (dot.visible ? 14 : 0))
            text: tile.title
            elide: Text.ElideRight
            font.family: tile.look.font
            font.pixelSize: tile.strip ? tile.look.caption : tile.look.body
            font.weight: tile.strip ? Font.Bold : Font.Medium
            color: head.fg
        }
        KitText {
            anchors.verticalCenter: parent.verticalCenter
            anchors.right: dot.visible ? dot.left : parent.right
            anchors.rightMargin: dot.visible ? 6 : 0
            visible: !more.visible
            width: Math.max(0, Math.min(implicitWidth, parent.width - name.x - name.width - 12 - (dot.visible ? 14 : 0)))
            text: tile.trailing
            elide: Text.ElideRight
            font.family: tile.look.font
            font.pixelSize: tile.look.caption
            color: tile.strip ? Kit.paper : tile.look.sub
        }
        StateDot {
            id: dot
            visible: tile.level.length > 0 && !more.visible
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            level: tile.level || "off"
            skin: tile.strip ? "ink" : "cookie"
            line: tile.strip ? Kit.paper : Kit.ink
        }
    }
    TileButton {
        id: more
        z: 5
        visible: hover.hovered && tile.interactive
        look: tile.look
        inverted: tile.strip
        glyph: "more_horiz"
        size: tile.strip ? 22 : 26
        x: tile.width - width - (tile.strip ? 4 : 10)
        y: tile.strip ? 1 : tile.headed ? 11 : 8
        onActivated: tile.menuRequested(x + width / 2, y + height)
    }

    Loader {
        x: tile.pad
        y: (tile.strip ? tile.headH : 0) + (tile.headed && !tile.strip ? tile.pad + tile.headH + 4 : tile.strip ? 12 : tile.pad)
        width: tile.width - 2 * tile.pad
        height: tile.height - y - (tile.strip ? 12 : tile.pad)
        sourceComponent: tile.body
    }
}
