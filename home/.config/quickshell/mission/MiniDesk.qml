pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Widgets
import qs.themeicons

// live miniature of a desktop: its windows at their real place, scaled to the tile
Item {
    id: md
    required property var mission
    property int wsId: -1
    property var dm: null
    readonly property real s: width / ((dm?.width ?? 1920) / (dm?.scale ?? 1))
    Repeater {
        model: ScriptModel {
            values: md.mission.allClients.filter(c => c.workspace.id === md.wsId)
                                   .sort((a, b) => b.focusHistoryID - a.focusHistoryID).map(c => c.address)
        }
        delegate: Item {
            id: mw
            required property string modelData
            readonly property var cl: md.mission.byAddr[modelData]
            readonly property bool bar: !!cl && md.mission.hasBarFor(cl)
            visible: !!cl
            x: ((cl?.at[0] ?? 0) - (md.dm?.x ?? 0)) * md.s
            y: ((cl?.at[1] ?? 0) - (md.dm?.y ?? 0) - (bar ? md.mission.barH : 0)) * md.s
            z: 100 - (cl?.focusHistoryID ?? 0)
            width: (cl?.size[0] ?? 0) * md.s
            height: ((cl?.size[1] ?? 0) + (bar ? md.mission.barH : 0)) * md.s
            // a window that just arrived grows in (it flew here from the spread)
            scale: 1
            Component.onCompleted: if (md.mission.p > 0.9) arrive.restart()
            Anim { id: arrive; target: mw; property: "scale"; from: 0.6; to: 1; type: Anim.StandardSmall; baseDuration: 240 }
            Rectangle { anchors.fill: parent; radius: 2; color: md.mission.colCardBg }
            Rectangle { visible: mw.bar; width: parent.width; height: md.mission.barH * md.s; color: md.mission.colBar }
            // the card's cached thumbnail when there is one, else a single capture per open
            // (no recordings and no re-capture timers in the strip)
            Image {
                id: miniThumb
                anchors.fill: parent
                anchors.topMargin: mw.bar ? md.mission.barH * md.s : 0
                readonly property var res: { md.mission.thumbsRev; return md.mission.thumbs[mw.modelData] ?? null; }
                source: res ? res.url : ""
                visible: status === Image.Ready
                cache: false
            }
            WindowShot {
                id: miniShot
                anchors.fill: parent
                anchors.topMargin: mw.bar ? md.mission.barH * md.s : 0
                window: md.mission.shown && md.mission.mode === "mc" && !miniThumb.res ? md.mission.toplevelFor(mw.modelData) : null
            }
            IconImage {
                anchors.centerIn: parent
                implicitSize: Math.min(parent.width, parent.height) * 0.5
                visible: !miniShot.hasContent && !miniThumb.visible
                source: ThemeIcons.path(DesktopEntries.heuristicLookup(mw.cl?.class ?? "")?.icon || "application-x-executable")
            }
        }
    }
}
