pragma ComponentBehavior: Bound
import QtQuick
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.shortcuts
import "guide.js" as Book

// One paragraph. Plain words are one text; with keys, code or bold words, all of them wrap together.
Item {
    id: root
    property var segs: []
    property var ring: null
    property color color: Appearance.colors.colOnLayer1
    property color strong: Appearance.colors.colOnLayer0
    readonly property bool mixed: Book.has(root.segs, ["key", "code", "bold"])
    readonly property bool tall: Book.has(root.segs, ["key", "code"])
    readonly property real lineHeight: root.tall ? Math.max(28, whole.font.pixelSize * 1.6) : whole.font.pixelSize * 1.45
    implicitHeight: root.mixed ? flow.implicitHeight : whole.implicitHeight
    Accessible.role: Accessible.StaticText
    Accessible.name: root.segs.map(s => s.t === "key" ? root.ring?.key(s.s)?.join("+") ?? s.s : s.s).join("") // the keys that are shown

    StyledText {
        id: whole
        visible: !root.mixed
        width: parent.width
        text: root.mixed ? "" : Book.plain(root.segs)
        textFormat: Text.PlainText
        shouldUseNumberFont: false
        font.variableAxes: ({})
        wrapMode: Text.Wrap
        lineHeight: 1.15
        color: root.color
    }
    TextMetrics { id: blank; font: whole.font; text: "a a" }
    TextMetrics { id: letters; font: whole.font; text: "aa" }

    Flow {
        id: flow
        visible: root.mixed
        width: parent.width
        Repeater {
            model: root.mixed ? Book.words(root.segs, root.ring) : []
            delegate: Row {
                id: word
                required property var modelData
                height: root.lineHeight
                rightPadding: word.modelData.gap ? blank.advanceWidth - letters.advanceWidth : 0
                Repeater {
                    model: word.modelData.parts
                    delegate: Loader {
                        id: part
                        required property var modelData
                        anchors.verticalCenter: parent?.verticalCenter
                        sourceComponent: part.modelData.t === "key" ? caps : part.modelData.t === "code" ? code : plain
                        Component {
                            id: plain
                            StyledText {
                                text: part.modelData.s
                                shouldUseNumberFont: false
                                font.variableAxes: ({})
                                font.weight: part.modelData.t === "bold" ? Font.DemiBold : Font.Normal
                                color: part.modelData.t === "bold" ? root.strong : root.color
                            }
                        }
                        Component {
                            id: caps
                            GuideCaps { combos: part.modelData.caps ? [part.modelData.caps] : [] }
                        }
                        Component {
                            id: code
                            GuideCode { text: part.modelData.s; ink: root.color }
                        }
                    }
                }
            }
        }
    }
}
