pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Effects
import qs.wall

// wallpaper backdrop of one screen: sharp at p = 0 (matches the desktop, covers the real windows below
// the bar), blurred + dimmed when spread
Item {
    id: bd
    required property var mission
    property WallHold wall: null
    property var m: null
    property int ws: 1
    property real pc: 0
    readonly property int reservedTop: m?.reserved?.[1] ?? 0
    // same geometry as the shell's Background.qml: scale-to-cover x parallax zoom,
    // offset by the workspace fraction (centered when workspace parallax is off)
    Item {
        id: geo
        readonly property real natW: bd.wall?.natW ?? 1
        readonly property real natH: bd.wall?.natH ?? 1
        readonly property real sc: Math.max(bd.width / natW, bd.height / natH) * bd.mission.parallaxZoom
        readonly property real gw: natW * sc
        readonly property real gh: natH * sc
        readonly property int lastWs: {
            const ids = bd.mission.allClients.filter(c => c.monitor === (bd.m?.id ?? 0)).map(c => c.workspace.id);
            return ids.length ? Math.max(...ids) : 10;
        }
        readonly property int totalWs: Math.ceil(lastWs / bd.mission.wsChunk) * bd.mission.wsChunk
        readonly property real frac: totalWs <= 1 ? 0.5 : Math.max(0, Math.min(1, (bd.ws - 1) / (totalWs - 1)))
        readonly property real fx: bd.mission.parallaxWs && !bd.mission.parallaxVertical ? frac : 0.5
        readonly property real fy: bd.mission.parallaxWs && bd.mission.parallaxVertical ? frac : 0.5
        readonly property real gx: gw > bd.width ? -(gw - bd.width) * fx : (bd.width - gw) / 2
        readonly property real gy: gh > bd.height ? -(gh - bd.height) * fy : (bd.height - gh) / 2
    }
    // below the reserved bar area: covers the real windows. It fades in over the first part of the spread (and out at
    // the end of the close), so the desktop clock and the dock fade with the motion instead of blinking off
    readonly property real cover: Math.min(1, bd.pc / 0.2)
    Item {
        y: bd.reservedTop; width: parent.width; height: parent.height - y
        clip: true
        opacity: bd.cover
        visible: bd.pc < 1
        ShaderEffect {
            x: geo.gx; y: geo.gy - bd.reservedTop; width: geo.gw; height: geo.gh
            property var source: bd.wall?.texture ?? null
            visible: bd.wall?.ready ?? false
        }
    }
    // the real top bar stays visible at p=0 and gets covered as we spread
    Item {
        width: parent.width; height: bd.reservedTop
        clip: true
        opacity: bd.pc
        visible: bd.pc > 0 && bd.pc < 1
        ShaderEffect {
            x: geo.gx; y: geo.gy; width: geo.gw; height: geo.gh
            property var source: bd.wall?.texture ?? null
            visible: bd.wall?.ready ?? false
        }
    }
    Rectangle { y: bd.reservedTop; width: parent.width; height: parent.height - y; color: bd.mission.colSurface; opacity: bd.cover; visible: !(bd.wall?.ready ?? false) }
    // blurred copy, rendered once into a cached layer, faded in by opacity only
    Item {
        anchors.fill: parent
        opacity: bd.mission.warmed ? bd.pc : 1   // drawn once while warming up (the whole surface is next to invisible then)
        visible: opacity > 0
        layer.enabled: true
        Image {
            id: wallSmall
            x: geo.gx; y: geo.gy; width: geo.gw; height: geo.gh
            autoTransform: true // a photo held upright, as on the desktop
            source: bd.mission.wallpaper
            sourceSize.width: 480
            visible: false
        }
        MultiEffect {
            x: geo.gx; y: geo.gy; width: geo.gw; height: geo.gh
            source: wallSmall
            blurEnabled: true
            blur: 1.0
            blurMax: 48
            autoPaddingEnabled: false
            brightness: -0.12
            saturation: 0.1
        }
    }
    Rectangle { anchors.fill: parent; color: bd.mission.colShadow; opacity: 0.18 * bd.pc }
}
