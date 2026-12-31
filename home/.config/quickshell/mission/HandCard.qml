pragma ComponentBehavior: Bound

import QtQuick

// The window in the hand, on a screen it is dragged over. Every screen is a surface of its own and the card belongs to the
// one the drag began on, which cuts it off at the edge: this one goes on drawing it, at the same place and size.
Item {
    id: hc
    required property var mission
    required property var hand        // the WindowCard or MinCard that is dragged
    required property var m           // this screen
    readonly property var cl: hc.mission.byAddr[hand.addr] ?? ({ at: [0, 0], size: [1, 1], title: "", class: "", fullscreen: 0 })
    readonly property real k: hand.handW / picture.width
    x: (hc.mission.mon?.x ?? 0) + hand.handX - (m?.x ?? 0)
    y: (hc.mission.mon?.y ?? 0) + hand.handY - (m?.y ?? 0)
    width: hand.handW
    height: picture.height * k
    Rectangle { // the ring of a card in the hand
        anchors.fill: parent; anchors.margins: -5
        radius: picture.corner * hc.k + 5
        color: "transparent"
        border.width: 3; border.color: hc.mission.colPrimary
    }
    WindowPicture {
        id: picture
        mission: hc.mission; addr: hc.hand.addr; cl: hc.cl; hasBar: hc.hand.hasBar; corner: hc.mission.winRadius
        scale: hc.k
        window: hc.mission.toplevelFor(hc.hand.addr)
    }
}
