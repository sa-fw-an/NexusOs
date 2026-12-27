// From end4-pC (https://github.com/pctrade/end4-pC, GPL-3.0), modules/ii/background/widgets/clock/PixelClock.qml
import QtQuick
import qs.services
import qs.modules.common
import qs.modules.common.effects
import qs.modules.common.functions

// Four heavy digits that overlap, each cut free from the next one by a thin gap. m: in a row, s: two rows
Item {
    id: root
    property string size: "m"
    property bool live: true
    property bool preview: false
    readonly property bool tall: root.size === "s"
    readonly property var parts: DateTime.time.split(/[: ]/)
    readonly property string digits: `${(root.parts[0] ?? "").padStart(2, "0")}${root.parts[1] ?? ""}`
    readonly property color soft: ColorUtils.mix(root.bold, Appearance.colors.colPrimaryContainer, 0.3)
    readonly property color bold: Appearance.colors.colPrimary
    readonly property real gap: root.tall ? width * 0.026 : height * 0.03
    readonly property real tileW: root.tall ? width * 0.66 : width * 0.327
    readonly property real tileH: root.tall ? height * 0.66 : height * 0.9
    readonly property var spots: root.tall ? [[0, -0.07], [0.33, -0.07], [0, 0.41], [0.33, 0.41]] : [[0, 0.05], [0.163, 0.05], [0.5, 0.05], [0.653, 0.05]]
    readonly property var ring: {
        const out = [{ x: 0, y: 0 }];
        for (let i = 0; i < 16; i++) out.push({ x: Math.cos(i / 8 * Math.PI) * root.gap, y: Math.sin(i / 8 * Math.PI) * root.gap });
        return out;
    }

    component Glyph: Text {
        property int place: 0
        x: root.spots[place][0] * root.width
        y: root.spots[place][1] * root.height
        width: root.tileW
        height: root.tileH
        text: root.digits[place] ?? ""
        renderType: Text.CurveRendering
        font { family: "Google Sans Flex"; weight: 1000; pixelSize: root.tall ? root.height * 0.62 : root.height * 0.85; variableAxes: ({ "wght": 1000 }) }
        horizontalAlignment: Text.AlignHCenter
        verticalAlignment: Text.AlignVCenter
    }

    DropShadow {
        anchors.fill: stage
        source: stage
        color: Appearance.colors.colShadow
        radius: 8
        samples: 16
        horizontalOffset: 3
        verticalOffset: 4
        cached: true
    }
    Item {
        id: stage
        anchors.fill: parent
        layer.enabled: true
        visible: false
        Repeater {
            model: 4
            Item {
                id: digit
                required property int index
                anchors.fill: parent
                Item {
                    id: face
                    anchors.fill: parent
                    visible: false
                    layer.enabled: true
                    Glyph { place: digit.index; color: digit.index === 0 || digit.index === 3 ? root.soft : root.bold }
                }
                Item {
                    id: punch
                    anchors.fill: parent
                    visible: false
                    layer.enabled: true
                    Repeater {
                        model: 3 - digit.index
                        Item {
                            id: later
                            required property int index
                            Repeater {
                                model: root.ring
                                Item {
                                    required property var modelData
                                    x: modelData.x
                                    y: modelData.y
                                    Glyph { place: digit.index + 1 + later.index; color: "black" }
                                }
                            }
                        }
                    }
                }
                OpacityMask { anchors.fill: parent; source: face; maskSource: punch; invert: true }
            }
        }
        Column {
            visible: !root.tall
            x: root.width * 0.495 - width / 2
            y: root.height * 0.5 - height / 2
            spacing: root.height * 0.04
            Repeater { model: 2; Rectangle { width: root.height * 0.2; height: width; radius: width / 2; color: Appearance.colors.colTertiary } }
        }
    }
}
