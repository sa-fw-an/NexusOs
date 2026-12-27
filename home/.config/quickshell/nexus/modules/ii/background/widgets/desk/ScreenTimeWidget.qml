pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.ii.background.widgets.kit
import qs.modules.ii.background.widgets.tile
import qs.modules.ii.background.widgets.desk.shapes

// Screen time. S: today and the first app; M: today and its hours; L: hours and the first four apps.
DeskWidget {
    id: root
    type: "screenTime"
    icon: "hourglass"
    title: Translation.tr("Screen time")

    readonly property bool sample: preview && !ScreenTime.enabled // the store shows what it looks like
    readonly property bool on: ScreenTime.enabled || sample
    // read again with every change of the count, but only while the widget is seen
    property var usage: ({ mode: "day", current: true, total: 0, previous: -1, bars: new Array(24).fill(0), apps: [] })
    function readAgain() {
        if (!root.live) return;
        const r = ScreenTime.report("day", "");
        if (root.sample) {
            r.bars = [0, 0, 0, 0, 0, 0, 0, 600, 2100, 3000, 2700, 1500, 600, 1800, 2700, 1200, 0, 0, 900, 1800, 1200, 0, 0, 0];
            r.total = r.bars.reduce((a, b) => a + b, 0);
            r.previous = -1;
        }
        root.usage = r;
    }
    onLiveChanged: readAgain()
    Connections {
        target: ScreenTime
        enabled: root.live
        function onRevisionChanged() { root.readAgain(); }
        function onTodayChanged() { root.readAgain(); }
    }
    readonly property int minutes: Math.floor(usage.total / 60)
    readonly property string hint: !on ? Translation.tr("Off. Turn it on in Settings.") : usage.total < 60 ? Translation.tr("Just started") : ""
    function openPage() { Quickshell.execDetached(["qs", "-c", "nexus", "ipc", "call", "settings", "open", "screentime"]); }

    cookie: Component {
        ScreenTimeShape { usage: root.usage; on: root.on }
    }
    body: Component {
        Item {
            id: b
            readonly property int side: root.small ? width : 124
            Item { // today
                width: b.side
                height: root.large ? 60 : parent.height
                Row {
                    id: sum
                    visible: root.on
                    spacing: 6
                    TileValue { visible: root.minutes >= 60; look: root.look; size: 30; value: `${Math.floor(root.minutes / 60)}`; unit: Translation.tr("h") }
                    TileValue { look: root.look; size: 30; value: `${root.minutes % 60}`; unit: Translation.tr("min") }
                }
                KitText {
                    visible: text !== ""
                    y: root.on ? (root.large ? 40 : 44) : 0
                    width: root.large ? b.width : parent.width
                    wrapMode: Text.Wrap
                    maximumLineCount: root.large ? 1 : 3
                    elide: Text.ElideRight
                    text: root.hint || (root.small ? "" : root.large ? ScreenTime.compareText(root.usage) : root.usage.previous >= 0 ? ScreenTime.compareText(root.usage) : Translation.tr("Today"))
                    font.family: root.look.font
                    font.pixelSize: root.on ? root.look.caption : root.look.body
                    color: root.look.sub
                }
                Row { // the first app
                    visible: root.small && root.hint === "" && root.usage.apps.length > 0
                    anchors.bottom: parent.bottom
                    spacing: 8
                    UsageIcon {
                        implicitSize: 20
                        app: parent.visible ? root.usage.apps[0].app : ""
                    }
                    KitText {
                        anchors.verticalCenter: parent.verticalCenter
                        width: b.side - 28
                        elide: Text.ElideRight
                        text: parent.visible ? ScreenTime.nameOf(root.usage.apps[0].app) : ""
                        font.family: root.look.font
                        font.pixelSize: root.look.body
                        color: root.look.fg
                    }
                }
            }
            TileButton {
                visible: !root.on && !root.preview
                anchors { right: parent.right; bottom: parent.bottom }
                look: root.look
                glyph: "settings"
                onActivated: root.openPage()
            }
            UsageBars {
                visible: root.on && !root.small
                interactive: false
                lines: false
                x: root.large ? 0 : b.side + 16
                y: root.large ? 68 : 0
                width: b.width - x
                height: root.large ? 84 : b.height
                gap: 2
                barRadius: root.look.ink ? 0 : 3
                barColor: root.look.accent
                lineColor: root.look.track
                textColor: root.look.sub
                fontFamily: root.look.font
                values: root.usage.bars
                ceiling: ScreenTime.ceiling(Math.max(...root.usage.bars), false)
                labels: root.usage.bars.map((v, i) => i % (root.large || !ScreenTime.twelve ? 6 : 12) === 0 ? ScreenTime.hourText(i) : "")
                Rectangle { y: parent.plotHeight; width: parent.width; height: 1; color: root.look.track }
            }
            Column {
                visible: root.on && root.large
                y: 164
                width: parent.width
                Repeater {
                    model: root.on && root.large ? root.usage.apps.slice(0, Math.floor((b.height - 164) / 28)) : []
                    Item {
                        id: line
                        required property var modelData
                        width: parent.width
                        height: 28
                        UsageIcon {
                            anchors.verticalCenter: parent.verticalCenter
                            implicitSize: 20
                            app: line.modelData.app
                        }
                        TileRow {
                            x: 28
                            width: parent.width - x
                            height: parent.height
                            look: root.look
                            label: ScreenTime.nameOf(line.modelData.app)
                            value: ScreenTime.duration(line.modelData.seconds)
                        }
                    }
                }
            }
        }
    }
}
