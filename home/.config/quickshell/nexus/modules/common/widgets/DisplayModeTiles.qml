pragma ComponentBehavior: Bound
import qs.modules.common.motion
import qs.modules.common.functions
import QtQuick
import QtQuick.Layouts
import qs.services
import qs.modules.common
import qs.modules.common.widgets.states

/**
 * The four display modes (Laptop screen only / Duplicate / Extend / Second screen only) as tiles
 * with a small two-screen diagram each. State and actions come from the DisplayMode service;
 * used by the SUPER+P panel and Settings → Displays.
 *   selectedIndex: keyboard / hover selection (-1 = none); the current mode is always marked.
 *   activated(id): a tile was clicked (not emitted for disabled tiles); hovered(index): pointer entered one (-1 = left).
 */
Item {
    id: root
    property int selectedIndex: -1
    property bool hoverSelects: true
    property real tileWidth: 132
    property real tileHeight: 116
    property real spacing: Appearance.spacing.s
    property color tileColor: "transparent"
    property color tileHoverColor: Appearance.colors.colLayer1Hover
    signal activated(string id)
    signal hovered(int index)

    implicitWidth: row.implicitWidth
    implicitHeight: row.implicitHeight

    RowLayout {
        id: row
        anchors.fill: parent
        spacing: root.spacing

        Repeater {
            model: DisplayMode.modes
            delegate: Rectangle {
                id: tile
                required property var modelData
                required property int index
                readonly property string reason: DisplayMode.disabledReason(modelData.id)
                readonly property bool disabled: reason !== "" || DisplayMode.confirming
                readonly property bool isCurrent: DisplayMode.current === modelData.id && DisplayMode.loaded
                readonly property bool isPending: DisplayMode.pendingMode === modelData.id
                readonly property bool selected: root.selectedIndex === index
                readonly property bool marked: isPending || (isCurrent && !DisplayMode.confirming)

                // Super+P moves its own selection with the arrows; on a page each tile is a Tab stop
                activeFocusOnTab: root.selectedIndex < 0 && !tile.disabled
                Keys.onPressed: event => {
                    if (![Qt.Key_Space, Qt.Key_Return, Qt.Key_Enter].includes(event.key) || !tile.activeFocus) return;
                    if (!event.isAutoRepeat && !tile.disabled) root.activated(tile.modelData.id);
                    event.accepted = true;
                }
                Accessible.role: Accessible.RadioButton
                Accessible.name: Translation.tr(tile.modelData.label)
                Accessible.description: tile.reason
                Accessible.checkable: true
                Accessible.checked: tile.isCurrent
                Accessible.onPressAction: if (!tile.disabled) root.activated(tile.modelData.id)
                FocusRing { show: tile.activeFocus }

                Layout.fillWidth: true
                Layout.preferredWidth: root.tileWidth
                implicitHeight: root.tileHeight
                radius: Appearance.rounding.verysmall
                color: tile.marked ? Appearance.colors.colSelected
                    : (tile.selected && tile.reason === "") ? ColorUtils.over(root.tileColor, mouse.pressed ? Appearance.colors.colLayer1Active : root.tileHoverColor)
                    : root.tileColor
                border.width: tile.selected && !tile.marked ? 2 : 1
                border.color: tile.marked ? Qt.alpha(Appearance.colors.colPrimary, 0.55)
                    : tile.selected ? Appearance.colors.colFocus
                    : Qt.alpha(Appearance.colors.colOutlineVariant, 0.7)
                Behavior on color { CAnim { baseDuration: Appearance.animation.motion.fastEffects } }
                Behavior on border.color { CAnim { baseDuration: Appearance.animation.motion.fastEffects } }

                readonly property color fg: tile.marked ? Appearance.colors.colOnSelected : Appearance.colors.colOnLayer1

                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: Appearance.spacing.s
                    spacing: Appearance.spacing.s

                    ModeDiagram {
                        opacity: tile.reason !== "" ? 0.38 : 1
                        Layout.alignment: Qt.AlignHCenter
                        Layout.topMargin: Appearance.spacing.s
                        mode: tile.modelData.id
                        accent: tile.fg
                        dim: Qt.alpha(tile.fg, 0.35)
                    }
                    Item { Layout.fillHeight: true }
                    StyledText {
                        Layout.fillWidth: true
                        horizontalAlignment: Text.AlignHCenter
                        text: Translation.tr(tile.modelData.label)
                        opacity: tile.reason !== "" ? 0.38 : 1 // the reason below keeps its full colour
                        wrapMode: Text.Wrap // large text, long languages
                        maximumLineCount: 2
                        elide: Text.ElideRight
                        font.pixelSize: Appearance.font.pixelSize.smallie
                        font.weight: tile.marked ? Font.Medium : Font.Normal
                        color: tile.fg
                    }
                    StyledText {
                        Layout.fillWidth: true
                        horizontalAlignment: Text.AlignHCenter
                        text: tile.reason !== "" ? tile.reason : tile.isPending ? Translation.tr("Trying") : tile.isCurrent ? Translation.tr("Current") : " "
                        elide: Text.ElideRight
                        font.pixelSize: Appearance.font.pixelSize.smaller
                        color: tile.marked ? tile.fg : Appearance.colors.colSubtext
                    }
                }

                MouseArea {
                    id: mouse
                    anchors.fill: parent
                    hoverEnabled: true
                    enabled: tile.reason === ""
                    cursorShape: tile.disabled ? Qt.ArrowCursor : Qt.PointingHandCursor
                    onEntered: if (root.hoverSelects) root.hovered(tile.index)
                    onExited: if (root.hoverSelects) root.hovered(-1)
                    onClicked: if (!tile.disabled) root.activated(tile.modelData.id)
                }
            }
        }
    }

    // Two screens side by side: 1 = laptop, 2 = second screen
    component ModeDiagram: Item {
        id: dia
        property string mode
        property color accent
        property color dim
        readonly property bool aOn: mode !== "external"
        readonly property bool bOn: mode !== "internal"
        readonly property string aLabel: "1"
        readonly property string bLabel: mode === "duplicate" ? "1" : "2"
        implicitWidth: 84
        implicitHeight: 36

        MiniScreen { x: 0; on: dia.aOn; label: dia.aLabel; accent: dia.accent; dim: dia.dim }
        MiniScreen { x: 46; on: dia.bOn; label: dia.bLabel; accent: dia.accent; dim: dia.dim }
    }

    component MiniScreen: Rectangle {
        id: scr
        property bool on
        property string label
        property color accent
        property color dim
        y: 4
        width: 38
        height: 26
        radius: 3
        color: on ? Qt.alpha(accent, 0.16) : "transparent"
        border.width: on ? 1.5 : 1
        border.color: on ? accent : dim
        Behavior on color { CAnim { baseDuration: Appearance.animation.motion.fastEffects } }
        StyledText {
            anchors.centerIn: parent
            visible: scr.on
            text: scr.label
            font.pixelSize: Appearance.font.pixelSize.smaller
            font.weight: Font.Medium
            color: scr.accent
        }
    }
}
