pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import qs.services
import qs.modules.common
import qs.modules.common.functions
import qs.modules.common.motion
import qs.modules.common.widgets

/**
 * Floating windows and the four tiling styles, each with a small drawing that shows a window being added while the
 * pointer or the keyboard is on it. `current`: float, auto, main, scroll or one (hypr/custom/tiling.lua).
 */
RowLayout {
    id: root
    property string current: "float"
    signal picked(string id)
    spacing: Appearance.spacing.s

    // three windows as [x, y, width, height, opacity] in parts of the screen: at rest, and before the last one came
    readonly property var modes: [
        { id: "float", label: Translation.tr("Floating"),
          rest: [[0.04, 0.08, 0.5, 0.56, 1], [0.42, 0.2, 0.52, 0.52, 1], [0.2, 0.4, 0.5, 0.54, 1]],
          before: [[0.04, 0.08, 0.5, 0.56, 1], [0.42, 0.2, 0.52, 0.52, 1], [0.3, 0.5, 0.3, 0.34, 0]] },
        { id: "auto", label: Translation.tr("Automatic"),
          rest: [[0, 0, 0.5, 1, 1], [0.5, 0, 0.5, 0.5, 1], [0.5, 0.5, 0.5, 0.5, 1]],
          before: [[0, 0, 0.5, 1, 1], [0.5, 0, 0.5, 1, 1], [0.6, 0.7, 0.3, 0.3, 0]] },
        { id: "main", label: Translation.tr("Main and side"),
          rest: [[0, 0, 0.64, 1, 1], [0.64, 0, 0.36, 0.5, 1], [0.64, 0.5, 0.36, 0.5, 1]],
          before: [[0, 0, 0.64, 1, 1], [0.64, 0, 0.36, 1, 1], [0.7, 0.7, 0.24, 0.3, 0]] },
        { id: "scroll", label: Translation.tr("Scrolling"),
          rest: [[-0.3, 0, 0.5, 1, 1], [0.2, 0, 0.5, 1, 1], [0.7, 0, 0.5, 1, 1]],
          before: [[0.2, 0, 0.5, 1, 1], [0.7, 0, 0.5, 1, 1], [1.2, 0, 0.5, 1, 1]] },
        { id: "one", label: Translation.tr("One at a time"),
          rest: [[-1, 0, 1, 1, 0], [-1, 0, 1, 1, 0], [0, 0, 1, 1, 1]],
          before: [[-1, 0, 1, 1, 0], [0, 0, 1, 1, 1], [1, 0, 1, 1, 0]] }
    ]

    Repeater {
        model: root.modes
        delegate: Rectangle {
            id: tile
            required property var modelData
            readonly property bool chosen: root.current === tile.modelData.id
            readonly property bool lit: mouse.containsMouse || tile.activeFocus
            readonly property color fg: tile.chosen ? Appearance.colors.colOnSelected : Appearance.colors.colOnLayer1
            property bool early: false
            onLitChanged: if (!tile.lit) tile.early = false

            Layout.fillWidth: true
            Layout.preferredWidth: 100
            implicitHeight: 100
            radius: Appearance.rounding.verysmall
            color: tile.chosen ? Appearance.colors.colSelected
                : mouse.pressed ? ColorUtils.over(Appearance.colors.colLayer1, Appearance.colors.colLayer1Active)
                : tile.lit ? ColorUtils.over(Appearance.colors.colLayer1, Appearance.colors.colLayer1Hover) : Appearance.colors.colLayer1
            border.width: tile.activeFocus ? 2 : 1
            border.color: tile.activeFocus ? Appearance.colors.colFocus
                : tile.chosen ? Qt.alpha(Appearance.colors.colPrimary, 0.55) : Qt.alpha(Appearance.colors.colOutlineVariant, 0.7)
            Behavior on color { CAnim { baseDuration: Appearance.animation.motion.fastEffects } }

            activeFocusOnTab: true
            Keys.onSpacePressed: root.picked(tile.modelData.id)
            Keys.onReturnPressed: root.picked(tile.modelData.id)
            Keys.onEnterPressed: root.picked(tile.modelData.id)
            Accessible.role: Accessible.RadioButton
            Accessible.name: tile.modelData.label
            Accessible.checked: tile.chosen
            Accessible.onPressAction: root.picked(tile.modelData.id)

            Timer {
                interval: 750
                repeat: true
                triggeredOnStart: true
                running: tile.lit && tile.visible && (tile.Window.window?.visible ?? false) && !Appearance.reduceMotion
                onTriggered: tile.early = !tile.early
            }

            ColumnLayout {
                anchors.fill: parent
                anchors.margins: Appearance.spacing.s
                spacing: Appearance.spacing.xs

                Rectangle { // the screen
                    id: screen
                    Layout.alignment: Qt.AlignHCenter
                    Layout.topMargin: Appearance.spacing.xs
                    implicitWidth: 72
                    implicitHeight: 44
                    radius: 5
                    clip: true
                    color: Qt.alpha(tile.fg, 0.08)
                    Repeater {
                        model: 3
                        Rectangle {
                            required property int index
                            readonly property var at: (tile.early ? tile.modelData.before : tile.modelData.rest)[index]
                            x: at[0] * screen.width + 1.5
                            y: at[1] * screen.height + 1.5
                            width: at[2] * screen.width - 3
                            height: at[3] * screen.height - 3
                            opacity: at[4]
                            radius: 3
                            color: ColorUtils.mix(tile.color, tile.fg, index === 2 ? 0.35 : 0.7)
                            border.width: 1
                            border.color: Qt.alpha(tile.fg, 0.8)
                            Behavior on x { Anim { type: Anim.DefaultSpatial } }
                            Behavior on y { Anim { type: Anim.DefaultSpatial } }
                            Behavior on width { Anim { type: Anim.DefaultSpatial } }
                            Behavior on height { Anim { type: Anim.DefaultSpatial } }
                            Behavior on opacity { Anim { type: Anim.FastEffects } }
                        }
                    }
                }
                Item { Layout.fillHeight: true }
                StyledText {
                    Layout.fillWidth: true
                    horizontalAlignment: Text.AlignHCenter
                    text: tile.modelData.label
                    wrapMode: Text.Wrap // large text, long languages
                    maximumLineCount: 2
                    elide: Text.ElideRight
                    font.pixelSize: Appearance.font.pixelSize.smallie
                    font.weight: tile.chosen ? Font.Medium : Font.Normal
                    color: tile.fg
                }
            }
            MouseArea {
                id: mouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: root.picked(tile.modelData.id)
            }
        }
    }
}
